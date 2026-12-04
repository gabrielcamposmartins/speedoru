extends Node3D
## Equipe de pit stop de um carro: 21 pessoas, como numa parada de F1 de verdade.
##
##   12 nos pneus (por roda: pistoleiro, quem tira o pneu velho e quem põe o novo)
##    2 nos macacos (dianteiro e traseiro) + 2 de reserva dos macacos
##    2 estabilizando o carro pelos lados
##    2 no ajuste da asa dianteira
##    1 com a placa (pirulito), de lado para o carro, com a placa na frente do piloto
##
## A equipe fica no box a corrida inteira, já em posição, deixando livre o lugar do carro. Cada um
## é o modelo racer-guy (assets/driver/pit_crew.glb, uma malha só) com o uniforme nas cores do
## carro da equipe e a animação da função dele, feita em blender/build_racers.py. Todas as
## animações têm os mesmos tempos:
##   0                     pronto, esperando
##   0 .. WORK_END         o trabalho (tocado na velocidade que cabe no tempo da parada); o serviço
##                         acaba em WORK_DONE e daí até WORK_END quem está na frente do carro (o do
##                         macaco dianteiro) sai do caminho, antes de o carro ser liberado. O da
##                         placa espera em SIGN_HOLD, com a face vermelha para o piloto, até a
##                         liberação de verdade (release): só aí a placa vira para a verde e sobe
##   WORK_END .. CLEAR_END a liberação: a placa sobe e todos ficam fora do caminho até o carro sair
##   CLEAR_END .. RESET_END a volta à posição de pronto
##
## Em cada roda: o pistoleiro fica em ângulo, de um lado; quem tira o pneu fica agachado de frente
## para a roda, com as palmas na banda do pneu, puxa-o para fora do cubo e sai pelo outro lado;
## quem põe espera atrás com o pneu novo, entra pela vaga que abriu, encaixa e recua. Os pneus
## carregados ficam sempre entre as palmas de quem segura (e, na hora de sair do cubo e de entrar
## nele, partem e chegam exatamente na roda do carro).
##
## Uso (RaceManager): setup(carro, lugar do box, lado das garagens) uma vez; start(duração) quando
## o carro para e release() quando ele é liberado.

const CREW_SCENE := preload("res://assets/driver/pit_crew.glb")
const SKIN_SHADER := preload("res://shaders/car/driver_skin.gdshader")
const KIT_PATH := "res://assets/driver/skin_crew.png"

const WORK_DONE := 2.0
const WORK_END := 3.0
const CLEAR_END := 4.0
const RESET_END := 6.3
## Tempos (na animação) em que o pneu velho sai do cubo, o novo entra, o velho vai para o chão e
## quem põe o pneu pega outro; e quanto dura a passagem entre a roda do carro e as mãos.
const TYRE_OFF_TIME := 0.60
const TYRE_ON_TIME := 1.64
## O pneu novo só vai das mãos para o cubo depois de as mãos chegarem lá (1,56 na animação).
const TYRE_BLEND_ON := 0.08
## Parafusadeira: quando soa (soltando e apertando a porca) e o som.
const GUN_TIMES := [0.17, 1.70]
const GUN_SOUND := "res://assets/audio/car/wheel_gun.wav"
## Do quadril do pistoleiro à porca e da palma dele à ponta da parafusadeira (haste longa: ele
## fica em ângulo, fora do caminho de quem troca o pneu).
const GUN_DISTANCE := 1.15
const GUN_LENGTH := 0.60
const TYRE_DOWN_TIME := 4.56
const TYRE_NEW_TIME := 5.9
const TYRE_BLEND := 0.12
## Do pulso ao centro da palma (ao longo da mão) e da linha do osso à pele da palma (m): os mesmos
## de blender/build_racers.py (HAND_PALM_OFFSET do racer-guy e PALM_SKIN).
const PALM := 0.083
const PALM_SKIN := 0.028
## Do quadril de quem troca o pneu ao plano da roda, agachado junto dela (HUB nas animações).
const HUB_DIST := 0.58
## O trabalho espera aqui (antes de a placa subir) pela liberação: a placa só vira para a verde
## e sobe quando o carro é liberado de fato (um bot pode esperar a pista dos boxes ficar livre).
const SIGN_HOLD := WORK_END - 0.36
## Tempo (s) em que a placa gira da vermelha para a verde na liberação, e de volta ao recolher.
const SIGN_FLIP := 0.15
const SIGN_BACK := 0.4
## Comprimento da haste da placa, das mãos à placa (m).
const POLE := 2.4
## Quanto o macaco levanta a carroceria (m).
const LIFT := 0.045
## Até que distância da câmera (m) a equipe parada respira e balança; e até onde faz sombra.
const IDLE_RANGE := 55.0

enum Phase { READY, WORK, HOLD, CLEAR, AWAY, RESET }

var car: F1Car
var phase := Phase.READY
var _members: Array[Dictionary] = []
var _speed := 1.0
var _time := 0.0  # tempo na animação
var _away := 0.0
var _known := false  # a duração da parada é conhecida (o trabalho acaba junto com ela)
var _finishing := false  # liberado antes do fim do trabalho: termina depressa, sem saltos
var _released := false  # o carro foi liberado (release): a placa mostra a verde
var _green := 0.0  # 0 = face vermelha para o piloto, 1 = verde
var _dropped: Array[Node3D] = []  # pneus velhos deixados no chão
var _jacks: Array[Dictionary] = []
var _sign: Dictionary = {}
var _lift_base := 0.0
var _lifting := false
var _material: ShaderMaterial
var _snap := 1.0  # 0..1: a equipe se ajeita em volta de onde o carro parou de fato
var _snap_from := Transform3D()
var _watch := 1.0  # quanto as cabeças acompanham o carro chegando
var _near := false
var _ground := 0.0  # altura do chão do box (a equipe fica em pé nele, não na altura do carro)
var _steady: Array[Dictionary] = []  # estabilizadores: IK das mãos na carroceria
var _near_timer := 0.0
static var _kit: Texture2D


## Monta a equipe no box. at: onde o carro para; garage_side: +1 se as garagens ficam do lado +X
## do carro, -1 do outro (a placa, os reservas e a saída do macaco dianteiro vão para esse lado).
func setup(for_car: F1Car, at: Transform3D, garage_side := 1.0) -> void:
	car = for_car
	# (o lugar do box fica 5 cm acima do traçado; o piso de cimento do box fica na altura do
	# asfalto, TrackRoad.ROAD_Y acima do traçado)
	_ground = at.origin.y - 0.05 + TrackRoad.ROAD_Y
	global_transform = _seat(at)
	if _kit == null and ResourceLoader.exists(KIT_PATH):
		_kit = load(KIT_PATH)
	_material = ShaderMaterial.new()
	_material.shader = SKIN_SHADER
	_material.set_shader_parameter("kit", true)
	_material.set_shader_parameter("kit_tex", _kit)
	_apply_colors()
	var gs := 1.0 if garage_side >= 0.0 else -1.0
	var wheels := car.get_wheels()
	var front_z := 2.86
	var rear_z := -2.86
	for i in wheels.size():
		var w := wheels[i] as Node3D
		var hub := Vector3(w.position.x, 0.0, w.position.z)
		var out := signf(hub.x)
		var nut := hub + Vector3(out * 0.2, 0, 0)
		# Pistoleiro em ângulo (55°), do lado de trás da roda e afastado, com a parafusadeira de
		# haste longa; os dos pneus de frente para a roda. Ninguém ocupa o lugar do outro.
		_add("gun", nut + Vector3(out * 0.574, 0, -0.819) * (GUN_DISTANCE - 0.12), nut, i)
		var spot := hub + Vector3(out * HUB_DIST, 0, 0)
		_add("tyre_off" if out > 0.0 else "tyre_off_m", spot, hub, i)
		_add("tyre_on", spot, hub, i)
	# (de frente para o carro, a esquerda de quem está na frente é o lado -X; atrás, o +X)
	# Macacos: a base entra debaixo do bico e da traseira (quem opera fica a 0,7 e 0,6 m do carro)
	_add("jack_front_m" if gs > 0.0 else "jack_front", Vector3(0, 0, front_z + 0.70), Vector3(0, 0, 0))
	_add("jack_rear" if gs > 0.0 else "jack_rear_m", Vector3(0, 0, rear_z - 0.60), Vector3(0, 0, 0))
	# Placa: vem de lado, um pouco de trás (entre a roda dianteira e o estabilizador não cabe
	# ninguém), com a placa na frente do piloto
	var board := Vector3(0, 0, 0.8)
	_add("lollipop", board + Vector3(gs * 0.9, 0, -0.436) * (POLE + 0.18), board)
	_add("spare", Vector3(gs * 2.6, 0, front_z + 1.0), Vector3(0, 0, front_z))
	_add("spare", Vector3(-gs * 1.7, 0, rear_z - 1.5), Vector3(0, 0, rear_z))
	for side: float in [1.0, -1.0]:
		# Estabilizadores: as palmas ficam em cima da lateral do carro (a borda muda com as peças)
		var hold := _body_hold(side, STEADY_Z)
		var edge := (absf(hold[0].x) + absf(hold[1].x)) * 0.5
		_add("steady", Vector3(side * (edge + STEADY_REACH), 0, STEADY_Z), Vector3(0, 0, STEADY_Z))
		_steady_ik(_members[-1], hold, side)
	for side: float in [1.0, -1.0]:
		_add("wing", Vector3(side * 1.42, 0, front_z + 0.34), Vector3(side * 1.0, 0, front_z - 0.02))
	_build_jack("jack_front")
	_build_jack("jack_rear")
	_build_sign()
	_enter_ready()


## Uniforme nas cores do carro da equipe (a 1 no macacão, a 2 nas faixas e painéis, a 3 nos frisos).
func _apply_colors() -> void:
	if not is_instance_valid(car) or car.config == null:
		return
	_material.set_shader_parameter("kit_primary", car.config.primary_color)
	_material.set_shader_parameter("kit_secondary", car.config.secondary_color)
	_material.set_shader_parameter("kit_accent", car.config.accent_color)


## O carro parou. duration: tempo da parada em segundos (<= 0: não se sabe; ritmo normal).
func start(duration := 0.0) -> void:
	if phase != Phase.READY:
		_enter_ready()
	for t in _dropped:
		if is_instance_valid(t):
			t.queue_free()
	_dropped.clear()
	for m in _members:
		m.erase("took")
		m["shots"] = 0
	_apply_colors()
	_snap_from = global_transform
	_snap = 0.0
	# (o trabalho chega à espera da placa um décimo de segundo antes da liberação: o caminho já
	# está aberto; a placa só vira e sobe quando o carro é liberado)
	_known = duration > 0.0
	_finishing = false
	_released = false
	_speed = clampf(SIGN_HOLD / maxf(duration - 0.1, 0.5), 0.6, 1.7) if _known else 1.1
	phase = Phase.WORK
	_time = 0.0
	if is_instance_valid(car.assembly):
		_lift_base = car.assembly.position.y
		_lifting = true


## O carro foi liberado: a placa sobe; depois que ele sai, todos voltam à posição.
func release() -> void:
	if phase not in [Phase.WORK, Phase.HOLD]:
		return
	_released = true
	_restore_car()
	for m in _members:
		if m["clip"] == "tyre_on" and m.has("tyre") and _time >= TYRE_OFF_TIME:
			# (parada cortada antes de o pneu novo entrar: ele some das mãos, a roda volta)
			(m["tyre"] as Node3D).queue_free()
			m.erase("tyre")
	if _time < WORK_END - 0.02:
		# Liberado antes de o trabalho acabar na animação: o resto toca depressa, sem saltos
		_finishing = true
		_speed = 2.2
		phase = Phase.WORK
	else:
		phase = Phase.CLEAR
		_time = WORK_END


## Nós visuais (pneu e aro) de uma roda do carro, buscados na hora: o conserto e a troca de peças
## recriam esses nós (com a referência guardada, o jogo travava na parada seguinte ao conserto).
func _wheel_nodes(index: int) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not is_instance_valid(car):
		return out
	var wheels := car.get_wheels()
	if index < 0 or index >= wheels.size() or not is_instance_valid(wheels[index]):
		return out
	for n in ["Visual_tyre", "Visual_rim"]:
		var v := (wheels[index] as Node).get_node_or_null(n) as Node3D
		if v:
			out.append(v)
	return out


func _exit_tree() -> void:
	_restore_car()
	for st in _steady:
		for t: Node in st["targets"]:
			if is_instance_valid(t):
				t.queue_free()


func _restore_car() -> void:
	if not is_instance_valid(car):
		return
	for i in car.get_wheels().size():
		_show_wheel(i, true)
	if _lifting and is_instance_valid(car.assembly):
		car.assembly.position.y = _lift_base
	_lifting = false


## Quanto a placa mostra a face verde ao piloto (0 = vermelha, 1 = verde) — para os testes.
func sign_green() -> float:
	return _green


func _enter_ready() -> void:
	phase = Phase.READY
	_time = 0.0
	_released = false
	_green = 0.0
	for st in _steady:
		(st["ik"] as SkeletonModifier3D).influence = 0.0
	for m in _members:
		(m["player"] as AnimationPlayer).seek(0.0, true)
		var skeleton := m["skeleton"] as Skeleton3D
		for key in ["chest", "neck", "head"]:
			m[key + "_base"] = skeleton.get_bone_pose_rotation(int(m[key]))
		if m["clip"] == "tyre_on" and not m.has("tyre"):
			_carry(m)
		elif m["clip"].begins_with("tyre_off") and m.has("tyre"):
			_drop(m)
	_update_props()


func _process(delta: float) -> void:
	_near_timer -= delta
	if _near_timer <= 0.0:
		_near_timer = 0.4
		var cam := get_viewport().get_camera_3d()
		_near = cam != null and cam.global_position.distance_to(global_position) < IDLE_RANGE
		for m in _members:
			(m["mesh"] as MeshInstance3D).cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _near
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if phase == Phase.READY:
		# Parados: só respiram, balançam e olham o carro chegar (e só perto da câmera)
		if _near:
			_watch = move_toward(_watch, 1.0, delta * 3.0)
			_idle(1.0)
		return
	match phase:
		Phase.WORK:
			_time = minf(_time + delta * _speed, WORK_END if _finishing else SIGN_HOLD)
			if _time >= WORK_END:
				phase = Phase.CLEAR if _finishing else Phase.HOLD
				_finishing = false
		Phase.CLEAR:
			_time = minf(_time + delta, CLEAR_END)
			if _time >= CLEAR_END:
				phase = Phase.AWAY
				_away = 0.0
		Phase.AWAY:
			# Fora do caminho até o carro ir embora
			_away += delta
			if not is_instance_valid(car) or _away > 8.0 or (_away > 0.4 and car.global_position.distance_to(global_position) > 9.0):
				phase = Phase.RESET
		Phase.RESET:
			_time = minf(_time + delta, RESET_END)
			if _time >= RESET_END:
				_enter_ready()
				return
	if _snap < 1.0 and is_instance_valid(car):
		_snap = minf(_snap + delta / 0.3, 1.0)
		global_transform = _snap_from.interpolate_with(_seat(car.global_transform), smoothstep(0.0, 1.0, _snap))
	_watch = move_toward(_watch, 0.0, delta * 4.0)
	for m in _members:
		var at := _member_time(m)
		if m["clip"] == "spare":
			at = fmod(Time.get_ticks_msec() * 0.001 + float(m["offset"]), RESET_END)
		(m["player"] as AnimationPlayer).seek(at, true)
		var skeleton := m["skeleton"] as Skeleton3D
		for key in ["chest", "neck", "head"]:
			m[key + "_base"] = skeleton.get_bone_pose_rotation(int(m[key]))
	# Placa: só vira para a verde quando o carro é liberado; volta à vermelha ao recolher
	if phase == Phase.RESET and _time >= CLEAR_END + 1.3:
		_released = false
	_green = move_toward(_green, 1.0 if _released else 0.0, delta / (SIGN_FLIP if _released else SIGN_BACK))
	var waiting := phase == Phase.WORK and not _finishing and _time >= SIGN_HOLD - 0.001
	_idle(1.0 if phase in [Phase.HOLD, Phase.AWAY] or waiting else 0.3)
	_update_steady()
	_update_guns()
	_update_tyres()
	_update_props()
	# Macacos: a carroceria sobe enquanto o cabo está embaixo e desce quando o serviço acaba
	if _lifting and is_instance_valid(car) and is_instance_valid(car.assembly):
		var up := smoothstep(0.15, 0.62, _time) * (1.0 - smoothstep(WORK_DONE - 0.06, WORK_DONE + 0.1, _time))
		car.assembly.position.y = _lift_base + LIFT * up


## Tempo de cada um na animação: ninguém se mexe exatamente junto (atraso de até 0,05 s).
func _member_time(m: Dictionary) -> float:
	var t := _time - float(m["lag"])
	match phase:
		Phase.READY:
			return 0.0
		Phase.CLEAR, Phase.AWAY:
			return maxf(t, WORK_END)
		Phase.RESET:
			return maxf(t, CLEAR_END)
	return maxf(t, 0.0)


## Por cima da animação: respiração e balanço leve (ninguém vira estátua enquanto espera ou segura
## a posição) e a cabeça acompanhando o carro que vem chegando.
func _idle(amount: float) -> void:
	var now := Time.get_ticks_msec() * 0.001
	for m in _members:
		var skeleton := m["skeleton"] as Skeleton3D
		var phi := float(m["sway"])
		var chest := Quaternion(Vector3.RIGHT, sin(now * 1.9 + phi) * 0.02 * amount) \
			* Quaternion(Vector3.BACK, sin(now * 0.8 + phi * 1.7) * 0.012 * amount)
		skeleton.set_bone_pose_rotation(int(m["chest"]), (m["chest_base"] as Quaternion) * chest)
		var yaw := sin(now * 0.6 + phi) * 0.06 * amount
		if _watch > 0.01 and is_instance_valid(car):
			var local := (m["node"] as Node3D).global_transform.affine_inverse() * car.global_position
			if Vector2(local.x, local.z).length() > 2.5:
				yaw += clampf(atan2(local.x, local.z), -1.1, 1.1) * _watch
		skeleton.set_bone_pose_rotation(int(m["neck"]), (m["neck_base"] as Quaternion) * Quaternion(Vector3.UP, yaw * 0.4))
		skeleton.set_bone_pose_rotation(int(m["head"]), (m["head_base"] as Quaternion) * Quaternion(Vector3.UP, yaw * 0.6))


func _add(clip: String, pos: Vector3, look: Vector3, wheel := -1) -> void:
	var node := CREW_SCENE.instantiate() as Node3D
	add_child(node)
	var dir := look - pos
	dir.y = 0.0
	node.transform = Transform3D(Basis.looking_at(-dir.normalized()), pos)
	var player := node.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skeleton := node.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var mesh := node.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	mesh.material_override = _material
	mesh.extra_cull_margin = 2.0
	mesh.visibility_range_end = 260.0
	# Curva suave entre as chaves (o padrão do glTF é reta de chave a chave); o recurso é o mesmo
	# para todas as equipes, então só a primeira vez mexe nele
	var anim := player.get_animation(clip)
	if anim.get_track_count() > 0 and anim.track_get_interpolation_type(0) != Animation.INTERPOLATION_CUBIC:
		for i in anim.get_track_count():
			anim.track_set_interpolation_type(i, Animation.INTERPOLATION_CUBIC)
	player.play(clip)
	player.pause()
	var member := {"node": node, "player": player, "clip": clip, "wheel": wheel, "skeleton": skeleton, "mesh": mesh,
		"hand_l": skeleton.find_bone("LeftHand"), "hand_r": skeleton.find_bone("RightHand"),
		"chest": skeleton.find_bone("Chest"), "neck": skeleton.find_bone("Neck"), "head": skeleton.find_bone("Head"),
		"hips": skeleton.find_bone("Hips"),
		"offset": randf() * RESET_END, "lag": randf() * 0.05, "sway": randf() * TAU}
	# (os três de cada roda no mesmo tempo: o pneu passa de mão para a roda sem atraso)
	if wheel >= 0:
		member["lag"] = 0.0
	_members.append(member)
	if clip == "gun":
		_attach_gun(skeleton)
		if ResourceLoader.exists(GUN_SOUND):
			var sound := AudioStreamPlayer3D.new()
			sound.stream = load(GUN_SOUND)
			sound.bus = &"Car"
			sound.unit_size = 6.0
			sound.max_distance = 70.0
			sound.volume_db = -4.0
			sound.position = Vector3(0, 0.4, 0.7)
			node.add_child(sound)
			member["sound"] = sound


## Som da parafusadeira de cada roda, quando ela solta e quando aperta a porca.
func _update_guns() -> void:
	if phase not in [Phase.WORK, Phase.HOLD] or _finishing:
		return
	for m in _members:
		if m["clip"] != "gun" or not m.has("sound"):
			continue
		var shots := int(m.get("shots", 0))
		if shots < GUN_TIMES.size() and _member_time(m) >= float(GUN_TIMES[shots]):
			m["shots"] = shots + 1
			var player := m["sound"] as AudioStreamPlayer3D
			player.pitch_scale = randf_range(1.0, 1.1) * clampf(_speed, 0.9, 1.2)
			player.play()


## Centro da palma de uma mão (no mundo): onde ela encosta no que segura.
func _palm(m: Dictionary, left: bool) -> Vector3:
	var skeleton := m["skeleton"] as Skeleton3D
	var pose := skeleton.global_transform * skeleton.get_bone_global_pose(int(m["hand_l"] if left else m["hand_r"]))
	return pose.origin + pose.basis.y.normalized() * PALM + pose.basis.x.normalized() * (PALM_SKIN if left else -PALM_SKIN)


# ---------------------------------------------------------------------------
# Pneus: o do carro some quando o velho sai do cubo e volta quando o novo entra
# ---------------------------------------------------------------------------
func _update_tyres() -> void:
	for m in _members:
		var wheel := int(m["wheel"])
		if wheel < 0:
			continue
		var t := _member_time(m)
		var clip := String(m["clip"])
		if clip.begins_with("tyre_off"):
			if phase in [Phase.WORK, Phase.HOLD] and not _finishing and t >= TYRE_OFF_TIME and t < TYRE_ON_TIME \
					and not m.has("tyre") and not m.has("took"):
				m["took"] = true
				_carry(m)
				_show_wheel(wheel, false)
			elif phase == Phase.RESET and t >= TYRE_DOWN_TIME and m.has("tyre"):
				_drop(m)
		elif clip == "tyre_on":
			if phase in [Phase.WORK, Phase.HOLD] and t >= TYRE_ON_TIME and m.has("tyre"):
				(m["tyre"] as Node3D).queue_free()
				m.erase("tyre")
				_show_wheel(wheel, true)
			elif phase == Phase.RESET and t >= TYRE_NEW_TIME and not m.has("tyre"):
				_carry(m)


func _show_wheel(index: int, show: bool) -> void:
	for v in _wheel_nodes(index):
		v.visible = show


## Põe um pneu (o mesmo modelo do carro) nas mãos de alguém.
func _carry(m: Dictionary) -> void:
	if not is_instance_valid(car) or car.config == null:
		return
	var wheel := int(m["wheel"])
	var axle := "front" if (car.get_wheels()[wheel] as Node3D).position.z > 0.0 else "rear"
	var root := Node3D.new()
	for slot in ["tyre", "rim"]:
		var path := CarPartCatalog.wheel_part_path(slot, car.config.get_part(slot), axle)
		if ResourceLoader.exists(path):
			var part := (load(path) as PackedScene).instantiate() as Node3D
			car.assembly.livery.apply_to(part)
			root.add_child(part)
	add_child(root)
	m["tyre"] = root


## O pneu velho fica deitado no chão, onde foi posto (some na parada seguinte).
func _drop(m: Dictionary) -> void:
	var tyre := m["tyre"] as Node3D
	m.erase("tyre")
	if not is_instance_valid(tyre):
		return
	var at := tyre.global_position
	tyre.global_transform = Transform3D(Basis(Vector3.FORWARD, PI * 0.5).rotated(Vector3.UP, randf() * TAU),
		Vector3(at.x, global_position.y + 0.2, at.z))
	_dropped.append(tyre)


## Onde fica o pneu entre as palmas de quem segura: o centro no meio delas, de frente para quem
## segura (a face de fora, +X do modelo, virada para a pessoa).
func _held(m: Dictionary) -> Transform3D:
	var a := _palm(m, true)
	var b := _palm(m, false)
	var line := b - a
	line.y = 0.0
	var toward := Vector3.UP.cross(line).normalized()  # para a frente de quem segura
	return Transform3D(Basis(-toward, Vector3.UP, (-toward).cross(Vector3.UP)), (a + b) * 0.5)


func _update_props() -> void:
	for m in _members:
		if not m.has("tyre") or not is_instance_valid(m["tyre"]):
			continue
		var xf := _held(m)
		var wheel := int(m["wheel"])
		var on_wheel := _wheel_nodes(wheel)
		if phase in [Phase.WORK, Phase.HOLD] and not _finishing and not on_wheel.is_empty():
			# Saindo do cubo ou entrando nele: o pneu parte da roda do carro e chega nela
			var on_car := on_wheel[0].global_transform
			var t := _member_time(m)
			if String(m["clip"]).begins_with("tyre_off"):
				xf = on_car.interpolate_with(xf, smoothstep(0.0, 1.0, (t - TYRE_OFF_TIME) / TYRE_BLEND))
			else:
				xf = xf.interpolate_with(on_car, smoothstep(0.0, 1.0, (t - (TYRE_ON_TIME - TYRE_BLEND_ON)) / TYRE_BLEND_ON))
		(m["tyre"] as Node3D).global_transform = xf
	for j in _jacks:
		# O macaco anda com quem opera (entra e sai junto): a base fica no chão, à frente das mãos,
		# e a travessa do cabo passa pelas duas palmas
		var jm: Dictionary = j["member"]
		var js := jm["skeleton"] as Skeleton3D
		var hips := js.global_transform * js.get_bone_global_pose(int(jm["hips"])).origin
		var a := _palm(jm, true)
		var b := _palm(jm, false)
		var grip := (a + b) * 0.5
		var dir := grip - hips
		dir.y = 0.0
		if dir.length() > 0.05:
			dir = dir.normalized()
			var ground := Vector3(grip.x, global_position.y, grip.z) + dir * 0.41
			(j["base"] as Node3D).global_transform = Transform3D(Basis.looking_at(-dir), ground + Vector3.UP * 0.06)
			_stretch(j["handle"] as Node3D, ground - dir * 0.2 + Vector3.UP * 0.08, grip)
			_stretch(j["cross"] as Node3D, a + (a - b).normalized() * 0.06, b + (b - a).normalized() * 0.06)
	if not _sign.is_empty():
		_update_sign()


## Estica uma barra (malha de 1 m ao longo de -Z) de `from` até `to`.
static func _stretch(bar: Node3D, from: Vector3, to: Vector3) -> void:
	var d := to - from
	if d.length() > 0.02:
		var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
		bar.global_transform = Transform3D(Basis.looking_at(d.normalized(), up), from)
		bar.scale = Vector3(1, 1, d.length())


# ---------------------------------------------------------------------------
# Ferramentas (sem contorno, como a equipe: ROUGHNESS = 1)
# ---------------------------------------------------------------------------
static func _tool_material(color: Color, glow := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.roughness = 1.0
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	return mat


static func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Cilindro com o eixo ao longo de Z (disco da placa) ou de -Z a partir da origem (haste de 1 m).
static func _cylinder(radius: float, length: float, mat: Material, centered := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 24 if radius > 0.1 else 10
	mi.mesh = mesh
	mi.rotation.x = PI * 0.5
	if not centered:
		mi.position = Vector3(0, 0, -length * 0.5)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Pistola pneumática na mão direita do pistoleiro (o osso da mão aponta para +Y).
func _attach_gun(skeleton: Skeleton3D) -> void:
	var attach := BoneAttachment3D.new()
	attach.bone_name = "RightHand"
	skeleton.add_child(attach)
	# Corpo, haste longa e soquete, ao longo da mão a partir da palma (GUN_LENGTH até a ponta)
	var x := -PALM_SKIN - 0.02
	for part: Array in [[0.045, 0.26, 0.13, Color(0.75, 0.76, 0.8)], [0.014, GUN_LENGTH - 0.3, 0.26 + (GUN_LENGTH - 0.3) * 0.5, Color(0.55, 0.56, 0.6)],
			[0.032, 0.06, GUN_LENGTH - 0.03, Color(0.2, 0.2, 0.23)]]:
		var piece := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = float(part[0])
		cyl.bottom_radius = float(part[0])
		cyl.height = float(part[1])
		cyl.radial_segments = 10
		piece.mesh = cyl
		piece.position = Vector3(x, PALM + float(part[2]), 0)
		piece.material_override = _tool_material(part[3])
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		attach.add_child(piece)
	attach.add_child(_box(Vector3(0.05, 0.07, 0.16), Vector3(x, PALM, 0.07), _tool_material(Color(0.12, 0.12, 0.14))))


## Macaco: base com rodinhas, cabo até as mãos e travessa que passa pelas palmas de quem opera.
func _build_jack(role: String) -> void:
	var metal := _tool_material(Color(0.85, 0.2, 0.15))
	for m in _members:
		if not String(m["clip"]).begins_with(role):
			continue
		var base := _box(Vector3(0.42, 0.06, 0.5), Vector3.ZERO, metal)
		add_child(base)
		var handle := Node3D.new()
		add_child(handle)
		handle.add_child(_box(Vector3(0.04, 0.04, 1.0), Vector3(0, 0, -0.5), metal))
		var cross := Node3D.new()
		add_child(cross)
		cross.add_child(_box(Vector3(0.035, 0.035, 1.0), Vector3(0, 0, -0.5), metal))
		_jacks.append({"member": m, "base": base, "handle": handle, "cross": cross})


## Placa (pirulito): haste de alumínio que passa pelas duas palmas de quem segura e, na ponta, a
## placa redonda de duas faces: vermelha "FREIO" (pé no freio) e verde "1ª" (engata a primeira).
func _build_sign() -> void:
	for m in _members:
		if m["clip"] != "lollipop":
			continue
		var pole := Node3D.new()
		add_child(pole)
		pole.add_child(_cylinder(0.018, 1.0, _tool_material(Color(0.8, 0.82, 0.86)), false))
		var grip_mat := _tool_material(Color(0.1, 0.1, 0.12))
		var board := Node3D.new()
		add_child(board)
		board.add_child(_cylinder(0.235, 0.012, _tool_material(Color(0.96, 0.96, 0.96))))
		var red := _cylinder(0.215, 0.016, _tool_material(Color(0.86, 0.07, 0.09), 0.35))
		red.position.z = 0.006
		board.add_child(red)
		var green := _cylinder(0.215, 0.016, _tool_material(Color(0.08, 0.7, 0.22), 0.35))
		green.position.z = -0.006
		board.add_child(green)
		for face in 2:
			var label := Label3D.new()
			label.text = "FREIO" if face == 0 else "1ª"
			label.font_size = 96 if face == 0 else 150
			label.pixel_size = 0.0011
			label.outline_size = 14
			label.modulate = Color.WHITE
			label.outline_modulate = Color(0.08, 0.02, 0.02) if face == 0 else Color(0.02, 0.1, 0.04)
			label.double_sided = false
			label.shaded = false
			label.position.z = 0.016 if face == 0 else -0.016
			# (a face de trás fica de cabeça para baixo: a placa vira girando a haste)
			if face == 1:
				label.rotation.x = PI
			board.add_child(label)
		_sign = {"member": m, "pole": pole, "board": board, "grip": grip_mat}


func _update_sign() -> void:
	var m: Dictionary = _sign["member"]
	var rear := _palm(m, false)
	var front := _palm(m, true)
	var dir := (front - rear).normalized()
	var tip := rear + dir * POLE
	_stretch(_sign["pole"] as Node3D, rear - dir * 0.3, tip)
	# A face vermelha olha para o piloto; só na liberação a haste gira e mostra a verde
	var toward_driver := -global_transform.basis.z.normalized()
	var n := dir.cross(Vector3.UP).normalized()
	if n.dot(toward_driver) < 0.0:
		n = -n
	var x := Vector3.UP.cross(n).normalized()
	var basis := Basis(x, n.cross(x), n)
	basis = Basis(dir, smoothstep(0.0, 1.0, _green) * PI) * basis
	(_sign["board"] as Node3D).global_transform = Transform3D(basis, tip)


## O lugar da equipe: em volta do carro (sem a inclinação dele), em pé no chão do box.
func _seat(xf: Transform3D) -> Transform3D:
	var t := _flat(xf)
	t.origin.y = _ground
	return t


# ---------------------------------------------------------------------------
# Estabilizadores: mãos na carroceria
# ---------------------------------------------------------------------------
const STEADY_Z := -0.4
## Das palmas ao quadril de quem segura o carro (na animação) e quanto para dentro da borda elas ficam.
const STEADY_REACH := 0.5
const STEADY_INSET := 0.07
static var _profiles := {}


## Pontos da carroceria do carro (no espaço dele), para achar onde apoiar as mãos. Um por
## combinação de peças (guardado: várias equipes usam o mesmo).
func _body_points() -> PackedVector3Array:
	var slots := ["sidepods", "chassis", "engine_cover", "floor"]
	var key := ""
	for slot: String in slots:
		key += car.config.get_part(slot) + "/" if car.config else "?/"
	if _profiles.has(key):
		return _profiles[key]
	var pts := PackedVector3Array()
	var inv := car.global_transform.affine_inverse()
	for slot: String in slots:
		var part := car.assembly.get_part_node(slot)
		if part == null:
			continue
		var list := part.find_children("*", "MeshInstance3D", true, false)
		if part is MeshInstance3D:
			list.append(part)
		for mi: MeshInstance3D in list:
			if mi.mesh == null:
				continue
			var xf := inv * mi.global_transform
			for v in mi.mesh.get_faces():
				var q := xf * v
				if absf(q.z - STEADY_Z) < 0.32 and q.y > 0.25:
					pts.append(q)
	_profiles[key] = pts
	return pts


## Onde as duas palmas de um estabilizador apoiam (espaço do carro): [mão esquerda, mão direita].
## Em cima da carroceria, um pouco para dentro da borda de fora.
func _body_hold(side: float, z0: float) -> Array[Vector3]:
	var pts := _body_points()
	var out: Array[Vector3] = []
	# (de frente para o carro, a esquerda de quem está do lado +X é o lado +Z)
	for dz: float in [0.2 * side, -0.2 * side]:
		var zh := z0 + dz
		var edge := 0.0
		for q in pts:
			if absf(q.z - zh) < 0.08:
				edge = maxf(edge, q.x * side)
		if edge < 0.3:
			out.append(Vector3(side * 0.63, 0.58, zh))
			continue
		var x := edge - STEADY_INSET
		var top := 0.0
		for q in pts:
			if absf(q.z - zh) < 0.08 and absf(q.x * side - x) < 0.05:
				top = maxf(top, q.y)
		out.append(Vector3(side * x, top if top > 0.3 else 0.58, zh))
	return out


## IK dos dois braços de um estabilizador: os pulsos vão para alvos presos ao carro (as palmas
## ficam na superfície e sobem com ele nos macacos); liga só enquanto ele segura o carro.
func _steady_ik(m: Dictionary, hold: Array[Vector3], side: float) -> void:
	var skeleton := m["skeleton"] as Skeleton3D
	var node := m["node"] as Node3D
	var ik := TwoBoneIK3D.new()
	ik.name = "HoldIK"
	ik.setting_count = 2
	skeleton.add_child(ik)
	var targets: Array[Node] = []
	for i in 2:
		var prefix := "Left" if i == 0 else "Right"
		var target := Node3D.new()
		target.name = "CrewHold%s%s" % [prefix, "L" if side > 0.0 else "R"]
		car.assembly.add_child(target)
		# Palma para baixo, dedos para dentro: o pulso fica para fora do centro da palma
		target.position = car.assembly.transform.affine_inverse() * (hold[i] + Vector3(side * PALM, PALM_SKIN + 0.004, 0))
		var pole := Node3D.new()
		node.add_child(pole)
		pole.position = Vector3(0.7 if i == 0 else -0.7, 0.75, -0.1)
		ik.set_root_bone_name(i, prefix + "UpperArm")
		ik.set_middle_bone_name(i, prefix + "LowerArm")
		ik.set_end_bone_name(i, prefix + "Hand")
		ik.set_target_node(i, ik.get_path_to(target))
		ik.set_pole_node(i, ik.get_path_to(pole))
		targets.append(target)
	ik.influence = 0.0
	_steady.append({"member": m, "ik": ik, "targets": targets})


func _update_steady() -> void:
	for st in _steady:
		var t := _member_time(st["member"])
		var on := 0.0
		if phase in [Phase.WORK, Phase.HOLD] and not _finishing:
			on = smoothstep(0.34, 0.5, t) * (1.0 - smoothstep(WORK_DONE + 0.02, WORK_DONE + 0.2, t))
		(st["ik"] as SkeletonModifier3D).influence = on


## Transformação do carro sem inclinação (a equipe fica em pé no chão do box).
static func _flat(xf: Transform3D) -> Transform3D:
	var forward := xf.basis.z
	forward.y = 0.0
	if forward.length() < 0.01:
		forward = Vector3.FORWARD
	var basis := Basis.looking_at(-forward.normalized())
	return Transform3D(basis, xf.origin - Vector3.UP * 0.05)
