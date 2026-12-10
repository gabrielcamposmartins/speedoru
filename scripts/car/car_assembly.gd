@tool
class_name CarAssembly
extends Node3D
## Monta o visual do carro a partir de um CarConfig.
##
## Cada peça (.glb) vira um filho deste nó com o nome do slot. Pneus e rodas são instanciados
## dentro de cada VehicleWheel3D para girar/esterçar junto com a física. Ao sincronizar, só as
## peças cuja variante mudou são recriadas; cores são atualizadas direto nos materiais.

signal parts_rebuilt

## Camada de render da cabeça do piloto: a câmera de 1ª pessoa a remove do cull_mask. O vidro do
## cockpit fechado (malhas "CockpitGlass*" dos halos Canopy e Aeroscreen: vidro transparente,
## material "Glass" do CarLivery, mais as molduras finas que cruzariam a vista) vai nela também:
## aparece em todas as câmeras menos na do piloto e na do capô, que ficam dentro dele.
const HEAD_LAYER := 1 << 9
## Camada extra das malhas do carro (a luz de contorno do Daylight só ilumina esta camada).
const CAR_LAYER := 1 << 10
## Camada do volante (com o painel) e do corpo do piloto (braços e mãos): aparece em todas as
## câmeras, para o volante virando e as mãos nele serem vistos também do capô e da T-Cam.
const INTERIOR_LAYER := 1 << 11
## Camada do halo: a câmera do capô a remove do cull_mask (ela fica logo atrás do pilar do halo,
## que taparia o bico e a pista).
const HALO_LAYER := 1 << 12
## Camadas que só o próprio carro usa (decals e luzes de efeito não devem pegar nelas).
const OWN_LAYERS := CAR_LAYER | HEAD_LAYER | INTERIOR_LAYER | HALO_LAYER
## Peças miúdas sem sombra (menos o capacete): a sombra delas cai dentro da do resto do carro, e
## cada uma custava uma chamada de desenho por cascata da sombra do sol (com 10 carros, a maior
## parte da sombra).
const NO_SHADOW_SLOTS := ["cockpit", "driver", "mirrors", "suspension_front", "suspension_rear", "rim"]

var livery := CarLivery.new()

var _built := {}        # slot -> variante instanciada
var _decals_key := ""   # decalques montados (texto do dicionário)
var _decals_root: Node3D
var _nodes := {}        # slot -> Node3D (peças da carroceria)
var _wheel_nodes := {}  # "slot:NomeDaRoda" -> Node3D


## O piloto que recebeu o enfeite do capacete (sem tipo: pode já ter sido liberado).
var _look_driver: Variant = null
## Quanto o piloto, o cockpit e os retrovisores estão avançados (m; `CarPartCatalog.cockpit_shift`
## do canopy montado). As câmeras de bordo (piloto, capô e T-Cam) somam o mesmo valor.
var cockpit_shift := 0.0


func sync(config: CarConfig, wheels: Array) -> void:
	if config == null:
		return
	livery.update_from_config(config)
	var changed := false
	var shift := CarPartCatalog.cockpit_shift(config.get_part("halo"))
	for slot in CarPartCatalog.SLOTS:
		var variant := config.get_part(slot)
		# (cabine avançada: o monocoque é o de abertura avançada, que não é peça de escolher)
		if slot == "chassis" and shift > 0.0:
			variant = "forward"
		if _built.get(slot, "") == variant and is_instance_valid(_nodes.get(slot)):
			continue
		_replace_part(slot, variant)
		changed = true
	if changed or not is_equal_approx(shift, cockpit_shift):
		cockpit_shift = shift
		for slot: String in CarPartCatalog.COCKPIT_SHIFT_SLOTS:
			var node := _nodes.get(slot) as Node3D
			if is_instance_valid(node):
				node.position = Vector3(0.0, 0.0, shift)
		changed = true
	for slot in CarPartCatalog.WHEEL_SLOTS:
		var variant := config.get_part(slot)
		if _built.get(slot, "") == variant and _wheels_built(slot, wheels):
			continue
		for wheel in wheels:
			_replace_wheel_part(slot, variant, wheel)
		_built[slot] = variant
		changed = true
	# Formato do capacete: o enfeite vai no piloto (refeito quando o piloto ou o formato mudam)
	var look := "%s/%s" % [config.get_part("driver"), config.get_part("helmet_shape")]
	if _built.get("helmet_shape", "") != look or (changed and not is_instance_valid(_look_driver)):
		_look_driver = _nodes.get("driver")
		CarLivery.DRIVER_LOOK.apply(_look_driver, config, livery.materials, HEAD_LAYER)
		_built["helmet_shape"] = look
	_sync_decals(config)
	if changed:
		parts_rebuilt.emit()


## Remonta os decalques mesmo sem mudança (arquivos da pasta do jogador trocados).
func refresh_decals() -> void:
	_decals_key = ""
	var f1 := get_parent() as F1Car
	if f1 and f1.config:
		_sync_decals(f1.config)


## Decalques SVG projetados na carroceria (só remonta quando o dicionário muda).
func _sync_decals(config: CarConfig) -> void:
	var key := var_to_str(config.decals)
	if key == _decals_key and is_instance_valid(_decals_root):
		return
	_decals_key = key
	if not is_instance_valid(_decals_root):
		_decals_root = Node3D.new()
		_decals_root.name = "Decals"
		add_child(_decals_root)
	CarDecals.build(_decals_root, config.decals)


func get_part_node(slot: String) -> Node3D:
	var node: Node3D = _nodes.get(slot)
	return node if is_instance_valid(node) else null


## Procura um nó dentro de uma peça pelo prefixo do nome (ex.: "DRSFlap*").
func find_in_part(slot: String, pattern: String) -> Node3D:
	var part := get_part_node(slot)
	if part == null:
		return null
	return part.find_child(pattern, true, false) as Node3D


func clear() -> void:
	for node in _nodes.values() + _wheel_nodes.values():
		_discard(node)
	_nodes.clear()
	_wheel_nodes.clear()
	_built.clear()


static func _tag_car_layer(node: Node) -> void:
	for vi in node.find_children("*", "VisualInstance3D", true, false):
		(vi as VisualInstance3D).layers |= CAR_LAYER
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers |= CAR_LAYER


func _replace_part(slot: String, variant: String) -> void:
	_discard(_nodes.get(slot))
	_nodes.erase(slot)
	# (variante sem modelo — "sem cobertura" nas rodas — não monta nada)
	var node := _instantiate(CarPartCatalog.part_path(slot, variant)) if CarPartCatalog.has_model(slot, variant) else null
	if node:
		node.name = slot
		add_child(node)
		_tag_car_layer(node)
		for pattern in ["DriverHelmet*", "DriverHead*", "CockpitGlass*"]:
			for head in node.find_children(pattern, "VisualInstance3D", true, false):
				(head as VisualInstance3D).layers = HEAD_LAYER
				# O vidro não faz sombra (o cockpit não escurece quando ele some na câmera do piloto)
				if pattern == "CockpitGlass*" and head is GeometryInstance3D:
					(head as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tag_interior(slot, node)
		_tune_render(slot, node)
		_nodes[slot] = node
	_built[slot] = variant


## Peças miúdas sem sombra (NO_SHADOW_SLOTS).
static func _tune_render(slot: String, node: Node) -> void:
	if not slot in NO_SHADOW_SLOTS:
		return
	var list: Array[Node] = node.find_children("*", "GeometryInstance3D", true, false)
	if node is GeometryInstance3D:
		list.append(node)
	for n in list:
		if n.name.begins_with("DriverHelmet"):
			continue
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Volante e painel do cockpit e corpo do piloto na INTERIOR_LAYER; o halo inteiro na HALO_LAYER
## (o capacete fica na HEAD_LAYER).
static func _tag_interior(slot: String, node: Node) -> void:
	var targets: Array[Node] = []
	var layer := HALO_LAYER if slot == "halo" else INTERIOR_LAYER
	match slot:
		"halo", "driver":
			targets.append(node)
		"cockpit":
			# (o painel "DisplayImage" é criado depois pelo CarOnboard e copia a camada do volante)
			targets.append_array(node.find_children("SteeringWheel*", "Node3D", true, false))
	for t in targets:
		var list: Array[Node] = t.find_children("*", "VisualInstance3D", true, false)
		if t is VisualInstance3D:
			list.append(t)
		for vi in list:
			if not (vi as VisualInstance3D).layers & HEAD_LAYER:
				(vi as VisualInstance3D).layers = layer


func _replace_wheel_part(slot: String, variant: String, wheel: Node3D) -> void:
	var key := slot + ":" + wheel.name
	_discard(_wheel_nodes.get(key))
	_wheel_nodes.erase(key)
	var axle := "front" if wheel.position.z > 0.0 else "rear"
	var node := _instantiate(CarPartCatalog.wheel_part_path(slot, variant, axle))
	if node == null:
		return
	node.name = "Visual_" + slot
	_tag_car_layer(node)
	_tune_render(slot, node)
	# Os modelos têm a face externa em +X (lado esquerdo); do lado direito giramos 180°.
	if wheel.position.x < 0.0:
		node.rotation.y = PI
	wheel.add_child(node)
	_wheel_nodes[key] = node


func _wheels_built(slot: String, wheels: Array) -> bool:
	for wheel in wheels:
		if not is_instance_valid(_wheel_nodes.get(slot + ":" + wheel.name)):
			return false
	return true


func _instantiate(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		push_warning("Peça não encontrada: " + path)
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var node := scene.instantiate() as Node3D
	livery.apply_to(node)
	return node


func _discard(node: Variant) -> void:
	if node is Node and is_instance_valid(node):
		var n := node as Node
		if n.get_parent():
			n.get_parent().remove_child(n)
		n.queue_free()
