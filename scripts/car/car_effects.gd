class_name CarEffects
extends CarEffectsCore
## Efeitos visuais do carro ligados à pilotagem:
##  * Sombra de contato: uma mancha escura esfumada no chão, debaixo e em volta do carro (sempre
##    visível: à noite, com o sol baixo e na sombra dos prédios, onde não há sombra do sol; de dia
##    a sombra do sol continua por cima). É uma caixa com o shader car_ground_shadow.gdshader, que
##    acha o chão pela profundidade da tela e escurece a imagem pronta — vale também sobre o
##    reflexo e o brilho do piso, que um Decal não escurece.
##  * Marcas de pneu: fitas escuras no chão enquanto o carro freia forte, trava ou derrapa.
##  * Boost da bateria (F1Car.boost_active): rodas brilhando forte na cor do boost
##    (CarConfig.boost_color), luz nas rodas, rastro de luz e partículas de pó mágico.
##  * Neon embaixo do carro (CarConfig.neon_enabled / neon_color): brilho no chão (Decal emissivo),
##    luzes sob o assoalho e tubos de neon nas laterais; bem mais forte à noite.
##  * Rastro de partículas equipável (CarConfig.trail): ver CarParticles.
##  * Efeito extra equipável (CarConfig.extra_fx: fogo de escapamento, raios): ver car_extra_fx.gd.
##  * Luz traseira de F1 (lanterna central + LEDs das placas da asa): pisca quando o carro freia
##    (recuperando energia para a bateria); apagada/fraca no resto do tempo.
## A cada quadro roda no código nativo (CarEffectsCore, native/src/fx.rs); aqui são montados os
## nós, materiais e texturas.

## Marcas: vida (s); a velocidade mínima é skid_min_speed (CarEffectsCore).
@export var skid_lifetime := 45.0
@export var skid_width := 0.3
## Sombra de contato: força de dia e à noite (0 a 1) e o tamanho da caixa (largura, altura,
## comprimento, em m; a planta do carro tem ~2,0 × 5,6 m e a mancha passa ~0,5 m dela).
@export var shadow_opacity := 0.46
@export var shadow_opacity_night := 0.66
const SHADOW_BOX := Vector3(3.4, 1.0, 7.2)
const SHADOW_SHADER := "res://shaders/car/car_ground_shadow.gdshader"
## Efeitos extras (carregado ao montar: com preload este script, o do efeito e a cena do carro se
## carregariam em círculo).
const EXTRA_FX := "res://scripts/car/car_extra_fx.gd"

var car: F1Car
var _skids: Array[TrailRibbon] = []
var _trails: Array[TrailRibbon] = []
var _dust: Array[GPUParticles3D] = []
var _lights: Array[OmniLight3D] = []
var _shadow: MeshInstance3D
static var _shadow_material: ShaderMaterial
var _trail_material: StandardMaterial3D
var _dust_material: StandardMaterial3D
var _color := Color.WHITE
var _neon_decal: Decal
var _neon_lights: Array[OmniLight3D] = []
var _neon_tubes: MeshInstance3D
var _neon_material: StandardMaterial3D
var _brake_material: StandardMaterial3D
var _brake_light: OmniLight3D
var _brake_flares: Array[MeshInstance3D] = []
var _flare_material: StandardMaterial3D


func _ready() -> void:
	car = get_parent() as F1Car
	if car == null or Engine.is_editor_hint():
		return
	# Os filhos ficam prontos antes do F1Car: as rodas só existem depois do _ready dele.
	_setup.call_deferred()


func _setup() -> void:
	_build_shadow()
	var skid_mat := StandardMaterial3D.new()
	skid_mat.vertex_color_use_as_albedo = true
	skid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	skid_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	skid_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	skid_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	skid_mat.roughness = 1.0
	skid_mat.render_priority = 1
	_trail_material = StandardMaterial3D.new()
	_trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_trail_material.vertex_color_use_as_albedo = true
	_trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_trail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail_material.albedo_texture = _soft_line_texture()
	for i in car.get_wheels().size():
		var skid := TrailRibbon.new()
		skid.name = "SkidMark%d" % i
		skid.mode = TrailRibbon.Mode.GROUND
		skid.width = skid_width
		skid.lifetime = skid_lifetime
		skid.max_points = 700
		skid.min_spacing = 0.3
		skid.fade_start = 0.7
		skid.color = Color(0.03, 0.03, 0.035, 0.55)
		skid.material_override = skid_mat
		add_child(skid)
		_skids.append(skid)
		var trail := TrailRibbon.new()
		trail.name = "BoostTrail%d" % i
		trail.mode = TrailRibbon.Mode.BILLBOARD
		trail.width = 0.16
		trail.lifetime = 0.9
		trail.max_points = 120
		trail.min_spacing = 0.2
		trail.fade_start = 0.0
		trail.taper = true
		trail.material_override = _trail_material
		add_child(trail)
		_trails.append(trail)
		_dust.append(_make_dust())
		var light := OmniLight3D.new()
		light.name = "BoostLight%d" % i
		light.omni_range = 2.4
		light.light_energy = 0.0
		light.shadow_enabled = false
		# Ilumina o chão em volta da roda, não a carroceria (a asa "estourava" no bloom)
		light.light_cull_mask = 0xFFFFF & ~CarAssembly.OWN_LAYERS
		light.visible = false
		add_child(light)
		_lights.append(light)
	_build_neon()
	_build_brake_light()
	var particles := CarParticles.new()
	particles.name = "Particles"
	particles.car = car
	add_child(particles)
	var extra: Node3D = (load(EXTRA_FX) as GDScript).new()
	extra.name = "ExtraFx"
	extra.set("car", car)
	add_child(extra)
	car.parts_ready.connect(_on_parts_ready.call_deferred)
	_on_parts_ready.call_deferred()
	_core_setup(car, _skids, _trails, _dust, _lights, _dust_material, _neon_decal, _neon_lights, _neon_tubes,
		_neon_material, _brake_material, _brake_light, _brake_flares, _flare_material)


func _on_parts_ready() -> void:
	_retag_layers()
	_assign_brake_material()


# ---------------------------------------------------------------------------
# Texturas
# ---------------------------------------------------------------------------
static func _glow_texture() -> ImageTexture:
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var r := Vector2((x + 0.5) / s * 2.0 - 1.0, (y + 0.5) / s * 2.0 - 1.0).length()
			img.set_pixel(x, y, Color(1, 1, 1, clampf(pow(1.0 - r, 2.2), 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------------------
# Neon embaixo do carro
# ---------------------------------------------------------------------------
func _build_neon() -> void:
	_neon_decal = Decal.new()
	_neon_decal.name = "NeonGlow"
	_neon_decal.size = Vector3(3.6, 1.2, 6.6)
	_neon_decal.position = Vector3(0, 0.35, -0.15)
	var tex := _neon_texture()
	_neon_decal.texture_albedo = tex
	_neon_decal.texture_emission = tex
	_neon_decal.albedo_mix = 0.25
	_neon_decal.emission_energy = 0.0
	_neon_decal.normal_fade = 0.2
	_neon_decal.upper_fade = 0.3
	_neon_decal.lower_fade = 0.3
	_neon_decal.cull_mask = 0xFFFFF & ~CarAssembly.OWN_LAYERS
	_neon_decal.visible = false
	add_child(_neon_decal)
	for z: float in [1.2, -0.3, -1.7]:
		var light := OmniLight3D.new()
		light.name = "NeonLight"
		light.position = Vector3(0, 0.08, z)
		light.omni_range = 3.2
		light.omni_attenuation = 1.4
		light.shadow_enabled = false
		light.light_cull_mask = 0xFFFFF & ~CarAssembly.OWN_LAYERS
		light.visible = false
		add_child(light)
		_neon_lights.append(light)
	# Tubos de neon nas bordas do assoalho (vistos de lado)
	_neon_material = StandardMaterial3D.new()
	_neon_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_neon_material.emission_enabled = true
	_neon_material.emission_energy_multiplier = 3.0
	var mb := MeshBuilder.new()
	for x: float in [-0.8, 0.8]:
		mb.box(Transform3D(Basis(), Vector3(x, 0.075, -0.4)), Vector3(0.035, 0.035, 2.9), Color.WHITE)
	mb.box(Transform3D(Basis(), Vector3(0, 0.075, 1.6)), Vector3(0.5, 0.03, 0.03), Color.WHITE)
	_neon_tubes = MeshInstance3D.new()
	_neon_tubes.name = "NeonTubes"
	_neon_tubes.mesh = mb.commit()
	_neon_tubes.material_override = _neon_material
	_neon_tubes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_neon_tubes.visible = false
	add_child(_neon_tubes)


## Brilho oval e suave (mais largo que o carro).
static func _neon_texture() -> ImageTexture:
	var w := 64
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var p := Vector2((x + 0.5) / w * 2.0 - 1.0, (y + 0.5) / h * 2.0 - 1.0)
			var d := Vector2(p.x / 0.85, p.y / 0.92).length()
			var a := clampf(1.0 - smoothstep(0.35, 1.0, d), 0.0, 1.0)
			# Degradê também na cor: a emissão do decal não usa o alfa da textura
			img.set_pixel(x, y, Color(a * a, a * a, a * a, a * a))
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------------------
# Luz traseira de F1
# ---------------------------------------------------------------------------
func _build_brake_light() -> void:
	_brake_material = StandardMaterial3D.new()
	_brake_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_brake_material.albedo_color = Color(0.25, 0.02, 0.02)
	_brake_material.emission_enabled = true
	_brake_material.emission = Color(1.0, 0.05, 0.04)
	_brake_material.emission_energy_multiplier = 0.0
	_brake_light = OmniLight3D.new()
	_brake_light.name = "BrakeLight"
	_brake_light.position = Vector3(0, 0.4, -2.8)
	_brake_light.light_color = Color(1.0, 0.08, 0.05)
	_brake_light.omni_range = 4.5
	_brake_light.shadow_enabled = false
	_brake_light.light_cull_mask = 0xFFFFF & ~CarAssembly.OWN_LAYERS
	_brake_light.visible = false
	add_child(_brake_light)
	# Clarões (billboard) na lanterna central e nos LEDs das placas da asa traseira
	_flare_material = StandardMaterial3D.new()
	_flare_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flare_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flare_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flare_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_flare_material.albedo_texture = _glow_texture()
	_flare_material.albedo_color = Color(1.0, 0.1, 0.06, 0.0)
	for spot in [[Vector3(0, 0.255, -2.62), 0.9], [Vector3(0.5, 0.8, -2.93), 0.6], [Vector3(-0.5, 0.8, -2.93), 0.6]]:
		var flare := MeshInstance3D.new()
		flare.name = "BrakeFlare"
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * float(spot[1])
		flare.mesh = quad
		flare.material_override = _flare_material
		flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flare.position = spot[0]
		flare.visible = false
		add_child(flare)
		_brake_flares.append(flare)


## As lanternas traseiras (material Light_Red na asa traseira e na cobertura do motor, incluindo
## as cópias do sistema de dano) ganham um material próprio; os LEDs do volante continuam iguais.
func _assign_brake_material() -> void:
	var livery_red: Material = car.assembly.livery.materials.get("Light_Red")
	var inv := car.global_transform.affine_inverse()
	for node in car.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not (mi.mesh is ArrayMesh):
			continue
		if (inv * mi.global_transform * mi.get_aabb()).get_center().z > -1.4:
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var active := mi.get_active_material(s)
			if (src and src.resource_name == "Light_Red") or active == livery_red or active == _brake_material:
				mi.set_surface_override_material(s, _brake_material)


# ---------------------------------------------------------------------------
# Sombra de contato
# ---------------------------------------------------------------------------
func _build_shadow() -> void:
	if _shadow_material == null:
		_shadow_material = ShaderMaterial.new()
		_shadow_material.shader = load(SHADOW_SHADER)
		_shadow_material.set_shader_parameter("shape", _shadow_texture())
		_shadow_material.set_shader_parameter("box_size", SHADOW_BOX)
		# A origem do carro fica na altura do chão; a caixa, 10 cm acima
		_shadow_material.set_shader_parameter("ground", -0.1)
		_shadow_material.set_shader_parameter("opacity_day", shadow_opacity)
		_shadow_material.set_shader_parameter("opacity_night", shadow_opacity_night)
	var box := BoxMesh.new()
	box.size = SHADOW_BOX
	box.material = _shadow_material
	_shadow = MeshInstance3D.new()
	_shadow.name = "ContactShadow"
	_shadow.mesh = box
	_shadow.position = Vector3(0, 0.1, -0.15)
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.visibility_range_end = 220.0
	add_child(_shadow)


## Planta do carro (assoalho, asas e as quatro rodas) com a borda esfumada: 1 debaixo do carro,
## caindo até 0 a 50 cm dele. Cobre a caixa SHADOW_BOX (x = largura, y = comprimento, frente em cima).
static func _shadow_texture() -> ImageTexture:
	var w := 96
	var h := 200
	# [centro x, centro z, meia largura, meio comprimento] em metros (frente = z negativo)
	var parts := [
		[0.0, 0.1, 0.62, 2.0],
		[0.0, -2.5, 0.95, 0.25], [0.0, 2.5, 0.5, 0.3],
		[0.83, -1.72, 0.19, 0.36], [-0.83, -1.72, 0.19, 0.36],
		[0.78, 1.7, 0.22, 0.36], [-0.78, 1.7, 0.22, 0.36],
	]
	var img := Image.create(w, h, false, Image.FORMAT_R8)
	for y in h:
		for x in w:
			var p := Vector2(((x + 0.5) / w - 0.5) * SHADOW_BOX.x, ((y + 0.5) / h - 0.5) * SHADOW_BOX.z)
			var dist := 10.0
			for part: Array in parts:
				var q := Vector2(absf(p.x - part[0]) - part[2], absf(p.y - part[1]) - part[3])
				dist = minf(dist, Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length())
			var a := 1.0 - clampf(dist / 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(a * a, 0, 0))
	return ImageTexture.create_from_image(img)


## Tudo do carro só na camada CAR_LAYER (o neon de baixo e a luz de contorno usam isso);
## a cabeça do piloto continua na HEAD_LAYER, o volante e o corpo do piloto na INTERIOR_LAYER e o
## halo na HALO_LAYER.
func _retag_layers() -> void:
	for vi in car.find_children("*", "VisualInstance3D", true, false):
		if vi is Light3D or vi is Decal:
			continue
		var v := vi as VisualInstance3D
		if v.layers & (CarAssembly.HEAD_LAYER | CarAssembly.INTERIOR_LAYER | CarAssembly.HALO_LAYER):
			continue
		v.layers = CarAssembly.CAR_LAYER


# ---------------------------------------------------------------------------
# Pó mágico
# ---------------------------------------------------------------------------
func _make_dust() -> GPUParticles3D:
	if _dust_material == null:
		_dust_material = StandardMaterial3D.new()
		_dust_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_dust_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dust_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_dust_material.vertex_color_use_as_albedo = true
		_dust_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_dust_material.albedo_texture = _sparkle_texture()
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.3
	process.direction = Vector3(0, 1, 0)
	process.spread = 180.0
	process.initial_velocity_min = 0.3
	process.initial_velocity_max = 1.8
	process.gravity = Vector3(0, -0.6, 0)
	process.damping_min = 1.0
	process.damping_max = 2.0
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.scale_min = 0.5
	process.scale_max = 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.2))
	curve.add_point(Vector2(0.15, 1.0))
	curve.add_point(Vector2(1, 0.0))
	var scale_tex := CurveTexture.new()
	scale_tex.curve = curve
	process.scale_curve = scale_tex
	# Brilho piscando (cintila) e sumindo
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.35, 0.5, 0.65, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.5), Color(1, 1, 1, 1),
		Color(1, 1, 1, 0.4), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	process.color_ramp = ramp_tex
	# Algumas partículas brancas misturadas com as da cor do boost
	var tint := Gradient.new()
	tint.offsets = PackedFloat32Array([0.0, 0.75, 1.0])
	tint.colors = PackedColorArray([Color(1, 1, 1), Color(1, 1, 1), Color(1.6, 1.6, 1.6)])
	var tint_tex := GradientTexture1D.new()
	tint_tex.gradient = tint
	process.color_initial_ramp = tint_tex
	var dust := GPUParticles3D.new()
	dust.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	quad.material = _dust_material
	dust.draw_pass_1 = quad
	dust.amount = 70
	dust.lifetime = 1.1
	dust.local_coords = false
	dust.emitting = false
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 30, 80))
	dust.top_level = true
	add_child(dust)
	return dust


## Estrelinha de 4 pontas com centro brilhante.
static func _sparkle_texture() -> ImageTexture:
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var p := Vector2((x + 0.5) / s * 2.0 - 1.0, (y + 0.5) / s * 2.0 - 1.0)
			var core := exp(-p.length_squared() * 18.0)
			var rays := exp(-absf(p.x) * 22.0) * (1.0 - absf(p.y)) + exp(-absf(p.y) * 22.0) * (1.0 - absf(p.x))
			var a := clampf(core + rays * 0.9, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## Gradiente transversal da fita (bordas suaves, miolo claro).
static func _soft_line_texture() -> ImageTexture:
	var img := Image.create(32, 1, false, Image.FORMAT_RGBA8)
	for x in 32:
		var u := (x + 0.5) / 32.0 * 2.0 - 1.0
		var a := clampf(1.0 - absf(u), 0.0, 1.0)
		var core := clampf(1.0 - absf(u) * 3.0, 0.0, 1.0)
		img.set_pixel(x, 0, Color(1.0, 1.0, 1.0, a * a).lerp(Color(1, 1, 1, 1), core))
	return ImageTexture.create_from_image(img)
