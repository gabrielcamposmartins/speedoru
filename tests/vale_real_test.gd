extends SceneTree
## Teste do Circuito Vale Real (sem janela):
##   godot --headless --path . -s res://tests/vale_real_test.gd
## Gera a pista e confere: comprimento e desnível; o tema (pedra de castelo nas construções, asfalto
## com reflexo, panos de brasão); os dados do mundo (rio, lago, lugares); o terreno (cavado no rio e
## no lago, abaixo do asfalto na pista toda, alto no morro do castelo); a Ponte da Cascata (asfalto,
## tabuleiro com colisão até o parapeito, vão embaixo); o Túnel da Mina (sem alambrado, vão livre);
## vão livre e nada acima do asfalto na volta inteira (o Portão e o Arco da Largada não têm colisão
## sobre a pista); pisos do grid e dos boxes; as construções (castelo, portão, ponte, mina, vila,
## estátuas, moinho) e as áreas sem árvores; e um carro parado na ponte, no túnel e na subida do portão.

var scene: Node3D
var track: RaceTrack
var car: F1Car
var failures := 0
const PROFILE := "user://test_vale_real_profile.cfg"


func _initialize() -> void:
	RaceSettings.track = "vale_real"
	RaceSettings.mode = RaceSettings.Mode.PRACTICE
	RaceSettings.skip_menu = true
	var profile := root.get_node_or_null("Profile") as PlayerProfile
	if profile:
		PlayerProfile.save_path = PROFILE
		profile.reset_profile()
	scene = (load("res://scenes/tracks/vale_real.tscn") as PackedScene).instantiate()
	scene.set("start_light_sequence", false)
	root.add_child(scene)
	track = scene.get_node("Track")
	car = scene.get_node("F1Car")
	car.player_controlled = false
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


## Primeiro piso de cima para baixo a partir de `from` (até 4 m abaixo de pos).
func _hit_below(pos: Vector3, from := 3.0) -> Dictionary:
	var space := track.get_world_3d().direct_space_state
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * from, pos - Vector3.UP * 4.0))


func _surface_at(pos: Vector3, from := 3.0) -> int:
	var hit := _hit_below(pos, from)
	if hit.is_empty():
		return -1
	return TrackSurface.of_body(hit.collider)


func _run() -> void:
	while not track.is_built:
		await process_frame
	await _frames(3)
	var p := track.path
	var gen := track.get_node("Generated")
	print("Comprimento: %.0f m, %d amostras" % [p.length, p.size()])
	_check(absf(p.length - 5147.0) < 30.0, "comprimento perto de 5.147 m")
	var lo := INF
	var hi := -INF
	for v in p.points:
		lo = minf(lo, v.y)
		hi = maxf(hi, v.y)
	print("Elevação: %.1f a %.1f m" % [lo, hi])
	_check(hi - lo > 15.0 and hi - lo < 24.0, "desnível de ~19 m (vila ao Grampo do Castelo)")
	_check(p.crossings.is_empty(), "sem cruzamentos")

	# Tema
	_check(track.layout.medieval and TrackMaterials.stone, "pista medieval: construções em pedra de castelo")
	var barrier_mat := TrackMaterials.barrier() as ShaderMaterial
	_check(barrier_mat != null and barrier_mat.shader.resource_path.ends_with("castle_stone.gdshader"), "barreiras com o shader de pedra")
	var ads := TrackMaterials.ads() as ShaderMaterial
	var atlas: Texture2D = ads.get_shader_parameter("atlas") if ads else null
	_check(atlas != null and atlas.resource_path.ends_with("heraldry_atlas.png"), "anúncios trocados pelos panos de brasão")
	_check(TrackMaterials.shine == "royal", "asfalto com o reflexo do reino")
	var fence := gen.get_node_or_null("Barriers/Fence") as MeshInstance3D
	_check(fence == null or fence.mesh == null or fence.mesh.get_surface_count() == 0, "sem alambrado sobre as barreiras")

	# Mundo
	var w := RoyalWorld.of(track)
	_check(w != null, "dados do mundo carregados")
	if w == null:
		_finish()
		return
	var bridge := w.span("bridge")
	var tunnel := w.span("tunnel")
	var village := w.span("village")
	var gate := w.at("gate")
	_check(bridge.y - bridge.x > 50.0 and tunnel.y - tunnel.x > 200.0 and village.y - village.x > 300.0, "ponte, túnel e vila com trecho")
	_check(track.has_tunnel() and absf(track.layout.tunnel.x - tunnel.x) < 1.0, "o túnel do layout é o da mina")
	_check(w.river.size() > 20 and w.water_sd(w.lake_center.x, w.lake_center.y) < -20.0, "rio e lago")
	var mid := (bridge.x + bridge.y) * 0.5
	var on_bridge := p.position_at(mid)
	_check(w.water_sd(on_bridge.x, on_bridge.z) < 0.0, "o rio passa sob o meio da ponte")
	# A água só chega perto da pista na ponte
	var wet := 0
	for i in p.size():
		var s := p.s_at(i)
		if not track.in_span(s, bridge.x, bridge.y) and w.water_sd(p.points[i].x, p.points[i].z) < 25.0:
			wet += 1
	_check(wet == 0, "água longe da pista fora da ponte (%d amostras)" % wet)

	# Terreno
	var t := track.terrain
	_check(t != null and t.has_relief, "terreno com relevo")
	_check(t.height_at(w.lake_center.x, w.lake_center.y) < w.water_level - 0.5, "lago cavado no terreno")
	_check(t.height_at(on_bridge.x, on_bridge.z) < w.water_level, "leito do rio sob a ponte (%.1f m abaixo do asfalto)" % (on_bridge.y - t.height_at(on_bridge.x, on_bridge.z)))
	_check(t.height_at(w.castle_center.x, w.castle_center.y) > w.castle_base - 3.0, "morro do castelo (%.0f m)" % t.height_at(w.castle_center.x, w.castle_center.y))
	var poking := 0
	var worst := 0.0
	for i in range(0, p.size(), 2):
		for lat: float in [-0.9, -0.5, 0.0, 0.5, 0.9]:
			var side := 1 if lat > 0.0 else -1
			var pos: Vector3 = p.points[i] + p.lefts[i] * lat * p.half_width(i, side)
			var g := t.height_at(pos.x, pos.z)
			if g > pos.y + TrackRoad.ROAD_Y - 0.01:
				poking += 1
				worst = maxf(worst, g - pos.y)
	_check(poking == 0, "terreno abaixo do asfalto (%d pontos, pior %.2f m)" % [poking, worst])

	# Ponte da Cascata: asfalto no meio; entre a borda e o parapeito, o tabuleiro (escape) na altura
	# da pista — embaixo dele o terreno está cavado
	_check(_surface_at(on_bridge) == TrackSurface.Type.ASPHALT, "asfalto no meio da ponte")
	var deck_ok := true
	for s: float in [bridge.x + 8.0, mid, bridge.y - 8.0]:
		var i := p.index_at(s)
		for side: int in [1, -1]:
			var pos := p.position_at(s, side * (p.half_width(i, side) + 1.0))
			var hit := _hit_below(pos, 2.0)
			if hit.is_empty() or TrackSurface.of_body(hit.collider) != TrackSurface.Type.RUNOFF or absf(hit.position.y - pos.y) > 0.15:
				deck_ok = false
	_check(deck_ok, "tabuleiro da ponte com colisão até o parapeito")
	var bi := p.index_at(mid)
	_check(track.barrier_kind[0][bi] == RaceTrack.Barrier.CONCRETE and track.barrier[0][bi] < 3.0, "parapeito de pedra colado na pista na ponte")
	_check(gen.get_node_or_null("River/Bridge") != null and gen.get_node_or_null("River/BridgeDeck") != null, "estrutura da ponte")
	_check(gen.get_node_or_null("River/Water") != null and gen.get_node_or_null("River/Falls") != null and gen.get_node_or_null("River/Cliff") != null,
		"água, cachoeira e paredão")
	_check(RoyalRiver.soffit(mid - bridge.x, bridge.y - bridge.x, on_bridge.y, w.water_level) > w.water_level + 2.5, "arco do meio alto sobre a água")

	# Vão livre e nada acima do asfalto na volta toda
	var space := track.get_world_3d().direct_space_state
	var blocked := 0
	for s in range(0, int(p.length), 6):
		for lat: float in [-4.0, 0.0, 4.0]:
			var pos := p.position_at(s, lat)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.5, pos + Vector3.UP * 5.0))
			if not hit.is_empty():
				blocked += 1
				if blocked <= 6:
					print("    s=%d lat %.0f: %s a %.1f m acima" % [s, lat, hit.collider.get_path(), hit.position.y - pos.y])
	_check(blocked == 0, "vão livre de 5 m sobre a pista toda (%d pontos)" % blocked)
	var bumps := 0
	for s in range(0, int(p.length), 2):
		for lat: float in [-0.85, 0.0, 0.85]:
			var i := p.index_at(s)
			var pos := p.position_at(s, lat * p.half_width(i, 1 if lat > 0.0 else -1))
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.2, pos - Vector3.UP * 0.5))
			if hit.is_empty() or hit.collider is RigidBody3D:
				continue
			var type := TrackSurface.of_body(hit.collider)
			if not type in [TrackSurface.Type.ASPHALT, TrackSurface.Type.KERB] or hit.position.y > pos.y + 0.08:
				bumps += 1
				if bumps <= 6:
					print("    s=%d lat %.2f: %s a %.2f m" % [s, lat, (hit.collider as Node).name, hit.position.y - pos.y])
	_check(bumps == 0, "nada acima do asfalto na pista toda (%d pontos)" % bumps)

	# Grid e boxes
	var grid_ok := true
	for slot in 20:
		grid_ok = grid_ok and _surface_at(track.get_grid_transform(slot).origin) == TrackSurface.Type.ASPHALT
	_check(grid_ok, "posições do grid no asfalto")
	var boxes_ok := true
	for g in track.layout.garage_count:
		boxes_ok = boxes_ok and _surface_at(track.get_pit_box_transform(g).origin) == TrackSurface.Type.ASPHALT
	_check(boxes_ok, "vagas dos boxes na pista dos boxes")
	_check(track.start_lights != null, "luzes de largada no Arco da Largada")
	_check(fposmod(track.layout.pit_exit_s, p.length) < w.span("Reta Real").y - 5.0, "saída dos boxes antes dos Esses da Floresta")

	# Construções
	for path: String in ["MineTunnel/Rock", "MineTunnel/Hill", "MineTunnel/Timber", "MineTunnel/Floor", "Castle/Keep", "Castle/Gate",
			"Village", "Village/Paving", "Royal/Props", "Royal/Details", "Royal/Windmill", "Royal/Windmill/Sails"]:
		_check(gen.get_node_or_null(path) != null, "nó %s" % path)
	_check(gen.get_node_or_null("Scenery/Blimp0") == null, "sem dirigíveis de anúncio")
	var lights := 0
	for l in get_nodes_in_group("night_lights"):
		if track.is_ancestor_of(l):
			lights += 1
	_check(lights > 60, "luzes para a noite (%d)" % lights)
	# Áreas sem árvores: rio, lago, poço e castelo (longe da pista) e a vila, o morro da mina...
	_check(track.wide_footprints.size() >= 4, "áreas sem árvores longe da pista (%d)" % track.wide_footprints.size())
	_check(TrackTrees._in_wide_footprint(track, w.lake_center.x, w.lake_center.y), "sem árvores no lago")
	_check(TrackTrees._in_wide_footprint(track, w.castle_center.x, w.castle_center.y), "sem árvores no castelo")
	var tunnel_mid := p.position_at((tunnel.x + tunnel.y) * 0.5, 20.0)
	_check(TrackTrees._in_footprint(track, tunnel_mid.x, tunnel_mid.z), "sem árvores no morro da mina")
	# O terreno em volta da vila e do portão fica plano até o fundo das construções
	var flat_ok := true
	for s: float in [village.x + 80.0, village.y - 80.0, gate]:
		var i := p.index_at(s)
		for side: int in [1, -1]:
			var pos := track.edge_point(i, side, track.barrier[RaceTrack._si(side)][i] + 20.0)
			if absf(t.height_at(pos.x, pos.z) - p.points[i].y) > 0.6:
				flat_ok = false
	_check(flat_ok, "chão plano sob a vila e as torres do portão")

	await _parked_test(mid, "na ponte")
	await _parked_test((tunnel.x + tunnel.y) * 0.5, "no túnel")
	await _parked_test(gate, "na subida do portão")
	_finish()


func _finish() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PROFILE))
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)


## Carro parado (freio de mão) em s: assenta na pista certa (sem afundar) e não desliza.
func _parked_test(s: float, label: String) -> void:
	car.global_transform = track.path.frame_at(s, 0.0, 0.3)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.throttle_input = 0.0
	car.brake_input = 1.0
	car.reset_physics_interpolation()
	await _physics(240)
	var pr := track.path.project(car.global_position)
	var height := car.global_position.y - track.path.position_at(pr.x, pr.y).y
	var moved := fposmod(pr.x - s + track.path.length * 0.5, track.path.length) - track.path.length * 0.5
	print("  %s: altura %.2f m, andou %.2f m" % [label, height, moved])
	_check(height > -0.2 and height < 1.0, "carro apoiado na pista %s" % label)
	_check(absf(moved) < 1.5, "carro freado não desliza %s" % label)


func _frames(n: int) -> void:
	for k in n:
		await process_frame


func _physics(n: int) -> void:
	for k in n:
		await physics_frame
