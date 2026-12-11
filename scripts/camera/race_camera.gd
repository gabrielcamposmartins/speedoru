class_name RaceCamera
extends Camera3D
## Câmera de corrida.
##  * C alterna: Perseguição, Perseguição (longe), T-Cam, Piloto (1ª pessoa) e Capô.
##  * As mãos do piloto e o volante virando aparecem em todas as câmeras de bordo: a T-Cam olha
##    por cima do capacete para o volante, e a do capô, mais atrás e inclinada, mostra o volante e
##    as mãos embaixo do quadro (sem a cabeça e sem o halo, que tapariam a vista).
##  * Capô: lente no centro, acima do cockpit, mostrando só as rodas da frente, o bico e os
##    retrovisores (cabeça e corpo do piloto, volante e halo não são desenhados nela).
##  * V (segurar) olha para trás: nas câmeras externas a câmera gira até a frente do carro; na
##    1ª pessoa o piloto vira a cabeça e foca o retrovisor (esquerdo, ou direito se esterçando
##    para a direita); nas câmeras de bordo usa a lente traseira.
##  * O liga/desliga a órbita: arrastar com o mouse (ou analógico direito) gira, a roda do mouse
##    aproxima/afasta e, parada, ela gira sozinha. A órbita nunca entra no chão nem atravessa objetos.
##  * Perseguição com vida: afasta ao acelerar/no boost e aproxima na frenagem, desliza para fora e
##    inclina um pouco nas curvas olhando para dentro delas, acompanha a derrapagem, treme de leve
##    em alta velocidade, nas zebras/brita e forte nas batidas; FOV abre no boost.
##    Esses movimentos são molas com um pouco de sobra (a câmera passa do ponto e assenta, em vez
##    de só encostar): o tranco da largada, do boost e das trocas de marcha, o mergulho da
##    frenagem (a câmera sobe um pouco e olha para baixo) e a saída de curva. Com a velocidade a
##    câmera baixa, recua e olha mais longe; em lombadas e zebras ela segue a altura do carro com
##    um pequeno atraso (dá para ver o carro trabalhando); e a batida dá um soco no FOV.
## Segue a transformação interpolada do carro (physics interpolation ligada no projeto).

signal mode_changed(mode_name: String)

enum Mode { CHASE, CHASE_FAR, T_CAM, DRIVER, HOOD, ORBIT }

const MODE_NAMES := ["Perseguição", "Perseguição (longe)", "T-Cam", "Piloto (1ª pessoa)", "Capô", "Órbita"]
## Ordem do botão C (a órbita tem botão próprio).
const CYCLE := [Mode.CHASE, Mode.CHASE_FAR, Mode.T_CAM, Mode.DRIVER, Mode.HOOD]

## Câmeras de bordo fixas, no espaço do carro (frente = +Z). A câmera olha para -Z, por isso
## as voltadas para a frente giram 180°; as traseiras usam a base sem giro.
var onboard := {
	# T-Cam: alta o bastante para ver o volante e as mãos por cima do capacete
	Mode.T_CAM: Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.2), Vector3(0, 1.24, -0.52)),
	# Capô: acima do capacete (que não é desenhado nela) e inclinada para baixo, para o volante e
	# as mãos ficarem embaixo do quadro
	Mode.HOOD: Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.27), Vector3(0, 1.03, -0.18)),
}
var onboard_rear := {
	Mode.T_CAM: Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, 1.13, -0.70)),
	# Olhar para trás do capô: usa a lente traseira da T-Cam (do capô só se veria o cockpit)
	Mode.HOOD: Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, 1.13, -0.70)),
}

@export var target_path: NodePath
@export var mode: Mode = Mode.CHASE

@export_group("Perseguição")
@export var chase_distance := 6.2
@export var chase_height := 1.9
@export var far_distance := 10.5
@export var far_height := 3.2
## Quão rápido a câmera alinha com a direção do carro (maior = mais rígida).
@export var direction_smoothing := 5.0
@export var base_fov := 68.0
## Aumento de FOV na velocidade máxima (sensação de velocidade).
@export var speed_fov_boost := 16.0
## Distância a mais por G longitudinal (acelerando afasta, freando aproxima), em m/G.
@export var chase_accel_pull := 0.38
## Deslize lateral para fora da curva (m/G) e inclinação (rad/G).
@export var chase_lateral_swing := 0.55
@export var chase_roll_per_g := 0.03
## Quanto o olhar entra na curva pela velocidade de giro do carro.
@export var chase_look_into_turn := 1.4
## Quanto a câmera acompanha a direção do movimento numa derrapagem (0..1).
@export var chase_slide_follow := 0.45
## Tremida: na velocidade máxima, em zebras/brita e em batidas (m).
@export var shake_speed := 0.018
@export var shake_surface := 0.045
## Tremor extra fora da pista (brita sacode mais que a grama).
@export var shake_offtrack := 0.14
@export var shake_impact := 0.22
## FOV a mais com o boost ligado.
@export var boost_fov := 6.0
## Toques pequenos no volante quase não mexem a câmera: desvios de direção menores que
## small_turn_deg são seguidos devagar (small_turn_smoothing); curvas de verdade, na velocidade
## normal. O olhar para dentro da curva e o deslize lateral só começam acima de uma zona morta.
@export var small_turn_deg := 8.0
@export var small_turn_smoothing := 0.6
@export var look_deadzone := 0.18
@export var swing_deadzone_g := 0.6
## Molas da perseguição [frequência (rad/s), amortecimento (1 = sem sobra)]: recuo/avanço,
## deslize lateral, olhar para dentro da curva e mergulho.
@export var chase_pull_spring := Vector2(4.6, 0.55)
@export var chase_swing_spring := Vector2(3.6, 0.6)
@export var chase_look_spring := Vector2(3.8, 0.7)
@export var chase_pitch_spring := Vector2(5.0, 0.6)
## Na velocidade máxima: a câmera recua (m), baixa (m) e olha mais longe à frente do carro (m).
@export var chase_speed_distance := 0.7
@export var chase_speed_drop := 0.22
@export var chase_look_ahead := 3.0
## Mergulho/empinada: por G longitudinal, quanto a câmera sobe na frenagem (m/G) e quanto o
## olhar desce (m/G, a ~4 m do carro). Acelerando é o contrário.
@export var chase_pitch_lift := 0.03
@export var chase_pitch_look := 0.05
## Trancos (m/s na mola do recuo): ao ligar o boost a câmera fica para trás; a cada troca de
## marcha para cima, acelerando, ela dá um soluço para a frente.
@export var chase_boost_kick := 1.6
@export var chase_shift_kick := 0.3
## Quão rápido a câmera acompanha a altura do carro (1/s) e o atraso máximo (m): em lombadas,
## zebras e saltos o carro se mexe no quadro em vez de a câmera pular junto.
@export var chase_height_follow := 12.0
@export var chase_height_lag := 0.6
## Giro da tremida (rad): em alta velocidade e nas batidas a câmera também balança de lado.
@export var shake_roll_speed := 0.0025
@export var shake_roll_impact := 0.03
## FOV a mais numa batida (some com o tremor).
@export var impact_fov := 5.0

@export_group("Piloto (1ª pessoa)")
## Posição dos olhos no espaço do carro.
@export var driver_eye := Vector3(0, 0.735, -0.04)
@export var driver_fov := 78.0
@export var driver_pitch_deg := -7.0
## Deslocamento da cabeça por G (m) e inclinação por G lateral (rad).
@export var head_shift_per_g := 0.012
@export var head_roll_per_g := 0.03
## Quanto a cabeça acompanha o esterço (olhar para dentro da curva).
@export var head_look_into_turn := 0.45
## FOV ao focar o retrovisor (zoom).
@export var mirror_zoom_fov := 24.0

@export_group("Olhar para trás")
@export var look_back_speed := 6.0

@export_group("Órbita")
@export var orbit_min_distance := 2.5
@export var orbit_max_distance := 20.0
@export var orbit_mouse_sensitivity := 0.006
@export var orbit_stick_speed := 2.2
## Velocidade do giro automático quando ninguém mexe (rad/s).
@export var orbit_auto_speed := 0.25
@export var orbit_auto_delay := 3.0
## Altura mínima acima do chão (m).
@export var orbit_ground_clearance := 0.3
## Semi-eixos (lateral, vertical, longitudinal) do envelope em volta do carro que a órbita não invade.
@export var orbit_car_envelope := Vector3(1.9, 1.5, 3.7)

## O modo de câmera do jogador fica salvo neste computador (Configurações, seção "race") e toda
## corrida começa nele: quem deixou em 1ª pessoa na última corrida larga em 1ª pessoa na próxima.
## Quem grava é o botão da câmera (cycle_mode); a órbita, que tem botão próprio, não conta.
## Junto fica o câmbio (manual ou automático) do mesmo jogador: o carro que a câmera segue larga no
## câmbio salvo, e trocar o câmbio grava o novo (ver _update_gearbox_memory).
## Sem janela (testes, servidor) nada é lido nem gravado, a não ser que um teste ligue isto.
static var persist := DisplayServer.get_name() != "headless"

var target: F1Car
## Jogador desta câmera (0; o segundo da tela dividida é 1): cada um tem o seu modo salvo.
var player_slot := 0
## Falso enquanto a câmera não é do jogador (modo espectador): trocar o modo não grava nada.
var remember_mode := true
var looking_back := false
## Câmbio salvo: o carro em que ele foi conferido, o último estado visto (0 manual, 1 automático), o
## que ainda falta aplicar (-1 = nada) e, online, até quando esperar o servidor confirmar o último
## pedido de troca e quantos já foram (a previsão troca na hora, mas volta se o servidor não trocou).
var _gear_car: F1Car
var _gear_seen := -1
var _gear_wanted := -1
var _gear_settle_until := 0.0
var _gear_asks := 0
## Online: quanto esperar (s) depois de pedir a troca antes de conferir o câmbio que o servidor manda.
const GEAR_SETTLE := 2.5
## Tela dividida: a câmera não lê as ações globais (trocar de câmera, olhar para trás, órbita); quem
## manda é o LocalInput do jogador (cycle_mode e look_back_held).
var local_control := false
var look_back_held := false
## Camadas que esta câmera desenha antes dos ajustes de cada modo (a tela dividida tira a camada do
## contorno da outra câmera).
var base_cull_mask := 0xFFFFF
## Câmera controlada por fora (apresentação antes da largada, IntroDirector).
var cinematic := false
var _onboard_gear: CarOnboard
var _direction := Vector3.BACK
var _height := 1.9
var _back_t := 0.0
var _head_g := Vector3.ZERO
## G local sem suavizar (para detectar batidas) e o "trauma" da tremida (0..1, decai).
var _raw_g := Vector3.ZERO
var _trauma := 0.0
var _shake_t := 0.0
var _chase_pull := 0.0
var _look_yaw := 0.0
var _cam_lat_g := 0.0
## Velocidades das molas da perseguição, o mergulho (em G), a velocidade suavizada (0..1, ao
## quadrado), a altura seguida e o estado anterior do boost e da marcha (para os trancos).
var _pull_v := 0.0
var _look_v := 0.0
var _lat_v := 0.0
var _pitch := 0.0
var _pitch_v := 0.0
var _speed_frame := 0.0
var _follow_y := NAN
var _was_boost := false
var _last_gear := 0
var _shake_roll := 0.0
var _noise := FastNoiseLite.new()
var _prev_velocity := Vector3.ZERO
var _prev_pos := Vector3.ZERO
var _mirror_index := 0
## Para qual retrovisor a câmera do piloto olha: 0 = esquerdo, 1 = direito, com passagem suave.
var _mirror_side := 0.0
var _mode_before_orbit: Mode = Mode.CHASE
var _orbit_yaw := 0.0
var _orbit_pitch := 0.3
var _orbit_distance := 7.0
var _orbit_idle := 0.0
## Pista no céu: a pista (achada uma vez) e as bordas da plataforma; durante a queda a câmera para
## onde estava e acompanha o carro caindo (_fall_eye), até ele voltar pelos boxes.
var _sky_track: RaceTrack
var _sky_edges: Array = []
var _sky_checked := false
var _fall_eye := Vector3.INF


func _ready() -> void:
	# Efeito Doppler nos sons 3D (carros passando pela câmera de órbita, etc.)
	doppler_tracking = Camera3D.DOPPLER_TRACKING_PHYSICS_STEP
	target = get_node_or_null(target_path) as F1Car
	if target:
		_direction = target.global_basis.z
		_onboard_gear = target.get_node_or_null("Onboard") as CarOnboard
	# O modo que este jogador deixou na última corrida
	var settings := get_node_or_null("/root/Settings") as GameSettings
	var saved := saved_mode(settings, player_slot)
	if saved >= 0:
		mode = saved as Mode
	_apply_mode_settings()
	# Campo de visão das Configurações → Tela (o do piloto acompanha, 10° a mais)
	if settings:
		_apply_fov_setting(settings)
		settings.changed.connect(_on_settings_changed)


func _on_settings_changed(section: String, key: String) -> void:
	if section == "display" and (key == "fov" or key == ""):
		_apply_fov_setting(get_node("/root/Settings") as GameSettings)


func _apply_fov_setting(settings: GameSettings) -> void:
	base_fov = float(settings.get_value("display", "fov"))
	driver_fov = base_fov + 10.0


## Depois de uma cena controlada por fora: a perseguição recomeça atrás do carro, sem salto.
func reset_after_cinematic() -> void:
	if target:
		var fwd := target.global_basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.001:
			_direction = fwd.normalized()
		_height = far_height if mode == Mode.CHASE_FAR else chase_height
	_chase_pull = 0.0
	_look_yaw = 0.0
	_cam_lat_g = 0.0
	_pull_v = 0.0
	_look_v = 0.0
	_lat_v = 0.0
	_pitch = 0.0
	_pitch_v = 0.0
	_follow_y = NAN
	reset_physics_interpolation()


func get_mode_name() -> String:
	return MODE_NAMES[mode]


func set_mode(new_mode: Mode) -> void:
	if new_mode == Mode.ORBIT and mode != Mode.ORBIT:
		_mode_before_orbit = mode
		_enter_orbit()
	mode = new_mode
	_apply_mode_settings()
	mode_changed.emit(MODE_NAMES[mode])


## Passa a seguir outro carro (tela dividida: a cópia da câmera que segue o segundo jogador).
func follow(car: F1Car) -> void:
	target = car
	_onboard_gear = (car.get_node_or_null("Onboard") as CarOnboard) if car else null
	reset_after_cinematic()


## Próximo modo da lista (C / Y; na tela dividida, o LocalInput do jogador chama). O modo
## escolhido fica salvo para as próximas corridas deste jogador.
func cycle_mode() -> void:
	var current: Mode = _mode_before_orbit if mode == Mode.ORBIT else mode
	set_mode(CYCLE[(CYCLE.find(current) + 1) % CYCLE.size()])
	if remember_mode and persist:
		var settings := get_node_or_null("/root/Settings") as GameSettings
		if settings and saved_mode(settings, player_slot) != int(mode):
			settings.set_value("race", mode_key(player_slot), int(mode))


## Chave do câmbio salvo de cada jogador na seção "race" das Configurações.
static func gearbox_key(slot: int) -> String:
	return "gearbox" if slot <= 0 else "gearbox_2"


## Câmbio salvo do jogador `slot`: 0 manual, 1 automático, -1 nenhum (vale o do carro).
static func saved_gearbox(settings: GameSettings, slot: int) -> int:
	if settings == null or not persist:
		return -1
	var saved := int(settings.get_value("race", gearbox_key(slot)))
	return saved if saved in [0, 1] else -1


## O câmbio do jogador desta câmera, salvo como o modo da câmera: quando a câmera passa a seguir o
## carro dele, aplica o câmbio salvo; depois, toda troca de câmbio (o botão, no carro dele) grava o
## novo. Só para o carro do próprio jogador (nada como espectador, nos carros dos outros nem no
## tutorial, que ensina a trocar). Online quem troca é o servidor: a câmera aperta o botão de trocar o
## câmbio (como o jogador faria), espera um pouco e confere o que o servidor manda, até três vezes;
## nessa espera nenhuma troca é gravada (a previsão mostra a troca na hora e o servidor pode desfazer).
func _update_gearbox_memory() -> void:
	if not remember_mode or not persist or RaceSettings.tutorial or target.puppet:
		_gear_car = null
		return
	var settings := get_node_or_null("/root/Settings") as GameSettings
	if settings == null:
		return
	var now := int(target.automatic)
	if target != _gear_car:
		_gear_car = target
		_gear_seen = now
		_gear_wanted = saved_gearbox(settings, player_slot)
		_gear_asks = 0
	if _gear_wanted >= 0:
		var net := get_node_or_null("/root/Net")
		if net == null or not bool(net.get("online")):
			target.automatic = _gear_wanted == 1
			_gear_seen = _gear_wanted
			_gear_wanted = -1
			return
		var clock := Time.get_ticks_msec() / 1000.0
		if clock < _gear_settle_until:
			return
		if now == _gear_wanted or _gear_asks >= 3:
			_gear_wanted = -1
			_gear_seen = now
			return
		_gear_asks += 1
		_gear_settle_until = clock + GEAR_SETTLE
		for pressed: bool in [true, false]:
			var ev := InputEventAction.new()
			ev.action = &"toggle_gearbox"
			ev.pressed = pressed
			Input.parse_input_event(ev)
		return
	if now != _gear_seen:
		_gear_seen = now
		if saved_gearbox(settings, player_slot) != now:
			settings.set_value("race", gearbox_key(player_slot), now)


## Chave do modo salvo de cada jogador na seção "race" das Configurações.
static func mode_key(slot: int) -> String:
	return "camera" if slot <= 0 else "camera_2"


## Modo de câmera salvo do jogador `slot` (-1 = nenhum: vale o da cena).
static func saved_mode(settings: GameSettings, slot: int) -> int:
	if settings == null or not persist:
		return -1
	var saved := int(settings.get_value("race", mode_key(slot)))
	return saved if saved in CYCLE else -1


func _unhandled_input(event: InputEvent) -> void:
	# Controlada por fora (apresentação, espectador em TV/livre): não troca de câmera
	if cinematic or local_control:
		return
	if event.is_action_pressed("camera_next"):
		cycle_mode()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("camera_orbit"):
		set_mode(_mode_before_orbit if mode == Mode.ORBIT else Mode.ORBIT)
		get_viewport().set_input_as_handled()
	elif mode == Mode.ORBIT:
		_orbit_input(event)


func _process(delta: float) -> void:
	if target == null:
		return
	_update_gearbox_memory()
	if cinematic:
		return
	var xf := target.get_global_transform_interpolated()
	if _update_fall(xf, delta):
		return
	looking_back = mode != Mode.ORBIT and (look_back_held if local_control else Input.is_action_pressed("look_back"))
	_back_t = move_toward(_back_t, 1.0 if looking_back else 0.0, look_back_speed * delta)
	var back := smoothstep(0.0, 1.0, _back_t)
	var speed_t := clampf(target.speed_kmh / 330.0, 0.0, 1.0)
	var target_fov := base_fov + speed_fov_boost * speed_t * speed_t

	match mode:
		Mode.ORBIT:
			_update_orbit(xf, delta)
			target_fov = base_fov
		Mode.CHASE, Mode.CHASE_FAR:
			_update_chase(xf, delta, back)
			if target.boost_active:
				target_fov += boost_fov * (1.0 - back)
			target_fov += impact_fov * _trauma * _trauma * (1.0 - back)
		Mode.DRIVER:
			var head := xf * _driver_head()
			if target.steer_input < -0.2:
				_mirror_index = 1
			elif target.steer_input > 0.2 or _back_t <= 0.0:
				_mirror_index = 0
			# Troca de retrovisor: a mira desliza de um para o outro (antes pulava de uma vez)
			_mirror_side = move_toward(_mirror_side, float(_mirror_index), 4.5 * delta) if _back_t > 0.0 else float(_mirror_index)
			var mirror := head.origin - head.basis.z
			if _onboard_gear:
				# O vidro no espaço do carro, levado pela transformação interpolada (a mesma da
				# câmera). Com a posição global do vidro, que só anda a cada passo da física, a
				# mira saltava vários graus por quadro com o carro em velocidade: o tremor que
				# se via ao olhar o retrovisor.
				var to_car := target.global_transform.affine_inverse()
				var left_glass := xf * (to_car * _onboard_gear.get_mirror_position(0))
				var right_glass := xf * (to_car * _onboard_gear.get_mirror_position(1))
				mirror = left_glass.lerp(right_glass, smoothstep(0.0, 1.0, _mirror_side))
				# O retrovisor para o qual se olha é desenhado a cada quadro e com mais definição
				_onboard_gear.focus_mirror = (0 if _mirror_side < 0.5 else 1) if _back_t > 0.0 else -1
			var at_mirror := Transform3D(Basis(), head.origin).looking_at(mirror, xf.basis.y)
			global_transform = head.interpolate_with(at_mirror, back)
			target_fov = lerpf(driver_fov + speed_fov_boost * 0.4 * speed_t, mirror_zoom_fov, back)
		_:
			# (as lentes da frente acompanham o piloto quando a cabine é avançada — a T-Cam ficaria atrás da
			# carenagem do canopy; a lente de trás fica no seu lugar, sobre a tomada de ar)
			var front: Transform3D = onboard[mode]
			front.origin += _cockpit_shift()
			global_transform = (xf * front).interpolate_with(xf * onboard_rear[mode], back)

	fov = lerpf(fov, target_fov, 1.0 - exp(-(12.0 if looking_back else 3.0) * delta))
	if _onboard_gear:
		_onboard_gear.mirrors_active = mode in [Mode.DRIVER, Mode.T_CAM, Mode.HOOD]
		if mode != Mode.DRIVER:
			_onboard_gear.focus_mirror = -1


# --- Queda (pista no céu) -------------------------------------------------------
## O carro está caindo da plataforma? (Visto daqui mesmo: vale offline e online.)
func is_target_falling() -> bool:
	if not _sky_checked:
		_sky_checked = true
		for n in get_tree().get_nodes_in_group("mood_aware"):
			if n is RaceTrack and (n as RaceTrack).layout and (n as RaceTrack).layout.sky:
				_sky_track = n
	if _sky_track == null or not _sky_track.is_built or target == null:
		return false
	if _sky_edges.is_empty():
		_sky_edges = [SkyDeck.edges(_sky_track, 1), SkyDeck.edges(_sky_track, -1)]
	if FallWatch.grounded(target):
		return false
	var pos := target.global_position
	var pr := _sky_track.path.project(pos)
	return FallWatch.off_deck(_sky_track, _sky_edges, pos, pr.x, pr.y)


## Câmera da queda: fica parada na borda olhando o carro cair. Retorna true enquanto ela manda.
func _update_fall(xf: Transform3D, delta: float) -> bool:
	if not is_target_falling():
		if _fall_eye != Vector3.INF:
			_fall_eye = Vector3.INF
			reset_after_cinematic()
		return false
	if _fall_eye == Vector3.INF:
		_fall_eye = global_position + Vector3.UP * 1.5
	var to := xf.origin - _fall_eye
	if to.length_squared() > 0.01:
		var up := Vector3.UP if absf(to.normalized().y) < 0.98 else Vector3.BACK
		global_transform = Transform3D(Basis.looking_at(to, up), _fall_eye)
	fov = lerpf(fov, base_fov - 8.0, 1.0 - exp(-2.0 * delta))
	return true


# --- Perseguição ---------------------------------------------------------------
func _update_chase(xf: Transform3D, delta: float, back: float) -> void:
	var far := mode == Mode.CHASE_FAR
	var distance := far_distance if far else chase_distance
	var height := far_height if far else chase_height
	# Na câmera longe os efeitos são mais discretos; olhando para trás, nenhum
	var life := (0.65 if far else 1.0) * (1.0 - back)
	var forward := xf.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		forward = _direction
	forward = forward.normalized()
	# Derrapagem: a câmera puxa para a direção em que o carro está indo de verdade
	var vel := target.linear_velocity
	vel.y = 0.0
	if vel.length() > 8.0:
		var slide := clampf(absf(target.body_slip_angle) / 0.5, 0.0, 1.0) * chase_slide_follow
		forward = forward.slerp(vel.normalized(), slide).normalized()
	# Velocidade (0..1 ao quadrado, suavizada): muda o enquadramento aos poucos
	var speed_t := clampf(target.speed_kmh / 330.0, 0.0, 1.0)
	_speed_frame = lerpf(_speed_frame, speed_t * speed_t, 1.0 - exp(-2.0 * delta))
	# Desvio pequeno (toque no volante): a câmera segue devagar; curva de verdade: rápido. Devagar
	# (grampos) ela alinha com mais calma e o carro gira no quadro; em alta, fica mais firme.
	var diff := rad_to_deg(_direction.angle_to(forward))
	var follow := lerpf(small_turn_smoothing, direction_smoothing * lerpf(0.8, 1.15, speed_t),
		smoothstep(small_turn_deg * 0.4, small_turn_deg * 1.6, diff))
	_direction = _direction.slerp(forward, 1.0 - exp(-follow * delta)).normalized()
	_height = lerpf(_height, height, 1.0 - exp(-4.0 * delta))
	# Trancos: o boost entra de uma vez (a câmera fica para trás e alcança); troca de marcha para
	# cima com o pé embaixo dá um soluço para a frente
	if target.boost_active and not _was_boost:
		_pull_v += chase_boost_kick * life
	_was_boost = target.boost_active
	var gear := int(target.gear)
	if gear > _last_gear and _last_gear >= 1 and target.throttle_input > 0.5:
		_pull_v -= chase_shift_kick * life
	_last_gear = gear
	# Inércia: afasta acelerando, aproxima freando (G longitudinal suavizado), numa mola com sobra
	var pull := clampf(_head_g.z * chase_accel_pull, -1.3, 1.1) * life
	var sp := _spring(_chase_pull, _pull_v, pull, chase_pull_spring, delta)
	_chase_pull = clampf(sp.x, -1.6, 1.6)
	_pull_v = sp.y
	# Mergulho: freando a câmera sobe um pouco e olha para baixo; acelerando, o contrário
	sp = _spring(_pitch, _pitch_v, clampf(_head_g.z, -5.0, 3.0), chase_pitch_spring, delta)
	_pitch = sp.x
	_pitch_v = sp.y
	var left := Vector3.UP.cross(_direction).normalized()
	# G lateral com zona morta (toques curtos não balançam a câmera); a mola demora a sair e passa
	# um pouco do ponto: é o assentamento na entrada e na saída da curva
	var g_in := clampf(_head_g.x, -4.0, 4.0)
	g_in = signf(g_in) * maxf(absf(g_in) - swing_deadzone_g, 0.0)
	sp = _spring(_cam_lat_g, _lat_v, g_in, chase_swing_spring, delta)
	_cam_lat_g = sp.x
	_lat_v = sp.y
	var lat_g := _cam_lat_g
	# Altura: a câmera acompanha a do carro com um pequeno atraso (lombadas, zebras, saltos)
	var car_y := xf.origin.y
	if is_nan(_follow_y) or absf(car_y - _follow_y) > 3.0:
		_follow_y = car_y
	_follow_y = lerpf(_follow_y, car_y, 1.0 - exp(-chase_height_follow * delta))
	_follow_y = clampf(_follow_y, car_y - chase_height_lag, car_y + chase_height_lag)
	var lag_y := (_follow_y - car_y) * life
	# Olhar para trás: a câmera dá a volta por cima/lado do carro (sem atravessá-lo).
	var dir := _direction.rotated(Vector3.UP, PI * back)
	var focus := xf.origin + Vector3.UP * 0.55
	var pos := focus - dir * (lerpf(distance, distance * 0.85, back) + _chase_pull + chase_speed_distance * _speed_frame * life) \
		+ Vector3.UP * (_height + sin(PI * back) * 0.8 - clampf(_head_g.y, -2.0, 2.0) * 0.05 * life
			+ lag_y - (chase_speed_drop * _speed_frame + _pitch * chase_pitch_lift) * life) \
		- left * lat_g * chase_lateral_swing * life
	# Olha para dentro da curva (velocidade de giro do carro)
	var yaw_in := clampf(target.angular_velocity.y, -1.5, 1.5)
	yaw_in = signf(yaw_in) * maxf(absf(yaw_in) - look_deadzone, 0.0)
	sp = _spring(_look_yaw, _look_v, yaw_in, chase_look_spring, delta)
	_look_yaw = sp.x
	_look_v = sp.y
	# (o olhar fica a meio caminho entre a altura seguida e a do carro: o carro sobe e desce no
	# quadro, mas não sai dele)
	var look := focus + dir * (4.0 + chase_look_ahead * _speed_frame * life) + left * _look_yaw * chase_look_into_turn * life \
		+ Vector3.UP * (lag_y * 0.5 + _pitch * chase_pitch_look * life)
	pos += _shake(delta, life)
	var up := Vector3.UP.rotated(dir, -lat_g * chase_roll_per_g * life + _shake_roll)
	global_transform = Transform3D(Basis(), pos).looking_at(look, up)


## Um passo de mola amortecida (spring = [frequência, amortecimento]): devolve (valor, velocidade).
## Em passos de no máximo 1/120 s, para não depender do FPS.
static func _spring(x: float, v: float, goal: float, spring: Vector2, delta: float) -> Vector2:
	var steps := clampi(ceili(delta * 120.0), 1, 8)
	var dt := minf(delta, 0.1) / steps
	for i in steps:
		v += (spring.x * spring.x * (goal - x) - 2.0 * spring.y * spring.x * v) * dt
		x += v * dt
	return Vector2(x, v)


## Tremida da câmera: alta velocidade, piso (zebra, brita, grama) e batidas (trauma que decai).
func _shake(delta: float, life: float) -> Vector3:
	_shake_t += delta
	_trauma = maxf(_trauma - delta * 1.4, 0.0)
	var kmh := target.speed_kmh
	var amount := shake_speed * smoothstep(200.0, 340.0, kmh)
	var rough := 0.0
	var off := 0.0
	for k in target.tire_surface.size():
		if target.tire_state[k] == F1Car.TireState.AIR:
			continue
		match target.tire_surface[k]:
			TrackSurface.Type.KERB:
				rough += 0.25
			TrackSurface.Type.GRAVEL:
				off += 0.25
			TrackSurface.Type.GRASS:
				off += 0.13
	amount += shake_surface * minf(rough, 1.0) * clampf(kmh / 120.0, 0.0, 1.0)
	amount += shake_offtrack * minf(off, 1.0) * clampf(kmh / 70.0, 0.15, 1.0)
	amount += shake_impact * _trauma * _trauma
	if amount <= 0.0005:
		_shake_roll = 0.0
		return Vector3.ZERO
	var f := 18.0 + 30.0 * _trauma + 10.0 * minf(off, 1.0)
	_shake_roll = _noise.get_noise_2d(_shake_t * f * 0.6, 150.0) * life \
		* (shake_roll_speed * smoothstep(200.0, 340.0, kmh) + shake_roll_impact * _trauma * _trauma)
	return Vector3(_noise.get_noise_2d(_shake_t * f, 0.0), _noise.get_noise_2d(_shake_t * f, 50.0),
		_noise.get_noise_2d(_shake_t * f, 100.0)) * amount * life


# --- Piloto ----------------------------------------------------------------------
## G do carro medido no passo de física (intervalo fixo): por quadro, com FPS diferente da física,
## a velocidade muda aos saltos e a leitura sairia cheia de picos.
func _physics_process(delta: float) -> void:
	if target:
		_update_head_g(target.global_transform, delta)


func _update_head_g(xf: Transform3D, delta: float) -> void:
	var velocity := target.linear_velocity
	var accel := (velocity - _prev_velocity) / maxf(delta, 0.0001)
	_prev_velocity = velocity
	# Teletransporte (recolocar o carro, ida ao box): salto de posição maior que a velocidade explica
	var jump := xf.origin.distance_to(_prev_pos)
	_prev_pos = xf.origin
	if jump > (velocity.length() + 10.0) * delta * 3.0:
		_raw_g = Vector3.ZERO
		return
	var local := xf.basis.inverse() * accel / 9.8
	# Batida: pico de desaceleração muito acima do que pneus e freios fazem (> 7 G)
	if local.length() > 7.0 and _raw_g.length() < 7.0:
		_trauma = minf(_trauma + (local.length() - 7.0) / 12.0, 1.0)
	_raw_g = local
	_head_g = _head_g.lerp(local.clamp(Vector3(-5, -5, -6), Vector3(5, 5, 6)), 1.0 - exp(-5.0 * delta))


## Pose da cabeça no espaço do carro: inércia joga a cabeça para fora da curva e para frente
## na frenagem; o olhar acompanha o esterço.
func _driver_head() -> Transform3D:
	var yaw := target.steering * head_look_into_turn
	var roll := -_head_g.x * head_roll_per_g
	var offset := Vector3(-_head_g.x * head_shift_per_g, 0.0, -_head_g.z * head_shift_per_g * 0.7)
	var basis := Basis(Vector3.UP, PI + yaw) * Basis(Vector3.RIGHT, deg_to_rad(driver_pitch_deg)) \
		* Basis(Vector3.BACK, roll)
	return Transform3D(basis, driver_eye + _cockpit_shift() + offset)


## Quanto o piloto está avançado no carro seguido (cabine avançada dos kits: `CarAssembly.cockpit_shift`).
func _cockpit_shift() -> Vector3:
	if target == null or target.assembly == null:
		return Vector3.ZERO
	return Vector3(0.0, 0.0, target.assembly.cockpit_shift)


# --- Órbita ----------------------------------------------------------------------
func _enter_orbit() -> void:
	if target == null:
		return
	var xf := target.global_transform
	var pivot := xf.origin + Vector3.UP * 0.45
	var rel := global_position - pivot
	var dist := maxf(rel.length(), 0.1)
	_orbit_distance = clampf(dist, orbit_min_distance, orbit_max_distance)
	_orbit_pitch = clampf(asin(clampf(rel.y / dist, -1.0, 1.0)), -0.15, 1.45)
	_orbit_yaw = atan2(rel.x, rel.z) - _heading(xf)
	_orbit_idle = 0.0


func _orbit_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if motion.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
			_orbit_yaw -= motion.relative.x * orbit_mouse_sensitivity
			_orbit_pitch += motion.relative.y * orbit_mouse_sensitivity
			_orbit_idle = 0.0
	elif event is InputEventMouseButton and event.pressed:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_orbit_distance *= 0.9
			_orbit_idle = 0.0
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_orbit_distance *= 1.1
			_orbit_idle = 0.0


func _update_orbit(xf: Transform3D, delta: float) -> void:
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() > 0.15:
		_orbit_yaw -= stick.x * orbit_stick_speed * delta
		_orbit_pitch += stick.y * orbit_stick_speed * 0.7 * delta
		_orbit_idle = 0.0
	_orbit_idle += delta
	if _orbit_idle > orbit_auto_delay:
		_orbit_yaw += orbit_auto_speed * delta
	_orbit_pitch = clampf(_orbit_pitch, -0.15, 1.45)
	_orbit_distance = clampf(_orbit_distance, orbit_min_distance, orbit_max_distance)

	var yaw := _heading(xf) + _orbit_yaw
	var dir := Vector3(sin(yaw) * cos(_orbit_pitch), sin(_orbit_pitch), cos(yaw) * cos(_orbit_pitch))
	var pivot := xf.origin + Vector3.UP * 0.45
	# Distância mínima na direção atual = borda de um elipsoide em volta do carro (não entra nele).
	var local := xf.basis.inverse() * dir
	var e := orbit_car_envelope
	var min_distance := 1.0 / sqrt(pow(local.x / e.x, 2) + pow(local.y / e.y, 2) + pow(local.z / e.z, 2))
	_orbit_distance = maxf(_orbit_distance, min_distance)
	var pos := pivot + dir * _orbit_distance

	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = [target.get_rid()]
	# Não atravessa objetos entre o carro e a câmera
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pivot, pos, 1, exclude))
	if hit:
		pos = hit.position - dir * 0.2
	# Nunca abaixo do chão: mede a altura do solo embaixo da câmera (a partir da altura do carro,
	# para não pegar uma ponte por cima dele)
	var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(pos.x, maxf(pos.y, pivot.y) + 2.0, pos.z), pos - Vector3.UP * 50.0, 1, exclude))
	if ground:
		pos.y = maxf(pos.y, ground.position.y + orbit_ground_clearance)
	elif _sky_track == null:
		pos.y = maxf(pos.y, orbit_ground_clearance)
	global_transform = Transform3D(Basis(), pos).looking_at(pivot, Vector3.UP)


static func _heading(xf: Transform3D) -> float:
	return atan2(xf.basis.z.x, xf.basis.z.z)


func _apply_mode_settings() -> void:
	near = 0.02 if mode == Mode.DRIVER else (0.03 if onboard.has(mode) else 0.08)
	# Na 1ª pessoa a cabeça do piloto fica invisível (estaríamos dentro do capacete).
	cull_mask = base_cull_mask
	if mode == Mode.DRIVER:
		cull_mask &= ~CarAssembly.HEAD_LAYER
	elif mode == Mode.HOOD:
		# (o volante e as mãos ficam: só saem a cabeça e o halo)
		cull_mask &= ~(CarAssembly.HEAD_LAYER | CarAssembly.HALO_LAYER)
	_back_t = 0.0
	reset_physics_interpolation()
