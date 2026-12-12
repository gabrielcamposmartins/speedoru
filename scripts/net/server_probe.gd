extends Node
## Sonda de servidor: descobre se um servidor do jogo responde, sem entrar nele.
##
## A tela de multiplayer mostra o estado do servidor oficial (NetProtocol.DEFAULT_HOST) mesmo
## quando o jogo está ligado em outro endereço (ou em nenhum). A sonda resolve o nome fora do
## quadro (IP.resolve_hostname_queue_item), abre uma conexão ENet própria — fora do multiplayer do
## jogo —, espera a resposta e fecha na hora. Para o servidor é uma conexão que cai antes de se
## apresentar: nenhuma conta entra, nada é criado.
##
## Uso: var probe := PROBE.new(); add_child(probe); probe.start(host, porta); sinal finished(up).
## state: "" (parada), "checking", "up" ou "down".

signal finished(up: bool)

## Tempo máximo (s) para resolver o nome e receber a resposta.
const TIMEOUT := 4.0

var state := ""
var host := ""
var port := 0

var _resolve := -1
var _peer: ENetMultiplayerPeer
var _left := 0.0


func start(p_host: String, p_port: int, timeout := TIMEOUT) -> void:
	_close()
	host = p_host
	port = p_port
	state = "checking"
	_left = timeout
	if p_host.is_valid_ip_address():
		_connect(p_host)
	else:
		# (sem o endereço guardado: o servidor oficial muda de IP a cada vez que liga)
		IP.clear_cache(p_host)
		_resolve = IP.resolve_hostname_queue_item(p_host)
		if _resolve == IP.RESOLVER_INVALID_ID:
			_resolve = -1
			_finish(false)


func _connect(address: String) -> void:
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_client(address, port) != OK:
		_peer = null
		_finish(false)


func _process(delta: float) -> void:
	if state != "checking":
		return
	_left -= delta
	if _resolve >= 0:
		var status := IP.get_resolve_item_status(_resolve)
		if status == IP.RESOLVER_STATUS_DONE:
			var address := IP.get_resolve_item_address(_resolve)
			IP.erase_resolve_item(_resolve)
			_resolve = -1
			if address == "":
				_finish(false)
			else:
				_connect(address)
		elif status != IP.RESOLVER_STATUS_WAITING:
			IP.erase_resolve_item(_resolve)
			_resolve = -1
			_finish(false)
	elif _peer != null:
		_peer.poll()
		var status := _peer.get_connection_status()
		if status == MultiplayerPeer.CONNECTION_CONNECTED:
			_finish(true)
		elif status == MultiplayerPeer.CONNECTION_DISCONNECTED:
			_finish(false)
	if state == "checking" and _left <= 0.0:
		_finish(false)


func _finish(up: bool) -> void:
	_close()
	state = "up" if up else "down"
	finished.emit(up)


func _close() -> void:
	if _resolve >= 0:
		IP.erase_resolve_item(_resolve)
		_resolve = -1
	if _peer != null:
		_peer.close()
		_peer = null


func _exit_tree() -> void:
	_close()
