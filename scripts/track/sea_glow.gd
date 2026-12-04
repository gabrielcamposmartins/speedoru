extends RefCounted
## Iluminação noturna da Atlantis Abyss: a pista no fundo do mar não tem postes, então quem a
## ilumina à noite é o próprio cenário. A cada STEP m (lados alternados) há uma fonte de luz de
## verdade, escolhida pelo que existe naquele ponto:
##  * CORAL: onde há corais atrás do vidro do tubo (os do recife e das construções, a até CORAL_OUT m
##    do vidro e na altura da pista), eles acendem: um halo na cor dos corais do grupo e uma luz
##    dessa cor sobre a pista;
##  * JELLY: no tubo sem coral por perto, um trio de águas-vivas-lanterna bioluminescentes flutuando
##    junto do vidro (rosa, ciano ou violeta), com a luz na cor delas;
##  * RIB: onde nem a água-viva cabe (rocha encostada no vidro, ou a pista já chegando à linha
##    d'água), acende a lâmpada âmbar de bronze da nervura do tubo;
##  * LANTERN: no trecho emerso (Portão de Poseidon), postes de pedra com a lanterna de Atlântida
##    atrás da barreira, de luz quente.
## O túnel de cristal fica de fora (já tem os refletores dele).
##
## As luzes acendem com o período (apply_mood, chamado pela SeaWorld: apagadas de dia, fracas no
## entardecer, cheias à noite), sem sombra e sumindo com a distância (FADE_BEGIN): de dia nada muda
## além das águas-vivas e dos postes, que ficam lá apagados. Não entram no grupo "night_lights" dos
## postes das outras pistas: a dosagem da reta dos boxes (NightLightBalance, que segura os
## refletores das arquibancadas) as apagava quase todas ali. Os halos e as águas-vivas seguem o
## `night` global dos shaders. O servidor não cria nada disso.
##
## Sem class_name: a SeaReef carrega com preload e chama build() no fim da etapa "recifes".

enum Source { CORAL, JELLY, RIB, LANTERN }

## Distância entre as fontes ao longo da pista (m); os lados alternam.
const STEP := 30.0
## Corais que contam como "atrás do vidro": até isto do vidro (m) e nesta faixa de altura sobre a pista.
const CORAL_OUT := 9.0
const CORAL_LOW := -3.0
const CORAL_HIGH := 6.5
## Corais (somando os tamanhos) para o grupo virar fonte de luz.
const CORAL_MIN := 2.5
## Luz: altura sobre a pista, alcance e força por tipo de fonte (à noite), e onde começa a sumir.
const LIGHT_HEIGHT := 4.6
const LIGHT_RANGE := 28.0
## Queda com a distância (expoente de 1/d do Godot): baixa, para a luz chegar ao meio da pista (a
## fonte fica atrás do vidro, a ~10 m do meio) em vez de só acender a barreira.
const ATTENUATION := 0.4
## Facho das fontes de fora do tubo: meia-abertura (graus) e quanto além do meio da pista ele mira (m).
const SPOT_ANGLE := 72.0
const AIM_PAST := 1.5
const ENERGY := [10.0, 9.5, 5.0, 9.0]
const FADE_BEGIN := 170.0
const FADE_LENGTH := 50.0
## Águas-vivas-lanterna: distância do vidro, altura sobre a pista e tamanho.
const JELLY_OUT := 2.6
const JELLY_HEIGHT := 5.2
const JELLY_SCALE := 2.1
## Cores das águas-vivas (as três do jellyfish.gdshader: rosa, ciano, violeta) e o valor que as escolhe.
const JELLY_TINTS := [Color(1.0, 0.45, 0.85), Color(0.35, 0.95, 1.0), Color(0.7, 0.5, 1.0)]
const JELLY_KEYS := [0.15, 0.5, 0.85]
## Luz das lâmpadas de bronze e das lanternas: branco quente (um âmbar forte quase não aparecia no piso
## de vidro azul-escuro, que absorve o laranja).
const WARM := Color(1.0, 0.86, 0.68)
## Poste do trecho emerso: altura (m).
const POST_HEIGHT := 3.6
const VISIBILITY := 600.0

## O que foi criado na última geração (para os testes): [{kind, s, side, at, color}].
static var last: Array = []
static var _lights: Array[Light3D] = []


static func build(track: RaceTrack, parent: Node3D, reef_items: Array) -> void:
	last = []
	_lights.clear()
	if RaceTrack.server_mode or track.layout == null or not track.layout.undersea:
		return
	var p := track.path
	var tube := SeaTube.profile(track)
	var water := track.layout.water_level
	var root := Node3D.new()
	root.name = "SeaGlow"
	parent.add_child(root)
	var corals := _corals_by_glass(track, tube, reef_items)
	var count := maxi(int(round(p.length / STEP)), 1)
	var halos_xf: Array[Transform3D] = []
	var halos_col: Array[Color] = []
	var jelly_xf: Array[Transform3D] = []
	var jelly_data: Array[Color] = []
	var stone := MeshBuilder.new()
	var lamps := MeshBuilder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 40417
	for k in count:
		var s := p.length * k / count
		var i := p.index_at(s)
		if track.in_tunnel(i):
			continue
		var side := 1 if k % 2 == 0 else -1
		var road := p.points[i]
		var source := {}
		if tube.on[i] == 1:
			# Corais atrás do vidro (do lado da vez; senão, do outro)
			for sd: int in [side, -side]:
				var group := _coral_group(corals, s, sd, p.length)
				if not group.is_empty():
					var edge: float = tube.left[i] if sd > 0 else tube.right[i]
					source = {"kind": Source.CORAL, "side": sd, "color": group.color, "at": group.at,
						"light": _light_spot(track, s, i, sd, edge), "aim": p.frame_at(s, -sd * AIM_PAST, 0.0).origin}
					break
			if source.is_empty():
				# Águas-vivas-lanterna junto do vidro (onde há água e não há rocha)
				for sd: int in [side, -side]:
					var edge: float = tube.left[i] if sd > 0 else tube.right[i]
					var at := p.frame_at(s, sd * (edge + JELLY_OUT), JELLY_HEIGHT).origin
					if at.y < water - 3.0 and not SeaCanyon.in_rock(track, at, 1.6):
						var pick := rng.randi() % 3
						source = {"kind": Source.JELLY, "side": sd, "color": JELLY_TINTS[pick], "at": at, "pick": pick,
							"light": _light_spot(track, s, i, sd, edge), "aim": p.frame_at(s, -sd * AIM_PAST, 0.0).origin}
						break
			if source.is_empty():
				# A lâmpada de bronze da nervura do tubo
				var edge: float = tube.left[i] if side > 0 else tube.right[i]
				var at := p.frame_at(s, side * (edge - 0.9), 3.2).origin
				source = {"kind": Source.RIB, "side": side, "color": WARM, "at": at, "light": at + Vector3.UP * 1.2}
		elif road.y > water - 1.0:
			# Trecho emerso: poste de pedra com a lanterna de Atlântida atrás da barreira
			var lat := side * (p.half_width(i, side) + track.barrier[RaceTrack._si(side)][i] + 0.9)
			var base := p.frame_at(s, lat, -0.3).origin
			var top := base + Vector3.UP * (POST_HEIGHT + 0.3)
			_post(stone, lamps, base, top)
			source = {"kind": Source.LANTERN, "side": side, "color": WARM, "at": top, "light": top + Vector3.UP * 0.4}
		if source.is_empty():
			continue
		source["s"] = s
		last.append(source)
		var kind: int = source.kind
		var color: Color = source.color
		_light(root, source.light, color, ENERGY[kind], "%s%d" % [Source.keys()[kind].capitalize(), k], source.get("aim", Vector3.INF))
		match kind:
			Source.CORAL:
				halos_xf.append(Transform3D(Basis().scaled(Vector3.ONE * 4.2), source.at + Vector3.UP * 0.8))
				halos_col.append(color)
			Source.JELLY:
				for j in 3:
					var off := Vector3(rng.randf_range(-1.4, 1.4), rng.randf_range(-1.0, 1.2), rng.randf_range(-1.4, 1.4))
					var sc := JELLY_SCALE * rng.randf_range(0.75, 1.15)
					jelly_xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), source.at + off))
					jelly_data.append(Color(rng.randf(), JELLY_KEYS[int(source.pick)], 0.0, 0.0))
				halos_xf.append(Transform3D(Basis().scaled(Vector3.ONE * 3.4), source.at))
				halos_col.append(color)
	_halos(root, halos_xf, halos_col)
	_jellies(root, jelly_xf, jelly_data)
	if not stone.is_empty():
		var mi := MeshInstance3D.new()
		mi.name = "LanternPosts"
		mi.mesh = stone.commit(null, TrackMaterials.sea_stone("ruins", false, {"panel_size": 1.4, "grime_strength": 0.5,
			"moss_amount": 0.6, "coral_amount": 0.3}))
		lamps.commit(mi.mesh as ArrayMesh, SkyDeck.glow(0.0, 1.4, 3.6))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = VISIBILITY
		root.add_child(mi)
	var tally := [0, 0, 0, 0]
	for src: Dictionary in last:
		tally[int(src.kind)] += 1
	root.set_meta("sources", tally)
	print("SeaGlow: %d luzes (corais %d, águas-vivas %d, nervuras %d, lanternas %d)" % [last.size(), tally[0], tally[1], tally[2], tally[3]])


## Corais das peças do recife (SeaReef: [tipo, Transform3D, cor]) que ficam atrás do vidro do tubo:
## [{s, side, at, color, weight}].
static func _corals_by_glass(track: RaceTrack, tube: Dictionary, items: Array) -> Array:
	var p := track.path
	var kinds := [SeaReef.Kind.BRANCH, SeaReef.Kind.TABLE, SeaReef.Kind.BRAIN, SeaReef.Kind.TUBES, SeaReef.Kind.FAN, SeaReef.Kind.ANEMONE,
		SeaReef.Kind.PLATE, SeaReef.Kind.PILLAR, SeaReef.Kind.BARREL, SeaReef.Kind.SOFT, SeaReef.Kind.WHIP, SeaReef.Kind.MANTLE]
	var out := []
	for it: Array in items:
		if not int(it[0]) in kinds:
			continue
		var xf: Transform3D = it[1]
		var pr := p.project(xf.origin, false, false)
		if pr.y == INF:
			continue
		var i := p.index_at(pr.x)
		if tube.on[i] != 1:
			continue
		var side := 1 if pr.y > 0.0 else -1
		var edge: float = tube.left[i] if side > 0 else tube.right[i]
		var beyond := absf(pr.y) - edge
		var dy := xf.origin.y - p.points[i].y
		if beyond < 0.2 or beyond > CORAL_OUT or dy < CORAL_LOW or dy > CORAL_HIGH:
			continue
		out.append({"s": pr.x, "side": side, "at": xf.origin, "color": it[2] as Color, "weight": clampf(xf.basis.get_scale().y, 0.3, 3.0)})
	return out


## O grupo de corais atrás do vidro em volta de s, de um lado: {at (centro), color} ou {} se é pouco.
static func _coral_group(corals: Array, s: float, side: int, length: float) -> Dictionary:
	var sum := Vector3.ZERO
	var rgb := Vector3.ZERO
	var total := 0.0
	for c: Dictionary in corals:
		if int(c.side) != side:
			continue
		var ds := absf(fposmod(float(c.s) - s + length * 0.5, length) - length * 0.5)
		if ds > STEP * 0.5:
			continue
		var w: float = c.weight
		sum += (c.at as Vector3) * w
		var col: Color = c.color
		# (as cores vivas pesam mais: o grupo acende na cor do coral, não na média acinzentada)
		var vivid := w * (0.2 + col.s)
		rgb += Vector3(col.r, col.g, col.b) * vivid
		total += w
	if total < CORAL_MIN:
		return {}
	var mean := rgb / maxf(rgb.x + rgb.y + rgb.z, 0.001)
	var color := Color(mean.x, mean.y, mean.z)
	# (verde puro deixava a pedra com cara de radioativa: os verdes viram verde-água)
	var hue := color.h
	if hue > 0.2 and hue < 0.45:
		hue = 0.46
	# (o piso é de vidro azul-escuro: luz muito saturada de laranja ou vermelho quase não aparece
	# nele; as cores quentes ficam mais claras, com azul suficiente para acender a pista)
	var warm := hue < 0.18 or hue > 0.9
	color = Color.from_hsv(hue, clampf(color.s * 1.4, 0.35, 0.45 if warm else 0.62), 1.0)
	return {"at": sum / total, "color": color}


## Onde fica a luz de uma fonte de fora do tubo: logo depois do vidro, na altura LIGHT_HEIGHT; onde
## há arquibancada ou boxes entre a pista e o vidro, perto da pista (senão ficava atrás deles, longe).
static func _light_spot(track: RaceTrack, s: float, i: int, side: int, edge: float) -> Vector3:
	# (do lado dos boxes a barreira fica depois da pista dos boxes: conta só até o muro)
	var near: float = track.path.half_width(i, side) + minf(track.barrier[RaceTrack._si(side)][i], 4.0) + 3.0
	return track.path.frame_at(s, side * minf(edge + 0.6, near), LIGHT_HEIGHT).origin


## Luz de uma fonte. Com `aim` (as de fora do tubo: corais e águas-vivas), um facho largo apontado
## para a pista, que não acende a parede do cânion atrás dele; sem, uma luz para todos os lados (a
## lâmpada da nervura e os postes do trecho emerso, que também iluminam o que está em volta).
static func _light(root: Node3D, at: Vector3, color: Color, energy: float, node_name: String, aim := Vector3.INF) -> void:
	var light: Light3D
	if aim.is_finite():
		var spot := SpotLight3D.new()
		spot.spot_range = LIGHT_RANGE
		spot.spot_attenuation = ATTENUATION
		spot.spot_angle = SPOT_ANGLE
		spot.spot_angle_attenuation = 0.7
		light = spot
	else:
		var omni := OmniLight3D.new()
		omni.omni_range = LIGHT_RANGE
		omni.omni_attenuation = ATTENUATION
		light = omni
	light.name = node_name
	light.light_color = color
	light.light_energy = energy
	light.set_meta("base_energy", energy)
	# (sem brilho especular: no piso de vidro ele virava um clarão oval na borda da pista)
	light.light_specular = 0.0
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = FADE_BEGIN
	light.distance_fade_length = FADE_LENGTH
	light.visible = false
	_lights.append(light)
	root.add_child(light)
	if aim.is_finite():
		light.global_transform = Transform3D(Basis.looking_at(aim - at, Vector3.UP), at)
	else:
		light.global_position = at


## Halos coloridos (billboards aditivos, só à noite) sobre os corais acesos e as águas-vivas.
static func _halos(root: Node3D, xfs: Array[Transform3D], colors: Array[Color]) -> void:
	if xfs.is_empty():
		return
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/track/sea_glow_halo.gdshader")
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	for mmi in CityProps.add_chunked(root, "GlowHalos", xfs, colors, [[quad, mat, 0.0, VISIBILITY, false]]):
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# (o billboard gira para a câmera: a caixa do quad parado não o cobre de todos os lados)
		mmi.extra_cull_margin = 6.0


## Águas-vivas-lanterna: a malha das águas-vivas da SeaLife, maiores e mais fortes.
static func _jellies(root: Node3D, xfs: Array[Transform3D], data: Array[Color]) -> void:
	if xfs.is_empty():
		return
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/track/jellyfish.gdshader")
	mat.set_shader_parameter("intensity", 0.4)
	mat.set_shader_parameter("fade_distance", 260.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = SeaLife._jelly_mesh()
	mm.instance_count = xfs.size()
	mm.buffer = Grandstands.pack_buffer(xfs, data)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "LanternJellies"
	mmi.multimesh = mm
	mmi.set_meta("points", CityProps.origins(xfs))
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-20000, -400, -20000), Vector3(40000, 800, 40000))
	root.add_child(mmi)


## Poste de pedra do trecho emerso: base larga, fuste e a lanterna de Atlântida no alto.
static func _post(stone: MeshBuilder, lamps: MeshBuilder, base: Vector3, top: Vector3) -> void:
	var h := top.y - base.y
	stone.cylinder(Transform3D(Basis(), base + Vector3.UP * 0.25), 0.42, 0.34, 0.5, AtlantisRuins.STONE_DARK, 8)
	stone.cylinder(Transform3D(Basis(), base + Vector3.UP * (0.5 + (h - 1.3) * 0.5)), 0.24, 0.17, h - 1.3, AtlantisRuins.STONE, 8, false)
	stone.cylinder(Transform3D(Basis(), base + Vector3.UP * (h - 0.75)), 0.16, 0.3, 0.14, AtlantisRuins.STONE_DARK, 8)
	AtlantisRuins.lantern(stone, lamps, top)


## Período do dia: as luzes apagadas de dia, fracas no entardecer e cheias à noite.
static func apply_mood(time_of_day: int) -> void:
	var night := DaylightPresets.night_amount(time_of_day)
	for light in _lights:
		if is_instance_valid(light):
			light.visible = night > 0.05
			light.light_energy = float(light.get_meta("base_energy", 8.0)) * night
