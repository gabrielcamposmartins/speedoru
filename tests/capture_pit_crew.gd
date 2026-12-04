extends SceneTree
## Capturas da equipe de pit stop (precisa de janela):
##   godot --path . -s res://tests/capture_pit_crew.gd -- <pasta> --offline
## A equipe já está no box desde o começo. Fotografa: a equipe esperando (sem o carro), o trabalho
## (pistolas, troca dos pneus, macacos, placa), a liberação (todos abrindo caminho, placa verde), a
## volta à posição e a equipe pronta de novo; no fim, quantas equipes existem e as fases.

var out_dir := "user://captures"
var scene: Node3D
var manager: RaceManager
var cam: Camera3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			out_dir = a
	DirAccess.make_dir_recursive_absolute(out_dir)
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 10
	RaceSettings.opponents = 3
	RaceSettings.difficulty = 3
	RaceSettings.skip_menu = true
	scene = (load("res://scenes/tracks/monza.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	_run.call_deferred()


func _shot(file: String) -> void:
	for k in 2:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(file))
	print("salvo ", file)


func _wait(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame
		_sample_overlaps()


var _watched: Node
var _worst := {}


## Sobreposição: a cada quadro, a menor distância no chão entre o tronco (quadril, cabeça) de
## duas pessoas da equipe, e entre o pé de uma e o tronco ou o pé de outra.
func _sample_overlaps() -> void:
	if _watched == null or not is_instance_valid(_watched):
		return
	var members: Array = _watched.get("_members")
	var torso := []
	var feet := []
	for m in members:
		var sk := m["skeleton"] as Skeleton3D
		var t := []
		for bone in ["Hips", "Head"]:
			var p := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin
			t.append(Vector2(p.x, p.z))
		var f := []
		for bone in ["LeftFoot", "RightFoot"]:
			var p := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin
			f.append(Vector2(p.x, p.z))
		torso.append(t)
		feet.append(f)
	for i in members.size():
		for j in range(i + 1, members.size()):
			var d := INF
			for a: Vector2 in torso[i]:
				for b: Vector2 in torso[j]:
					d = minf(d, a.distance_to(b))
			var df := INF
			for a: Vector2 in feet[i]:
				for b: Vector2 in torso[j] + feet[j]:
					df = minf(df, a.distance_to(b))
			for a: Vector2 in feet[j]:
				for b: Vector2 in torso[i]:
					df = minf(df, a.distance_to(b))
			var key := "%s#%d x %s#%d" % [members[i]["clip"], i, members[j]["clip"], j]
			var was: Vector2 = _worst.get(key, Vector2(INF, INF))
			_worst[key] = Vector2(minf(was.x, d), minf(was.y, df))


func _report_overlaps(label: String) -> void:
	var bad := []
	for key in _worst:
		var v: Vector2 = _worst[key]
		if v.x < 0.45 or v.y < 0.08:
			bad.append("%s tronco %.2f pé %.2f" % [key, v.x, v.y])
	bad.sort()
	print("sobreposições (%s): %d pares com tronco a menos de 0,45 m ou pé a menos de 0,08 m" % [label, bad.size()])
	for line in bad:
		print("  ", line)


## Câmera em relação ao box: (lado, altura, frente) em metros.
func _view(box: Transform3D, offset: Vector3, target := Vector3.ZERO) -> void:
	var eye := box.origin + box.basis.x * offset.x + Vector3.UP * offset.y + box.basis.z * offset.z
	var at := box.origin + box.basis.x * target.x + Vector3.UP * (0.5 + target.y) + box.basis.z * target.z
	cam.global_transform = Transform3D(Basis(), eye).looking_at(at, Vector3.UP)


func _run() -> void:
	while manager.state != RaceManager.State.RACING:
		await process_frame
	var pe := manager.player_entry
	pe.car.player_controlled = false
	while manager._crew_cars.size() < manager.entries.size():
		await process_frame
	var crew: Node = manager._crew_cars.get(pe)
	_watched = crew
	print("equipes: ", manager._crew_cars.size(), " de ", manager.entries.size(), " carros; membros ", crew.get("_members").size(),
		"; parafusadeiras com som: ", (crew.get("_members") as Array).filter(func(m: Dictionary) -> bool: return m.has("sound")).size())
	cam = Camera3D.new()
	scene.add_child(cam)
	(scene.get_node("RaceCamera/Outline") as Node3D).reparent(cam, false)
	cam.current = true
	cam.fov = 50.0
	var box := manager.track.get_pit_box_transform(pe.garage)
	# Equipe pronta, esperando, com o lugar do carro livre
	_view(box, Vector3(6.5, 3.2, 5.5))
	await _wait(0.8)
	await _shot("pit_1_esperando.png")
	_view(box, Vector3(2.6, 1.5, 1.0), Vector3(0.0, 0.3, 1.2))
	await _shot("pit_1b_esperando_perto.png")
	manager.teleport_to_box(pe)
	manager.begin_player_pit(pe, 0.0)
	pe.pit_timer = 3.4
	manager.player_pit_timer = 3.4
	crew.set("_speed", 3.0 / 3.3)
	# A placa: quanto mostra a face verde enquanto o carro está parado (só deve virar na liberação)
	var green_during := [0.0]
	var sample := func() -> void:
		if pe.in_pit_stop:
			green_during[0] = maxf(green_during[0], float(crew.call("sign_green")))
	process_frame.connect(sample)
	box = pe.car.global_transform
	_view(box, Vector3(6.5, 3.2, 5.5))
	await _wait(0.3)
	await _shot("pit_2_pistolas.png")
	_view(box, Vector3(3.2, 1.3, 3.4), Vector3(0.6, 0.0, 1.6))
	await _wait(0.5)
	await _shot("pit_3_pneu_fora_perto.png")
	_view(box, Vector3(-6.0, 3.0, -5.5))
	await _wait(0.45)
	await _shot("pit_4_troca_tras.png")
	_view(box, Vector3(0.4, 7.5, 0.3))
	await _wait(0.4)
	await _shot("pit_5_de_cima.png")
	_view(box, Vector3(3.0, 1.6, 6.6), Vector3(0.0, 0.3, 2.6))
	await _wait(0.5)
	await _shot("pit_6_frente_placa.png")
	# Um instante antes da liberação: a placa ainda na vermelha, baixada na frente do piloto
	while pe.in_pit_stop and pe.pit_timer > 0.12 and manager.race_time < 300.0:
		await process_frame
	await _shot("pit_6b_placa_antes_de_liberar.png")
	while pe.in_pit_stop and manager.race_time < 300.0:
		await process_frame
	process_frame.disconnect(sample)
	# Liberação: a placa vira para a verde e sobe; todos abrem caminho (o carro do teste não anda;
	# some para a equipe voltar)
	await _wait(0.3)
	var green_after := float(crew.call("sign_green"))
	print("salvo [placa] %s parado, a placa fica na vermelha (verde no máximo %.2f); liberado, vira para a verde (%.2f depois de 0,3 s)" % [
		"OK" if green_during[0] < 0.01 and green_after > 0.99 else "FALHA", green_during[0], green_after])
	await _shot("pit_6c_placa_liberado.png")
	_view(box, Vector3(6.5, 3.2, 5.5))
	await _wait(0.4)
	await _shot("pit_7_liberado.png")
	_view(box, Vector3(0.4, 7.5, 0.3))
	await _wait(0.4)
	await _shot("pit_8_caminho_aberto_de_cima.png")
	print("fase depois da liberação: ", crew.get("phase"))
	pe.car.global_position += pe.car.global_basis.z * 60.0
	_view(box, Vector3(6.5, 3.2, 5.5))
	await _wait(1.3)
	await _shot("pit_9_voltando.png")
	await _wait(2.0)
	await _shot("pit_10_pronta_de_novo.png")
	print("fase no fim: ", crew.get("phase"), " (0 = pronta)")
	_report_overlaps("ciclo inteiro")
	# Segunda parada, depois de um conserto (o conserto recria as rodas do carro: a equipe guardava
	# as rodas antigas e o jogo travava aqui). De perto, na roda dianteira esquerda: o pneu velho
	# sai do cubo nas mãos de um, o novo entra nas mãos do outro.
	pe.car.repair()
	await _wait(0.3)
	manager.teleport_to_box(pe)
	manager.begin_player_pit(pe, 0.0)
	pe.pit_timer = 3.4
	manager.player_pit_timer = 3.4
	crew.set("_known", true)
	crew.set("_speed", 3.0 / 3.25)
	box = pe.car.global_transform
	_view(box, Vector3(2.3, 3.1, 0.3), Vector3(0.95, -0.1, 1.72))
	var last := 0.0
	for shot: Array in [[0.44, "a_maos_no_pneu"], [0.62, "b_pneu_saindo"], [0.85, "c_levando"], [1.3, "d_novo_chegando"],
			[1.62, "e_encaixando"], [1.85, "f_pistola"], [2.6, "g_recuando"]]:
		await _wait(float(shot[0]) - last)
		last = float(shot[0])
		await _shot("troca_%s.png" % shot[1])
		if shot[1] == "c_levando":
			# Estabilizador de perto: as palmas em cima da carroceria
			_view(box, Vector3(1.1, 2.6, -0.45), Vector3(0.75, 0.1, -0.4))
			await _shot("estabilizador_maos.png")
			_view(box, Vector3(0.9, 1.1, -2.2), Vector3(0.8, 0.15, -0.4))
			await _shot("estabilizador_lado.png")
			_view(box, Vector3(2.3, 3.1, 0.3), Vector3(0.95, -0.1, 1.72))
	_view(box, Vector3(-1.2, 1.5, 1.6), Vector3(0.0, 0.45, 0.6))
	await _shot("placa_depois_do_servico.png")
	while pe.in_pit_stop and manager.race_time < 300.0:
		await process_frame
	await _wait(0.5)
	print("segunda parada: fase ", crew.get("phase"), "; rodas visíveis ",
		(pe.car.get_wheels()[0] as Node).get_node("Visual_tyre").visible)
	quit()
