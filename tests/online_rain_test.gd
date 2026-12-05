extends SceneTree
## Chuva que começa e para durante uma corrida online: um servidor hospedado (outro processo) e um
## cliente de verdade neste, numa sala com bots.
##   godot --headless --path . -s res://tests/online_rain_test.gd -- --offline
## O plano de chuva do servidor é fixado por SPEEDORU_RAIN_PLAN (começa aos 3% do percurso e para
## aos 16%). Confere no CLIENTE que a corrida larga seca, que a chuva chega (aviso, chuva
## engrossando, pista molhando no carro dele, céu e chão) e que ela para e a pista seca: o clima de
## agora vem do servidor no estado da prova ("wx").
## Arquivos de teste: user://test_online_rain_* (apagados no fim).

const PORT := 7369
const DIR := "user://test_online_rain_host"
const Weather := preload("res://scripts/race/weather.gd")

var failures := 0
var host: LocalHost
var net: Node
var notices: Array = []


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _wait_for(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while not cond.call() and t < timeout:
		await create_timer(0.05).timeout
		t += 0.05
	return cond.call()


func _clean() -> void:
	var abs_dir := ProjectSettings.globalize_path(DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		for f in DirAccess.get_files_at(abs_dir):
			DirAccess.remove_absolute(abs_dir.path_join(f))
		DirAccess.remove_absolute(abs_dir)
	for f in ["user://test_online_rain_a.cfg", "user://test_online_rain_profile.cfg"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))


func _rm() -> RaceManager:
	if current_scene == null or not current_scene.has_node("RaceManager"):
		return null
	return current_scene.get_node("RaceManager") as RaceManager


func _run() -> void:
	_clean()
	PlayerProfile.save_path = "user://test_online_rain_profile.cfg"
	(root.get_node("Profile") as PlayerProfile).reset_profile()
	net = root.get_node("Net")
	net.account_file = "user://test_online_rain_a.cfg"
	# (o processo do servidor herda o ambiente deste)
	OS.set_environment("SPEEDORU_RAIN_PLAN", "0.03,0.16")
	host = LocalHost.new()
	host.dir = DIR
	host.auto_join = false
	root.add_child(host)
	host.start(PORT)
	_check(await _wait_for(func() -> bool: return host.log_lines.any(func(l: String) -> bool: return l.contains("pistas do servidor prontas")), 120.0),
		"servidor no ar")
	net.connect_to_server("127.0.0.1", PORT)
	_check(await _wait_for(func() -> bool: return net.online, 20.0), "cliente conectado")
	var r: Dictionary = await net.request("room_create", {"kind": "custom", "name": "Chuva"})
	_check(r.get("ok", true) != false, "sala criada")
	# Clima "Chuva" na sala: o sorteio dá chuva sempre; o plano do servidor é o do teste
	await net.request("room_settings", {"track": "monza", "laps": 3, "bots": true, "cars": 6, "difficulty": 2, "weather": 1, "line_guide": false})
	await net.request("room_start")
	var loaded := await _wait_for(func() -> bool:
		var m := _rm()
		return m != null and m.net_client != null and m.player_entry != null, 180.0)
	_check(loaded, "corrida carregada no cliente")
	if not loaded:
		await _finish()
		return
	var rm := _rm()
	rm.infraction.connect(func(e: RaceEntry, title: String, _detail: String, _pen: bool) -> void:
		if e == rm.player_entry:
			notices.append(title))
	var pe := rm.player_entry
	var racing := await _wait_for(func() -> bool: return rm.state == RaceManager.State.RACING, 120.0)
	_check(racing, "largada")
	print("== Largada seca (o plano é do servidor) ==")
	_check(rm.rain_planned and rm.rain_plan.is_empty(), "o cliente sabe que há chuva nesta corrida, mas não o plano")
	_check(not rm.rain and rm.wet < 0.05 and rm.rain_level < 0.05 and pe.car.track_wet < 0.05,
		"na largada não chove e a pista está seca no cliente (chuva %.2f, pista %.2f)" % [rm.rain_level, rm.wet])
	var daylight := get_first_node_in_group("daylight") as Daylight
	_check(daylight != null and daylight.rain_amount < 0.05 and Daylight.current_wet < 0.05, "céu do horário e chão seco")

	print("== A chuva chega pelo estado do servidor ==")
	var t0 := Time.get_ticks_msec()
	var started := await _wait_for(func() -> bool: return rm.rain, 150.0)
	_check(started, "começa a chover no cliente (%.0f s depois da largada)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var level_at_start := rm.rain_level
	_check(await _wait_for(func() -> bool: return notices.has("COMEÇOU A CHOVER"), 5.0), "o aviso COMEÇOU A CHOVER chega ao jogador")
	_check(pe.pit_compound == CarConfig.TyreCompound.WET, "o pit stop dele passa a estar marcado com o pneu de chuva")
	var seen := {"steps": 0, "last": -1.0}
	var wet_ok := await _wait_for(func() -> bool:
		if rm.wet != float(seen["last"]):
			seen["last"] = rm.wet
			seen["steps"] = int(seen["steps"]) + 1
		return rm.wet >= Weather.WET_LINE, 60.0)
	_check(level_at_start < 0.5 and wet_ok and int(seen["steps"]) > 20, "a pista molha aos poucos no cliente (%d passos até %.2f)" % [int(seen["steps"]), rm.wet])
	_check(is_equal_approx(pe.car.track_wet, rm.wet) and is_equal_approx(Daylight.current_wet, rm.wet) and daylight.rain_amount > 0.5,
		"o carro do jogador, o chão e o céu acompanham (carro %.2f, chão %.2f, céu %.2f)" % [pe.car.track_wet, Daylight.current_wet, daylight.rain_amount])
	var others := true
	for e in rm.entries:
		others = others and is_equal_approx(e.car.track_wet, rm.wet)
	_check(others, "os outros carros também, no cliente")

	print("== A chuva para ==")
	var stopped := await _wait_for(func() -> bool: return not rm.rain, 200.0)
	_check(stopped, "para de chover no cliente (%.0f s depois da largada)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	_check(await _wait_for(func() -> bool: return notices.has("A CHUVA PAROU"), 5.0), "o aviso A CHUVA PAROU chega ao jogador")
	_check(not Weather.is_wet_tyre(pe.pit_compound), "o pit stop dele volta ao pneu de seco")
	var dried := await _wait_for(func() -> bool: return rm.wet <= 0.0 and rm.rain_level <= 0.0, 150.0)
	_check(dried and is_zero_approx(pe.car.track_wet) and is_zero_approx(Daylight.current_wet) and is_zero_approx(daylight.rain_amount),
		"a pista seca e o céu abre no cliente")
	await _finish()


func _finish() -> void:
	host.stop()
	await _wait_for(func() -> bool: return host.state == LocalHost.State.STOPPED, 15.0)
	_clean()
	print("\nonline_rain_test: %d falhas" % failures)
	quit(1 if failures > 0 else 0)
