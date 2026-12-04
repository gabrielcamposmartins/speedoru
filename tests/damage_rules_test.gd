extends SceneTree
## godot --headless --path . -s res://tests/damage_rules_test.gd -- --offline
## Regras de dano e do safety car:
##  * toques leves zeram a resistência de uma peça mas não a arrancam (nem chamam o safety car);
##  * uma batida muito forte arranca a peça e chama o safety car;
##  * quando o safety car sai, as peças caídas somem da pista;
##  * a bateria empurra com a força nova (4200 N + 75%).

var scene: Node3D
var manager: RaceManager
var fails := 0


func _initialize() -> void:
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = 5
	RaceSettings.opponents = 2
	RaceSettings.skip_menu = true
	# Tempo seco: sem isto a corrida tem 10% de chance de chuva e o teste muda de uma rodada para outra
	RaceSettings.force_rain = 0
	scene = (load("res://scenes/tracks/monza.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	manager = scene.get_node("RaceManager")
	_run.call_deferred()


func _check(ok: bool, text: String) -> void:
	print("  %s %s" % ["OK  " if ok else "FALHA", text])
	if not ok:
		fails += 1


func _debris() -> int:
	return scene.find_children("Debris_*", "RigidBody3D", true, false).size()


func _run() -> void:
	while manager.state != RaceManager.State.RACING:
		await process_frame
	var pe := manager.player_entry
	pe.car.player_controlled = false
	for k in 20:
		await physics_frame
	_check(is_equal_approx(pe.car.boost_force, 7350.0), "força da bateria: %.0f N (4200 + 75%%)" % pe.car.boost_force)
	var damage := pe.car.get_node("Damage") as CarDamage
	var control := manager.control
	# Toques leves no bico (severidade 0,3): a resistência zera, a peça fica
	var at := Vector3(0.0, 0.3, 2.5)
	for k in 12:
		damage._hit(at, Vector3(0, 0, -1), 0.3, pe.car.global_position, Vector3.BACK)
	_check(float(damage.health["nose"]) <= 0.0 and damage.detached.is_empty(),
		"toques leves: bico com resistência %.2f e nenhuma peça arrancada (%d)" % [float(damage.health["nose"]), damage.detached.size()])
	_check(not control.yellow, "toques leves não chamam o safety car")
	# Batida muito forte: arranca e chama o safety car
	damage._hit(at, Vector3(0, 0, -1), 1.4, pe.car.global_position, Vector3.BACK)
	for k in 5:
		await physics_frame
	_check(damage.detached.has("nose"), "batida muito forte arranca o bico (peças fora: %s)" % ", ".join(damage.detached.keys()))
	_check(control.yellow, "peça arrancada chama o safety car")
	_check(_debris() > 0, "há peças caídas na pista (%d)" % _debris())
	control._end_yellow()
	for k in 5:
		await physics_frame
	_check(_debris() == 0, "depois do safety car as peças caídas somem (%d)" % _debris())
	print("damage_rules_test: %d falhas" % fails)
	quit(1 if fails > 0 else 0)
