extends Control
## Corrida em tela dividida (dois jogadores neste computador; cena scenes/race/split_race.tscn,
## carregada pelo menu quando RaceSettings.local_players = 2).
##
## A tela vira duas metades, uma em cima da outra, cada uma um SubViewport do tamanho exato dos
## pixels dela. A cena da pista inteira (pista, carros, RaceManager, HUD do jogador 1) fica dentro
## da primeira; a segunda não tem mundo próprio (usa o mesmo World3D) e só leva a câmera e o HUD do
## jogador 2. Quando o RaceManager avisa que os jogadores locais estão prontos (local_ready):
##   * a RaceCamera da cena segue o jogador 1 e uma cópia dela, na segunda metade, segue o jogador 2;
##     as duas deixam de ler as ações globais (local_control): quem troca de câmera e olha para trás
##     é o LocalInput de cada jogador;
##   * o contorno anime é um quadrado na frente de cada câmera: cada um vai para uma camada própria
##     e cada câmera deixa de desenhar a do outro (senão o contorno sairia dobrado);
##   * o jogador 2 ganha o HUD do carro (hud.tscn) e um RaceModeHud "secundário" (classificação,
##     minimapa, voltas, bandeiras e avisos dele).
## O HUD de cada metade é desenhado em HUD_SCALE do tamanho normal (a metade tem meia altura).
## Com o jogo pausado e no fim da corrida a primeira metade ocupa a tela inteira (pausa, resultado
## e pódio são do HUD principal) e a segunda some.
## Limites: o que segue "a câmera" na cena (grama em volta, plateia, som dos rivais, fumaça dos
## pneus ao longe, água de Atlantis) segue a do jogador 1; o som é ouvido da câmera dele, e o motor
## do jogador 2 toca sem atenuação para os dois ouvirem.

const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
## Tamanho do HUD nas metades em relação ao normal.
const HUD_SCALE := 0.67
## Faixa preta entre as metades (pixels).
const GAP := 4.0
## Camadas (visuais) do contorno de cada câmera.
const OUTLINE_LAYERS := [1 << 18, 1 << 19]

var manager: RaceManager
var track_scene: Node
var boxes: Array[SubViewportContainer] = []
var views: Array[SubViewport] = []
var cameras: Array[RaceCamera] = []
var _full := false
var _finished := false


func _ready() -> void:
	add_to_group("split_screen")
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	for k in 2:
		var box := SubViewportContainer.new()
		box.name = "View%d" % (k + 1)
		box.stretch = false
		add_child(box)
		var vp := SubViewport.new()
		vp.name = "Viewport"
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		vp.size_2d_override_stretch = true
		# O som 3D é ouvido da câmera do jogador 1 (dois ouvintes não se somam)
		vp.audio_listener_enable_3d = k == 0
		box.add_child(vp)
		boxes.append(box)
		views.append(vp)
	_layout()
	get_tree().root.size_changed.connect(_layout)
	var settings := get_node_or_null("/root/Settings") as GameSettings
	if settings:
		settings.changed.connect(_on_settings_changed)
	track_scene = (load(RaceSettings.track_scene(RaceSettings.track)) as PackedScene).instantiate()
	views[0].add_child(track_scene)
	manager = track_scene.get_node("RaceManager") as RaceManager
	manager.local_ready.connect(_on_local_ready)
	manager.race_finished.connect(_on_finished)


## Opções de gráficos mudaram (Configurações): copia de novo para as duas metades.
func _on_settings_changed(_section: String, _key: String) -> void:
	_layout.call_deferred()


func _process(_delta: float) -> void:
	var full := _finished or get_tree().paused or cameras.is_empty()
	if full != _full:
		_full = full
		_layout()


## Tamanho e posição das metades em pixels de verdade (a escala da interface da janela fica de
## fora: o SubViewportContainer é desenhado com a escala inversa) e as opções de gráficos da janela
## copiadas para os dois SubViewports.
func _layout() -> void:
	var root := get_tree().root
	var px := Vector2(root.size)
	var f := maxf(root.content_scale_factor, 0.01)
	for k in views.size():
		var box := boxes[k]
		var vp := views[k]
		var shown := k == 0 or not _full
		box.visible = shown
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if shown else SubViewport.UPDATE_DISABLED
		if not shown:
			continue
		var h := px.y if _full else floorf((px.y - GAP) * 0.5)
		var size_px := Vector2i(maxi(int(px.x), 2), maxi(int(h), 2))
		vp.size = size_px
		box.scale = Vector2.ONE / f
		box.position = Vector2(0.0, 0.0 if k == 0 else (h + GAP) / f)
		box.size = Vector2(size_px)
		var ui := f if _full else f * HUD_SCALE
		vp.size_2d_override = Vector2i((Vector2(size_px) / ui).round())
		vp.scaling_3d_mode = root.scaling_3d_mode
		vp.scaling_3d_scale = root.scaling_3d_scale
		vp.fsr_sharpness = root.fsr_sharpness
		vp.msaa_3d = root.msaa_3d
		vp.screen_space_aa = root.screen_space_aa
		vp.use_taa = root.use_taa
		vp.use_debanding = root.use_debanding
		vp.mesh_lod_threshold = root.mesh_lod_threshold
		vp.positional_shadow_atlas_size = root.positional_shadow_atlas_size


func _on_local_ready() -> void:
	if manager.local_entries.size() < 2:
		return
	var cam_a := track_scene.get_node("RaceCamera") as RaceCamera
	var second := manager.local_entries[1]
	# Câmera do jogador 2: cópia da da cena (com o contorno), dentro da segunda metade
	var cam_b := cam_a.duplicate() as RaceCamera
	cam_b.name = "RaceCamera"
	cam_b.target_path = NodePath()
	# (o segundo jogador tem o seu modo de câmera salvo: a cópia já entra na árvore com o dele)
	cam_b.player_slot = 1
	views[1].add_child(cam_b)
	cam_b.follow(second.car)
	cam_b.make_current()
	cameras = [cam_a, cam_b]
	for k in 2:
		var cam := cameras[k]
		cam.local_control = true
		cam.base_cull_mask = 0xFFFFF & ~int(OUTLINE_LAYERS[1 - k])
		var outline := cam.get_node_or_null("Outline") as MeshInstance3D
		if outline:
			outline.layers = OUTLINE_LAYERS[k]
		cam.set_mode(cam.mode)
		var input := manager.local_entries[k].car.get_node_or_null("LocalInput")
		if input:
			input.set("camera", cam)
	# HUD do jogador 1 (o da cena): a entrada dele; HUD do jogador 2: o do carro e o da corrida
	var hud_a := track_scene.get_node_or_null("HUD") as RaceHud
	if hud_a:
		hud_a.manager = manager
		hud_a.entry = manager.local_entries[0]
	var hud_b := HUD_SCENE.instantiate() as RaceHud
	hud_b.name = "HUD"
	hud_b.car = second.car
	hud_b.camera = cam_b
	hud_b.manager = manager
	hud_b.entry = second
	views[1].add_child(hud_b)
	var race_b := RaceModeHud.new()
	race_b.name = "RaceHud"
	race_b.manager = manager
	race_b.local_entry = second
	race_b.secondary = true
	views[1].add_child(race_b)
	_full = false
	_layout()


## Fim da corrida: a primeira metade ocupa a tela (resultado e pódio) e a câmera 2 sai de cena
## (o contorno dela não entra na câmera do pódio).
func _on_finished() -> void:
	_finished = true
	if cameras.size() > 1 and is_instance_valid(cameras[1]):
		var outline := cameras[1].get_node_or_null("Outline") as MeshInstance3D
		if outline:
			outline.visible = false
	if not cameras.is_empty() and is_instance_valid(cameras[0]):
		var outline_a := cameras[0].get_node_or_null("Outline") as MeshInstance3D
		if outline_a:
			outline_a.layers = 1
		cameras[0].base_cull_mask = 0xFFFFF
