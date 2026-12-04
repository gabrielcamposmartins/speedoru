extends Node
## Controles de um jogador local na tela dividida (RaceManager.split): lê o teclado ou um controle
## direto (sem o mapa de ações, que é um só e só conhece o primeiro controle) e escreve no carro
## antes de cada passo de física, do mesmo jeito que o servidor faz com os carros dos jogadores da
## rede (o carro fica com player_controlled = false). Cada jogador tem um esquema (SCHEMES):
##   0 teclado WASD · 1 teclado setas · 2 controle 1 · 3 controle 2
## Além de dirigir: marchas, câmbio manual/automático, limitador, controle de tração, balanço de
## freio (só no controle), voltar à pista, ir para os boxes (dois toques), trocar de câmera e olhar
## para trás (a RaceCamera do jogador, com local_control = true). Start no controle pausa.

const SCHEMES := ["Teclado: WASD", "Teclado: setas", "Controle 1", "Controle 2"]
## Resumo de cada esquema (menu da tela dividida).
const HELP := [
	"W acelera · S freia e dá ré · A/D direção · F DRS · Espaço boost · Q/E marchas · G câmbio · C câmera · V olhar para trás · R voltar à pista · B boxes (2×) · Z limitador · T tração",
	"↑ acelera · ↓ freia e dá ré · ←/→ direção · O DRS · P boost · vírgula/ponto marchas · / câmbio · I câmera · U olhar para trás · J voltar à pista · Backspace boxes (2×) · ; limitador · ' tração",
	"RT acelera · LT freia · B ré · analógico esquerdo · A DRS · → do direcional boost · LB/RB marchas · X câmbio · Y câmera · analógico direito ◄ ► pneu (grid e boxes) · R3 olhar para trás · L3 voltar à pista · Back boxes (2×) · ← do direcional limitador · ↑/↓ balanço de freio · Start pausa",
]
## Teclas (físicas: a posição no teclado, qualquer layout) dos dois esquemas de teclado.
const KEYS := [
	{"up": KEY_W, "down": KEY_S, "left": KEY_A, "right": KEY_D, "drs": KEY_F, "boost": KEY_SPACE, "shift_up": KEY_E, "shift_down": KEY_Q,
		"gearbox": KEY_G, "camera": KEY_C, "look_back": KEY_V, "reset": KEY_R, "pit": KEY_B, "limiter": KEY_Z, "tc": KEY_T},
	{"up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT, "drs": KEY_O, "boost": KEY_P, "shift_up": KEY_PERIOD,
		"shift_down": KEY_COMMA, "gearbox": KEY_SLASH, "camera": KEY_I, "look_back": KEY_U, "reset": KEY_J, "pit": KEY_BACKSPACE,
		"limiter": KEY_SEMICOLON, "tc": KEY_APOSTROPHE},
]
## Botões do controle para as ações de toque.
const PAD := {"drs": JOY_BUTTON_A, "boost": JOY_BUTTON_DPAD_RIGHT, "shift_up": JOY_BUTTON_RIGHT_SHOULDER, "shift_down": JOY_BUTTON_LEFT_SHOULDER,
	"gearbox": JOY_BUTTON_X, "camera": JOY_BUTTON_Y, "look_back": JOY_BUTTON_RIGHT_STICK, "reset": JOY_BUTTON_LEFT_STICK, "pit": JOY_BUTTON_BACK,
	"limiter": JOY_BUTTON_DPAD_LEFT, "bias_up": JOY_BUTTON_DPAD_UP, "bias_down": JOY_BUTTON_DPAD_DOWN, "pause": JOY_BUTTON_START,
	"reverse": JOY_BUTTON_B}
## Nome da tecla ou do botão de cada esquema para os avisos do HUD (voltar aos boxes, limitador).
const LABELS := [
	{"pit": "B duas vezes", "limiter": "Z"},
	{"pit": "Backspace duas vezes", "limiter": ";"},
	{"pit": "Back duas vezes", "limiter": "← do direcional"},
]
const STICK_DEADZONE := 0.12
## Segundo toque em "boxes" dentro deste tempo (s) confirma a ida.
const PIT_CONFIRM := 2.0

var car: F1Car
var scheme := 0
var entry: RaceEntry
var manager: RaceManager
## Câmera deste jogador (a tela dividida define): trocar de modo e olhar para trás.
var camera: RaceCamera
var _was := {}
var _reversing := false
var _pit_asked := -10.0
## Lado em que o analógico direito está (-1, 0, +1): um pneu por movimento no seletor de pneus.
var _tyre_stick := 0


func setup(p_car: F1Car, p_scheme: int, p_entry: RaceEntry = null, p_manager: RaceManager = null) -> void:
	car = p_car
	scheme = clampi(p_scheme, 0, SCHEMES.size() - 1)
	entry = p_entry
	manager = p_manager
	car.player_controlled = false
	# Antes do carro em cada passo de física (como o BotDriver); roda pausado só para o Start do controle
	process_physics_priority = -10
	process_mode = Node.PROCESS_MODE_ALWAYS


## "[tecla]" da ação `action` ("pit" ou "limiter") no esquema deste jogador.
func label(action: String) -> String:
	return "[%s]" % str((LABELS[mini(scheme, 2)] as Dictionary).get(action, action))


func is_pad() -> bool:
	return scheme >= 2


func pad_device() -> int:
	return scheme - 2


func _down(action: String) -> bool:
	if is_pad():
		return PAD.has(action) and Input.is_joy_button_pressed(pad_device(), PAD[action])
	var keys: Dictionary = KEYS[scheme]
	return keys.has(action) and Input.is_physical_key_pressed(keys[action])


func _tapped(action: String) -> bool:
	var now := _down(action)
	var before: bool = _was.get(action, false)
	_was[action] = now
	return now and not before


func _physics_process(_delta: float) -> void:
	if car == null or not is_instance_valid(car):
		return
	# Start do segundo controle também pausa (o mapa de ações só conhece o primeiro)
	if is_pad() and pad_device() > 0 and _tapped("pause"):
		for pressed: bool in [true, false]:
			var ev := InputEventAction.new()
			ev.action = "pause"
			ev.pressed = pressed
			Input.parse_input_event(ev)
	if get_tree().paused:
		return
	var throttle := 0.0
	var brake := 0.0
	var reverse := 0.0
	var steer := 0.0
	if is_pad():
		var dev := pad_device()
		throttle = clampf(Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT), 0.0, 1.0)
		brake = clampf(Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT), 0.0, 1.0)
		reverse = 1.0 if _down("reverse") else 0.0
		var x := Input.get_joy_axis(dev, JOY_AXIS_LEFT_X)
		steer = -signf(x) * clampf((absf(x) - STICK_DEADZONE) / (1.0 - STICK_DEADZONE), 0.0, 1.0)
	else:
		throttle = 1.0 if _down("up") else 0.0
		steer = (1.0 if _down("left") else 0.0) - (1.0 if _down("right") else 0.0)
		# Uma tecla só para freio e ré: freia andando para a frente; parado (ou já de ré), dá ré
		if _down("down"):
			if _reversing or car.linear_velocity.dot(car.global_basis.z) < 1.0:
				_reversing = true
				reverse = 1.0
			else:
				brake = 1.0
		else:
			_reversing = false
	car.throttle_input = throttle
	car.brake_input = brake
	# No câmbio manual a ré é uma marcha (como no carro do jogador solo)
	car.reverse_input = reverse if car.automatic else 0.0
	if not car.automatic and not is_pad() and reverse > 0.0:
		car.brake_input = 1.0
	car.steer_input = clampf(steer, -1.0, 1.0)
	car.drs_requested = _down("drs")
	car.boost_input = _down("boost")
	if _tapped("shift_up"):
		car.shift_up()
	if _tapped("shift_down"):
		car.shift_down()
	if _tapped("gearbox"):
		car.automatic = not car.automatic
	if _tapped("limiter"):
		car.limiter_on = not car.limiter_on
	if _tapped("tc"):
		car.traction_control = not car.traction_control
	if _tapped("bias_up"):
		car.adjust_brake_bias(0.005)
	if _tapped("bias_down"):
		car.adjust_brake_bias(-0.005)
	if _tapped("reset"):
		car.reset_car()
	if _tapped("pit"):
		_ask_pit()
	if camera and is_instance_valid(camera):
		camera.look_back_held = _down("look_back")
		if _tapped("camera"):
			camera.cycle_mode()
	# Com o seletor de pneus aberto (grid ou box), o analógico direito do controle para a direita
	# passa para o próximo pneu e para a esquerda volta ao anterior (quem está no teclado tem as
	# teclas dos cartões)
	if is_pad() and manager and entry:
		var side := RaceManager.stick_side(Input.get_joy_axis(pad_device(), JOY_AXIS_RIGHT_X), _tyre_stick)
		if side != _tyre_stick:
			_tyre_stick = side
			if side != 0 and manager.tyre_select_mode(entry) != "":
				manager.cycle_compound(entry, side)


## Voltar aos boxes: o primeiro toque avisa, o segundo (em até PIT_CONFIRM s) leva o carro.
func _ask_pit() -> void:
	if manager == null or entry == null or manager.control == null or not manager.control.can_return_to_pit(entry):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _pit_asked <= PIT_CONFIRM:
		_pit_asked = -10.0
		manager.control.return_to_pit(entry)
	else:
		_pit_asked = now
		manager.notify_entry(entry, "VOLTAR AOS BOXES?", "Aperte de novo para confirmar", false)
