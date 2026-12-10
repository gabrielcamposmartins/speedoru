extends SceneTree
## Peças do carro (sem janela):  godot --headless --path . -s res://tests/parts_test.gd
## Monta cada variante de cada peça num carro e confere: o modelo aparece, o dano encontra as malhas
## (peças que se soltam), a asa traseira tem o flap do DRS e os retrovisores têm os dois vidros. Toda
## variante que não é a padrão cai em alguma roleta. As coberturas das rodas: o padrão não monta nada, as
## outras ficam fora do caminho da roda (dianteira esterçada inclusive) e os cockpits fechados têm o vidro
## num objeto à parte, na camada que a câmera do piloto esconde.

var failures := 0


func _check(ok: bool, msg: String) -> void:
	print(("  OK   " if ok else "  FALHA ") + msg)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var car := (load("res://scenes/car/f1_car.tscn") as PackedScene).instantiate() as F1Car
	car.player_controlled = false
	root.add_child(car)
	for k in 5:
		await physics_frame
	var damage := car.get_node("Damage") as CarDamage
	for slot in CarPartCatalog.all_slots():
		var variants := CarPartCatalog.variants(slot)
		if variants.size() < 2:
			continue
		for v in variants:
			var cfg: CarConfig = car.config.duplicate(true)
			cfg.set_part(slot, v)
			car.config = cfg
			for k in 3:
				await physics_frame
			var label := "%s/%s" % [slot, v]
			if CarPartCatalog.is_wheel_slot(slot):
				var meshes := 0
				for w in car.get_wheels():
					meshes += w.find_children("*", "MeshInstance3D", true, false).size()
				_check(meshes > 0, label + ": rodas montadas")
				continue
			var node := car.assembly.get_part_node(slot)
			var meshes := node.find_children("*", "MeshInstance3D", true, false).size() if node else 0
			if not CarPartCatalog.has_model(slot, v):
				_check(node == null, label + ": variante sem modelo não monta nada")
				continue
			_check(meshes > 0, label + ": modelo montado (%d malhas)" % meshes)
			match slot:
				"rear_wing":
					_check(car.assembly.find_in_part("rear_wing", "DRSFlap*") != null, label + ": flap do DRS")
					_check(damage.health.has("rear_wing"), label + ": dano encontra a asa")
				"mirrors":
					for suffix in ["L", "R"]:
						_check(node.find_child("MirrorGlass" + suffix + "*", true, false) != null, label + ": vidro " + suffix)
				"front_wing":
					_check(damage.health.has("front_wing_L") and damage.health.has("front_wing_R"), label + ": dano nos dois lados")
					# (a asa padrão é do carro base: a placa lateral dela já encosta no pneu com o esterço todo)
					if v != "standard":
						_check(_outside_wheel(car, node, true), label + ": fora do volume da roda (com esterço e suspensão)")
				"nose", "engine_cover":
					var front: bool = slot == "nose"
					_check(_outside_wheel(car, node, front), label + ": fora do volume da roda (com esterço e suspensão)")
					if v != "standard":
						_check(_reaches_wheel(car, node, front), label + ": braços carenados até a roda")
				"fender_front", "fender_rear":
					_check(_clear_of_wheel(car, node, slot == "fender_front"), label + ": fora do caminho da roda")
				"halo":
					# Cabine avançada: o piloto, o cockpit e os retrovisores acompanham o canopy, e o monocoque troca
					var shift := CarPartCatalog.cockpit_shift(v)
					var moved := is_equal_approx(car.assembly.cockpit_shift, shift)
					for shifted: String in CarPartCatalog.COCKPIT_SHIFT_SLOTS:
						var part := car.assembly.get_part_node(shifted)
						moved = moved and part != null and is_equal_approx(part.position.z, shift)
					_check(moved, label + ": piloto, cockpit e retrovisores %s" % ("avançados %.2f m" % shift if shift > 0.0 else "no lugar"))
					var tub := car.assembly.get_part_node("chassis")
					_check(tub != null and tub.find_children("*", "MeshInstance3D", true, false).size() > 0, label + ": monocoque montado")
					var glass := node.find_child("CockpitGlass*", true, false) as MeshInstance3D
					if glass:
						_check(glass.layers == CarAssembly.HEAD_LAYER and glass.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
							label + ": vidro na camada da cabeça, sem sombra")
						var mat := glass.get_surface_override_material(0) as BaseMaterial3D
						_check(mat != null and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED, label + ": vidro transparente")
				"nose", "sidepods", "engine_cover":
					var piece: String = {"nose": "nose", "sidepods": "sidepod_L", "engine_cover": "engine_cover"}[slot]
					_check(damage.health.has(piece), label + ": dano encontra a peça")
			# (os slots gratuitos, como o piloto, não passam pela loja)
			if v != CarPartCatalog.default_variant(slot) and not slot in CarPartCatalog.FREE_SLOTS:
				_check(ShopCatalog.ITEMS.has("part_%s_%s" % [slot, v]), label + ": está numa roleta")
	print("Falhas: %d" % failures)
	quit(1 if failures > 0 else 0)


## Esterço máximo padrão do carro (rad): é com ele que os braços foram medidos (blender/build_f1_car.py).
const STEER_MAX := 0.36


## O ponto (no espaço do carro) está no volume que a roda ocupa? Conta o esterço (só na dianteira) e a
## subida da suspensão; o miolo da roda, do lado de dentro, é oco. A mesma conta de `in_wheel` do script.
func _in_wheel(p: Vector3, front: bool) -> bool:
	var half := (0.305 if front else 0.405) * 0.5
	var ax := absf(p.x) - (0.83 if front else 0.79)
	var d := p.z - (1.8 if front else -1.8)
	if ax < -half - 0.42 or absf(d) > 0.46:
		return false
	for k in (range(-6, 7) if front else [0]):
		var th: float = STEER_MAX * k / 6.0
		var lat := ax * cos(th) + d * sin(th)
		if absf(lat) > half:
			continue
		var lon := d * cos(th) - ax * sin(th)
		for lift: float in [0.0, 0.035]:
			var r := Vector2(lon, p.y - 0.36 - lift).length()
			if r <= 0.365 and (r >= 0.205 or lat > -0.06):
				return true
	return false


func _part_points(car: F1Car, part: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var inv := car.global_transform.affine_inverse()
	for node in part.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var xf := inv * mi.global_transform
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				out.append(xf * v)
	return out


func _outside_wheel(car: F1Car, part: Node3D, front: bool) -> bool:
	for p in _part_points(car, part):
		if _in_wheel(p, front):
			return false
	return true


## A peça chega perto da roda, na altura dos braços da suspensão (os bicos e as coberturas do motor de
## kit trazem os braços carenados; a peça padrão acaba no chassi).
func _reaches_wheel(car: F1Car, part: Node3D, front: bool) -> bool:
	var axle := 1.8 if front else -1.8
	for p in _part_points(car, part):
		if absf(p.x) > 0.55 and absf(p.z - axle) < 0.25 and p.y > 0.1 and p.y < 0.62:
			return true
	return false


## Nenhum vértice da cobertura dentro do cilindro que a roda ocupa (raio do pneu + folga da suspensão,
## na faixa de largura da roda — mais larga na dianteira, que esterça).
func _clear_of_wheel(car: F1Car, part: Node3D, front: bool) -> bool:
	var inv := car.global_transform.affine_inverse()
	var axle := 1.8 if front else -1.8
	var x_in := 0.56 if front else 0.575
	var x_out := 1.10 if front else 1.0
	for node in part.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var xf := inv * mi.global_transform
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var p := xf * v
				if absf(p.x) >= x_in and absf(p.x) <= x_out and Vector2(p.z - axle, p.y - 0.36).length() < 0.405:
					return false
	return true
