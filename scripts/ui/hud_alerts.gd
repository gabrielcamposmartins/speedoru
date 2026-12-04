extends Node
## Alertas sonoros discretos do HUD do jogador (sons de tools/generate_alert_sounds.py):
##   * volta mais rápida da corrida feita por este carro;
##   * dá para abrir o DRS (e avisa o painel, que mostra o aviso estilizado: CarCluster.drs_cue);
##   * bateria totalmente cheia (depois de ter sido usada).
##
## "Dá para abrir o DRS": permitido pela regra, acima da velocidade mínima, sem frear e ainda
## fechado, com o pé embaixo e o volante quase reto por um instante (uma reta, onde ele serve). O
## aviso toca quando isso começa e não se repete antes de COOLDOWN_S; o painel fica aceso enquanto
## der para abrir.
##
## Sem class_name: o HUD carrega com preload. Os sons tocam mesmo antes de o editor importá-los
## (lidos direto do disco).

const SOUNDS := {
	"fastest": "res://assets/audio/ui/fastest_lap.wav",
	"drs": "res://assets/audio/ui/drs_ready.wav",
	"battery": "res://assets/audio/ui/battery_full.wav",
}
## Volume de cada aviso (dB): baixos, por cima do motor.
const VOLUME_DB := {"fastest": -8.0, "drs": -12.0, "battery": -11.0}
## DRS: tempo com o pé embaixo e o volante reto antes do aviso, e intervalo mínimo entre avisos.
const STRAIGHT_S := 0.35
const COOLDOWN_S := 5.0
## Bateria: o aviso de cheia só volta a valer depois de ela cair abaixo disto.
const BATTERY_REARM := 0.9

## RaceHud dono (car, cluster, manager, entry).
var hud: Node
var _players := {}
var _fastest_seen := 0.0
var _fastest_mine := false
var _primed := false
var _battery_armed := false
var _straight := 0.0
var _ready_now := false
var _since_cue := 100.0
## Quantas vezes cada aviso tocou (para os testes).
var counts := {"fastest": 0, "drs": 0, "battery": 0}


static func stream(path: String) -> AudioStream:
	if ResourceLoader.exists(path):
		return load(path)
	var file := ProjectSettings.globalize_path(path)
	return AudioStreamWAV.load_from_file(file) if FileAccess.file_exists(file) else null


func _ready() -> void:
	for key: String in SOUNDS:
		var p := AudioStreamPlayer.new()
		p.stream = stream(SOUNDS[key])
		p.volume_db = VOLUME_DB[key]
		p.bus = &"Master"
		add_child(p)
		_players[key] = p


func play(key: String) -> void:
	counts[key] = int(counts[key]) + 1
	var p: AudioStreamPlayer = _players.get(key)
	if p and p.stream:
		p.play()


func _manager() -> RaceManager:
	if hud == null:
		return null
	if hud.manager:
		return hud.manager
	return hud.get_parent().get_node_or_null("RaceManager") as RaceManager if hud.get_parent() else null


func _process(delta: float) -> void:
	var car: F1Car = hud.car if hud else null
	if car == null or not is_instance_valid(car):
		return
	var rm := _manager()
	var entry: RaceEntry = (hud.entry if hud.entry else rm.player_entry) if rm else null
	# Só o carro do jogador, andando (não em pausa, na garagem, parado no grid ou no pit stop)
	var driving := not get_tree().paused and not car.hold \
		and (rm == null or rm.state in [RaceManager.State.RACING, RaceManager.State.PRACTICE, RaceManager.State.QUALIFYING])
	_update_drs(car, driving, delta)
	_update_battery(car, driving)
	if rm and entry:
		_update_fastest(rm, entry)


func _update_drs(car: F1Car, driving: bool, delta: float) -> void:
	_since_cue += delta
	var can := driving and can_open_drs(car)
	if not can:
		_straight = 0.0
		_ready_now = false
	else:
		if car.throttle_input > 0.85 and absf(car.steer_input) < 0.15:
			_straight += delta
		else:
			_straight = 0.0
		if not _ready_now and _straight >= STRAIGHT_S:
			_ready_now = true
			if _since_cue >= COOLDOWN_S:
				_since_cue = 0.0
				play("drs")
				if hud.cluster:
					hud.cluster.drs_cue()
	if hud.cluster:
		hud.cluster.drs_ready = _ready_now


## O DRS abriria agora se o jogador apertasse? (as mesmas condições do F1CarCore.update_drs)
static func can_open_drs(car: F1Car) -> bool:
	return car.drs_allowed and not car.drs_open and car.speed_kmh >= car.drs_min_speed_kmh and car.brake_input < 0.05


func _update_battery(car: F1Car, driving: bool) -> void:
	if car.battery < BATTERY_REARM:
		_battery_armed = true
	elif _battery_armed and car.battery >= 0.999 and driving:
		_battery_armed = false
		play("battery")


func _update_fastest(rm: RaceManager, entry: RaceEntry) -> void:
	_note_fastest(rm.fastest_lap, rm.fastest_entry == entry, rm.state in [RaceManager.State.RACING, RaceManager.State.FINISHED])


## Volta mais rápida da corrida (s), se ela é deste carro e se a corrida está valendo. Toca quando
## aparece uma volta mais rápida nova e ela é do jogador. A primeira leitura só guarda o estado:
## quem entra no meio da corrida não ouve o aviso de uma volta antiga.
func _note_fastest(lap: float, mine: bool, racing: bool) -> void:
	if _primed and racing and lap > 0.0 and mine and (not is_equal_approx(lap, _fastest_seen) or not _fastest_mine):
		play("fastest")
	_fastest_seen = lap
	_fastest_mine = mine
	_primed = true
