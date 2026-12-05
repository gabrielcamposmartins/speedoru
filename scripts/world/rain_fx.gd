extends Node3D
## Efeito de chuva de uma corrida (criado pelo RaceManager no carregamento de uma corrida que tem
## chuva no plano; nunca no servidor nem sem janela). A chuva pode começar e parar durante a
## corrida: `level` (0 a 1) é quanto chove agora (riscos e som) e `wet` (0 a 1) quanto a pista
## está molhada (spray), postos pelo RaceManager. Com os dois em zero nada aparece nem soa; o nó
## fica pronto (malha, shader, som e emissores já montados) para a chuva chegar sem travar.
## Feito para custar o mínimo:
##
## * **Riscos de chuva**: UMA malha (um cilindro de 24 lados) com o shader rain_streaks, que se põe
##   sozinho em volta da câmera de quem desenha. Três camadas de riscos saem da conta do próprio
##   shader. Uma chamada de desenho, nenhuma partícula, nenhuma colisão, nenhum passe extra; na
##   tela dividida cada câmera desenha a sua sem custo de script.
## * **Chão**: nada aqui — o asfalto molha pelo uniform global `rain_wet` (Daylight.rain), com as
##   gotas nas poças no próprio shader da pista.
## * **Spray**: um emissor por carro (CPUParticles3D "Spray", atrás do eixo traseiro) que reaproveita
##   a malha e o material da fumaça de pneu que o carro já tem; liga com o carro acima de
##   SPRAY_SPEED e é revisto 5 vezes por segundo, não a cada quadro.
## * **Som**: um laço de 2 s de chiado de chuva sintetizado aqui (ruído filtrado), no canal do som
##   ambiente ("Crowd").
## * **Túnel**: com uma câmera só, os riscos e o som somem dentro do túnel (Mônaco). Na tela
##   dividida as duas câmeras dividem o material, então a chuva não some no túnel.
##
## Sem class_name: o RaceManager carrega com preload.

const SHADER := preload("res://shaders/track/rain_streaks.gdshader")
## Cilindro em volta da câmera: raio (m), do pé ao alto (m) e lados.
const RADIUS := 3.4
const BOTTOM := -3.0
const TOP := 6.5
const SIDES := 24
## Spray: velocidade (m/s) a partir da qual o carro levanta água, e de quanto em quanto tempo (s)
## os emissores são revistos.
const SPRAY_SPEED := 9.0
const SPRAY_EVERY := 0.2
## Volume (dB) do som de chuva ao ar livre e dentro do túnel.
const SOUND_DB := -15.0
const TUNNEL_DB := -30.0
## Pista molhada a partir da qual os carros levantam spray.
const SPRAY_WET := 0.3
## Quadros em que os riscos são desenhados ao nascer mesmo sem chuva (invisíveis: quantidade zero),
## para o motor compilar o shader no carregamento.
const WARM_FRAMES := 8

## Quanto chove agora (0 a 1) e quanto a pista está molhada (0 a 1).
var level := 1.0
var wet := 1.0
var _warm := WARM_FRAMES

var material: ShaderMaterial
var _mesh: MeshInstance3D
var _sound: AudioStreamPlayer
var _manager: Node
var _prev_cam := Vector3.ZERO
var _speed := 0.0
var _spray_timer := 0.0
var _tunnel_timer := 0.0
var _cover := 0.0
var _sprays := {}


func _ready() -> void:
	_manager = get_parent().get_node_or_null("RaceManager") if get_parent() else null
	material = ShaderMaterial.new()
	material.shader = SHADER
	material.render_priority = 2
	_mesh = MeshInstance3D.new()
	_mesh.name = "Streaks"
	_mesh.mesh = _cylinder()
	_mesh.material_override = material
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.ignore_occlusion_culling = true
	# (a malha se desloca para a câmera no shader: nunca pode ser cortada pela posição dela)
	_mesh.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
	add_child(_mesh)
	_sound = AudioStreamPlayer.new()
	_sound.name = "RainSound"
	_sound.stream = _rain_stream()
	_sound.volume_db = SOUND_DB
	_sound.bus = &"Crowd" if AudioServer.get_bus_index("Crowd") >= 0 else &"Master"
	add_child(_sound)
	_sound.play()
	_sound.stream_paused = level <= 0.0
	material.set_shader_parameter("amount", 1.0 if level >= 1.0 else 0.0)
	_apply_tint()
	var daylight := get_tree().get_first_node_in_group("daylight") as Daylight
	if daylight:
		daylight.mood_changed.connect(func(_t: int, _b: int) -> void: _apply_tint())


## Cor dos riscos pelo horário: quase branca de dia, apagada à noite (a malha não recebe luz).
func _apply_tint() -> void:
	var night := Daylight.current_night
	material.set_shader_parameter("tint", Color(0.82, 0.87, 0.95).lerp(Color(0.5, 0.56, 0.7), night))
	material.set_shader_parameter("alpha", lerpf(0.34, 0.24, night))


func _cylinder() -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for k in SIDES + 1:
		var a := TAU * k / SIDES
		var x := cos(a) * RADIUS
		var z := sin(a) * RADIUS
		verts.append(Vector3(x, BOTTOM, z))
		uvs.append(Vector2(float(k) / SIDES, 0.0))
		verts.append(Vector3(x, TOP, z))
		uvs.append(Vector2(float(k) / SIDES, 1.0))
	for k in SIDES:
		var i := k * 2
		indices.append_array([i, i + 1, i + 2, i + 2, i + 1, i + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Chiado de chuva: ruído branco passado por um filtro (corta os graves e os agudos mais duros),
## com uma ondulação lenta; as pontas do laço se misturam para não estalar.
static func _rain_stream() -> AudioStreamWAV:
	var rate := 22050
	var n := rate * 2
	var blend := rate / 5
	var raw := PackedFloat32Array()
	raw.resize(n + blend)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261204
	var low := 0.0
	var smooth := 0.0
	for i in n + blend:
		var white := rng.randf() * 2.0 - 1.0
		low += (white - low) * 0.5
		smooth += (low - smooth) * 0.02
		var swell := 0.85 + 0.15 * sin(TAU * float(i) / float(n))
		raw[i] = (low - smooth) * 0.5 * swell
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := raw[i]
		if i < blend:
			var f := float(i) / float(blend)
			v = v * f + raw[n + i] * (1.0 - f)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	wav.data = data
	return wav


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam and delta > 0.0:
		var pos := cam.global_position
		var v := pos.distance_to(_prev_cam) / delta
		_prev_cam = pos
		# (um corte de câmera dá um salto enorme: não conta)
		if v < 130.0:
			_speed = lerpf(_speed, v, clampf(delta * 4.0, 0.0, 1.0))
		_tunnel_timer -= delta
		if _tunnel_timer <= 0.0:
			_tunnel_timer = 0.25
			_cover = 1.0 if _under_cover(pos) else 0.0
	material.set_shader_parameter("speed", _speed)
	var amount := float(material.get_shader_parameter("amount")) if material.get_shader_parameter("amount") != null else 1.0
	amount = move_toward(amount, (1.0 - _cover) * level, delta * 2.5)
	material.set_shader_parameter("amount", amount)
	if _warm > 0:
		_warm -= 1
	_mesh.visible = amount > 0.001 or level > 0.0 or _warm > 0
	# Som: mais baixo com a chuva fina e no túnel; calado sem chuva
	var open_air := clampf(amount / maxf(level, 0.01), 0.0, 1.0)
	_sound.volume_db = lerpf(TUNNEL_DB, SOUND_DB, open_air) + linear_to_db(clampf(level, 0.02, 1.0))
	_sound.stream_paused = level <= 0.0 and amount <= 0.001
	_spray_timer -= delta
	if _spray_timer <= 0.0:
		_spray_timer = SPRAY_EVERY
		_update_sprays()


## A câmera está dentro do túnel da pista? (só com uma câmera; na tela dividida, nunca)
func _under_cover(pos: Vector3) -> bool:
	if _manager == null or bool(_manager.get("split")):
		return false
	var track := _manager.get("track") as RaceTrack
	if track == null or track.path == null or not track.has_tunnel():
		return false
	var pr := track.path.project(pos, false)
	return absf(pr.y) < 30.0 and track.in_tunnel(track.path.index_at(pr.x))


## Spray de cada carro: cria o emissor na primeira vez e liga/desliga pela velocidade.
func _update_sprays() -> void:
	if _manager == null:
		return
	for e: RaceEntry in _manager.get("roster"):
		var car := e.car
		if not is_instance_valid(car):
			continue
		var spray: CPUParticles3D = _sprays.get(car)
		if spray == null or not is_instance_valid(spray):
			spray = _make_spray(car)
			_sprays[car] = spray
		spray.emitting = wet > SPRAY_WET and car.is_visible_in_tree() and absf(car.forward_speed) > SPRAY_SPEED and not e.in_pit_stop


## Emissor de spray atrás do carro, com a malha e o material da fumaça de pneu que ele já tem.
func _make_spray(car: F1Car) -> CPUParticles3D:
	var spray := CPUParticles3D.new()
	spray.name = "Spray"
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var source := car.get_node_or_null("TireSmoke0") as CPUParticles3D
	if source and source.mesh:
		spray.mesh = source.mesh
	else:
		var puff := SphereMesh.new()
		puff.radius = 0.22
		puff.height = 0.44
		puff.radial_segments = 8
		puff.rings = 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		puff.material = mat
		spray.mesh = puff
	spray.amount = 26
	spray.lifetime = 0.75
	spray.emitting = false
	spray.local_coords = false
	# Para trás e para cima, atrás do eixo traseiro (o carro anda para -Z)
	spray.position = Vector3(0.0, 0.25, 1.9)
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spray.emission_box_extents = Vector3(0.75, 0.05, 0.2)
	spray.direction = Vector3(0.0, 0.8, 1.0)
	spray.spread = 28.0
	spray.initial_velocity_min = 2.5
	spray.initial_velocity_max = 6.0
	spray.gravity = Vector3(0.0, -3.5, 0.0)
	spray.damping_min = 1.0
	spray.damping_max = 2.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.6))
	grow.add_point(Vector2(1.0, 3.6))
	spray.scale_amount_curve = grow
	var night := Daylight.current_night
	var tone := Color(0.9, 0.93, 0.98).lerp(Color(0.42, 0.46, 0.56), night)
	var fade := Gradient.new()
	fade.set_color(0, Color(tone, 0.3))
	fade.set_color(1, Color(tone, 0.0))
	spray.color_ramp = fade
	car.add_child(spray)
	return spray
