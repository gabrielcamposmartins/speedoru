extends Node3D
## O céu de Las Vegas à noite (filho de CityLandmarks, só nas cidades "modern"):
##   * holofotes de estreia no alto das torres de cassino mais perto da pista: pares de feixes
##     (searchlight.gdshader) varrendo o céu, cruzando um com o outro, brancos e coloridos;
##   * fogos de artifício (vegas_firework.gdshader) estourando sobre a Strip, a reta dos boxes e a
##     Sphere, cada ponto no seu ritmo.
## De dia os dois ficam apagados (os shaders usam o `night` global).

const SWEEPERS := 9
const SWEEP_SPACING := 260.0
const BEAM_LENGTH := 1100.0
const SWEEP_TILT := 0.6
const FIREWORKS := 8
const FIREWORK_SIZE := 330.0
const BEAM_COLORS := [Color(0.9, 0.95, 1.0), Color(1.0, 0.45, 0.85), Color(0.45, 0.85, 1.0), Color(1.0, 0.85, 0.5), Color(0.7, 0.55, 1.0)]

var _pairs: Array = []  # [feixe a, feixe b, fase, velocidade]
var _t := 0.0


static func build(track: RaceTrack, city: TrackCity, parent: Node3D) -> Node3D:
	var node: Node3D = load("res://scripts/track/vegas_sky.gd").new()
	node.name = "VegasSky"
	parent.add_child(node)
	node.call("_searchlights", track, city)
	node.call("_fireworks", track)
	return node


func _searchlights(track: RaceTrack, city: TrackCity) -> void:
	# As torres com letreiro mais perto da pista, afastadas umas das outras
	var towers: Array = []
	for b: Dictionary in city.data["buildings"]:
		if int(b.get("v", 0)) != 1 or not b.has("td") or float(b["t"]) < 55.0 or CityLandmarks.replaces(b):
			continue
		var p: Array = b["p"]
		var c := Vector2.ZERO
		for i in range(0, p.size(), 2):
			c += Vector2(p[i], p[i + 1])
		c /= p.size() / 2.0
		towers.append([float(b["td"]), TrackCity.to_world(c.x, c.y, float(b["t"]) + 2.0)])
	towers.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var picked: Array[Vector3] = []
	for tower: Array in towers:
		var at: Vector3 = tower[1]
		var far := true
		for q in picked:
			if q.distance_to(at) < SWEEP_SPACING:
				far = false
				break
		if far:
			picked.append(at)
		if picked.size() >= SWEEPERS:
			break
	var mesh := SkyBeams.beam_mesh(BEAM_LENGTH, 0.8, 26.0, 20)
	var mats := {}
	for k in picked.size():
		var color: Color = BEAM_COLORS[k % BEAM_COLORS.size()]
		if not mats.has(color):
			var mat := ShaderMaterial.new()
			mat.shader = load("res://shaders/track/searchlight.gdshader")
			mat.set_shader_parameter("beam_length", BEAM_LENGTH)
			mat.set_shader_parameter("beam_color", color)
			mat.set_shader_parameter("day_strength", 0.0)
			mat.set_shader_parameter("night_strength", 0.34)
			mats[color] = mat
		var pair := []
		for side in 2:
			var beam := MeshInstance3D.new()
			beam.name = "Searchlight%d_%d" % [k, side]
			beam.mesh = mesh
			beam.material_override = mats[color]
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			beam.custom_aabb = AABB(Vector3(-BEAM_LENGTH, 0.0, -BEAM_LENGTH), Vector3(BEAM_LENGTH * 2.0, BEAM_LENGTH, BEAM_LENGTH * 2.0))
			add_child(beam)
			beam.global_position = picked[k] + Vector3(side * 3.0 - 1.5, 0.0, 0.0)
			pair.append(beam)
		_pairs.append([pair[0], pair[1], k * 1.9, 0.16 + 0.04 * (k % 3)])
	set_meta("searchlights", picked.size())
	_sweep()


func _fireworks(track: RaceTrack) -> void:
	var p := track.path
	var mesh := QuadMesh.new()
	mesh.size = Vector2(FIREWORK_SIZE, FIREWORK_SIZE)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/track/vegas_firework.gdshader")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2023
	for k in FIREWORKS:
		# Espalhados pela volta, 220–420 m para fora da pista (para dentro dela ficam os boxes e a Sphere)
		var s := (k + 0.5) * p.length / FIREWORKS
		var side := 1.0 if k % 2 == 0 else -1.0
		var at := p.frame_at(s, side * rng.randf_range(220.0, 420.0), 0.0).origin
		at.y = p.position_at(s).y + rng.randf_range(250.0, 340.0)
		var fw := MeshInstance3D.new()
		fw.name = "Firework%d" % k
		fw.mesh = mesh
		fw.material_override = mat
		fw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fw.set_instance_shader_parameter("offset", rng.randf())
		fw.set_instance_shader_parameter("seed", float(k) * 13.7)
		fw.custom_aabb = AABB(Vector3.ONE * -FIREWORK_SIZE, Vector3.ONE * FIREWORK_SIZE * 2.0)
		add_child(fw)
		fw.global_position = at
	set_meta("fireworks", FIREWORKS)


func _process(delta: float) -> void:
	_t += delta
	_sweep()


## Cada par cruza os feixes: um inclina para um lado e o outro para o oposto, girando devagar.
func _sweep() -> void:
	for pair: Array in _pairs:
		var phase: float = pair[2] + _t * float(pair[3])
		var tilt := SWEEP_TILT * (0.35 + 0.65 * sin(phase * 1.7))
		var turn := phase * 0.6
		for side in 2:
			var beam: MeshInstance3D = pair[side]
			var lean := tilt if side == 0 else -tilt
			var dir := Vector3(sin(lean) * cos(turn), cos(lean), sin(lean) * sin(turn))
			var x := dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.RIGHT).normalized()
			beam.global_basis = Basis(x, dir, x.cross(dir))
