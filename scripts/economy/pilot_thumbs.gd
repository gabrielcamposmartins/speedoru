extends Node
## Miniaturas da aba Piloto: o próprio piloto em 3D (o modelo do pódio, DriverLook.figure), nas cores e
## no visual do jogador com a opção da linha trocada, desenhado numa SubViewport de fundo transparente:
## a cabeça de 3/4 para os formatos e os desenhos do capacete, o tronco para os desenhos do macacão e
## o busto para quem pilota. O enquadramento deixa o piloto no lado direito da imagem (o lado esquerdo
## some no degradê da linha). Fica em cache por combinação de visual; sem placa de vídeo (headless)
## devolve null e a linha usa o desenho antigo.
##
## Sem class_name (o editor fica aberto durante o trabalho): quem usa carrega com preload.

## Emitido quando uma leva fica pronta (as linhas se redesenham).
signal rendered

const DRIVER_LOOK := preload("res://scripts/car/driver_look.gd")
## Resolução (2x a prévia da linha).
const SIZE := Vector2i(236, 84)
## Enquadramento por lugar: [quanto abaixo da cabeça mirar (m), distância (m)].
const FRAMING := {
	"helmet_shape": [-0.09, 0.86],
	"helmet_skin": [0.0, 0.58],
	"suit_skin": [0.42, 1.15],
	"driver": [0.3, 1.5],
}
const FOV := 26.0
## De onde a câmera olha (frente do piloto = +Z do modelo), um pouco de lado e de cima.
const VIEW_DIR := Vector3(0.55, 0.18, 1.0)
const BATCH := 6

static var _instance: Node
static var _cache := {}
static var _pending := {}

var _busy := false


## Miniatura de `variant` no lugar `slot` com o resto do visual de `base` (null enquanto não fica pronta).
static func texture(slot: String, variant: String, base: CarConfig) -> Texture2D:
	if base == null or not FRAMING.has(slot) or DisplayServer.get_name() == "headless":
		return null
	var cfg := base.duplicate(true) as CarConfig
	cfg.set_part(slot, variant)
	var key := "%s/%s/%s/%s/%s/%s/%s/%s/%s/%s" % [slot, variant, cfg.get_part("driver"), cfg.get_part("helmet_shape"),
		cfg.get_part("helmet_skin"), cfg.get_part("suit_skin"), cfg.helmet_color.to_html(false), cfg.suit_color.to_html(false),
		cfg.secondary_color.to_html(false), cfg.accent_color.to_html(false)]
	if _cache.has(key):
		return _cache[key]
	if not _pending.has(key):
		if _cache.size() > 300:
			_cache.clear()
		_pending[key] = [slot, cfg]
		notifier()
	return null


## O nó que desenha e avisa (criado sob a raiz na primeira vez).
static func notifier() -> Node:
	if not is_instance_valid(_instance):
		var tree := Engine.get_main_loop() as SceneTree
		_instance = (load("res://scripts/economy/pilot_thumbs.gd") as Script).new()
		_instance.name = "PilotThumbs"
		tree.root.add_child.call_deferred(_instance)
	return _instance


func _process(_delta: float) -> void:
	if not _busy and not _pending.is_empty():
		_render_batch()


func _render_batch() -> void:
	_busy = true
	var jobs := []
	for key: String in _pending.keys().slice(0, BATCH):
		var job: Array = _pending[key]
		jobs.append([key, _make_viewport(job[0], job[1])])
	for k in 3:
		await RenderingServer.frame_post_draw
	for job: Array in jobs:
		var vp: SubViewport = job[1]
		var tex: Texture2D = null
		if vp:
			var img := vp.get_texture().get_image()
			if img and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
			vp.queue_free()
		_cache[job[0]] = tex
		_pending.erase(job[0])
	_busy = false
	rendered.emit()


func _make_viewport(slot: String, cfg: CarConfig) -> SubViewport:
	var pilot := DRIVER_LOOK.figure(cfg, "idle")
	if pilot == null:
		return null
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0, 0, 0, 0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.9)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.25
	key.rotation_degrees = Vector3(-35, 35, 0)
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_energy = 0.7
	rim.light_color = Color(0.7, 0.85, 1.0)
	rim.rotation_degrees = Vector3(-15, 200, 0)
	vp.add_child(rim)
	vp.add_child(pilot)
	var head := Vector3(0, 1.62, 0)
	var skels := pilot.find_children("*", "Skeleton3D", true, false)
	if not skels.is_empty():
		var skel := skels[0] as Skeleton3D
		var b := skel.find_bone("Head")
		if b >= 0:
			head = skel.global_transform * skel.get_bone_global_pose(b).origin
	var framing: Array = FRAMING[slot]
	var target := head - Vector3(0, float(framing[0]), 0)
	var dist := float(framing[1])
	var cam := Camera3D.new()
	cam.fov = FOV
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	vp.add_child(cam)
	cam.look_at_from_position(target + VIEW_DIR.normalized() * dist, target, Vector3.UP)
	# O piloto vai para a direita da imagem (a ponta esquerda some no degradê da linha)
	var half_w := dist * tan(deg_to_rad(FOV * 0.5)) * float(SIZE.x) / SIZE.y
	cam.h_offset = -half_w * 0.32
	return vp
