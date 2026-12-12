extends Node
## Rede (autoload "Net"): o mesmo nó existe no cliente e no servidor dedicado, porque os RPCs do
## Godot precisam do mesmo caminho dos dois lados.
##
## Cliente: conecta ao servidor (ENet), entra com o token do aparelho (user://account.cfg, criado
## na primeira vez) e espelha a conta no Profile (modo "remote": créditos, coleção e giros só mudam
## pelo servidor). As telas usam request() e os sinais. Se o servidor não responde, o jogo segue
## offline (Profile local; sem loja, sem multiplayer).
## O endereço aceita IPv4, IPv6 e nomes (NetProtocol.parse_address). O aparelho guarda servidores
## com nome e as últimas conexões, e pode abrir o próprio servidor (local_host, LocalHost).
## Servidor: o GameServer chama Net.host() e recebe as mensagens por handler.

signal connection_changed(online: bool)
signal message(type: String, data: Dictionary)
signal account_changed
signal race_snapshot(data: PackedByteArray)
signal race_state(data: Dictionary)
## Servidores salvos ou histórico mudaram.
signal servers_changed

const ACCOUNT_FILE := "user://account.cfg"
const TOURNAMENT_SCREEN := preload("res://scripts/ui/tournament_screen.gd")

var is_server := false
var online := false
var account := {}
## Sala e grupo atuais ({} = nenhum), como o servidor mandou por último.
var room := {}
var party := {}
## Último erro de conexão (versão diferente, banco fora do ar…), para a tela de multiplayer.
var last_error := ""
## Servidor: quem recebe as mensagens (GameServer).
var handler: Object
var server_host := NetProtocol.DEFAULT_HOST
var server_port := NetProtocol.DEFAULT_PORT
## Arquivo com o token da conta deste aparelho. --account=nome usa outro (dois jogos no mesmo PC).
var account_file := ACCOUNT_FILE
## Espelha a conta no autoload Profile (os testes com vários clientes no mesmo processo desligam).
var auto_profile := true
## Troca para a cena da corrida quando a sala larga (os testes desligam).
var auto_race := true
## Servidor aberto por este jogo (só no cliente).
var local_host: LocalHost
## Comandos do carro na corrida em rede: número de sequência e contadores das ações de toque.
## Contínuos entre corridas (o NetRaceClient é recriado a cada uma): no recomeço o servidor já tem
## a corrida nova enquanto os últimos comandos da antiga ainda chegam, e uma numeração que
## voltasse a 1 seria descartada por ele.
var input_seq := 0
var input_counts := PackedFloat32Array()

var _peer: ENetMultiplayerPeer
var _pending := {}
var _req_seq := 0
var _equip_timer := 0.0
var _equip_pending: Variant = null
var _retry := 0.0
var _connecting := false
## Resolução do nome do servidor em andamento (IP.resolve_hostname_queue_item; -1 = nenhuma) e até
## quando (ms) esperar por ela.
var _resolve := -1
var _resolve_until := 0
## Sem servidor: nova tentativa depois de uma que falhou ou de uma queda (s). Curto para o jogo notar
## logo um servidor que acabou de ligar (custa um DNS e uns pacotes UDP a cada tentativa).
const RETRY_OFFLINE := 3.0
const RETRY_DROPPED := 2.0
## Conectando: desiste se o servidor não responde entre estes tempos (ms; ENet). Depois de conectado
## vale a tolerância maior (_relax_timeout).
const CONNECT_TIMEOUT_MIN := 3000
const CONNECT_TIMEOUT_MAX := 6000
const RESOLVE_TIMEOUT_MS := 5000
var _local_owned := {}
## Última coleção da conta guardada ("servidor|ids"; evita regravar o arquivo a cada "account").
var _saved_collection := ""
## Última cópia da conta guardada (evita regravar o arquivo a cada "account").
var _saved_account := ""
## Tirado do servidor pelo anfitrião: não reconecta sozinho.
var _kicked := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args() + OS.get_cmdline_args()
	is_server = "--server" in args
	for a in args:
		if a.begins_with("--account="):
			account_file = "user://account_%s.cfg" % a.substr(10).validate_filename()
	var cfg := ConfigFile.new()
	if cfg.load(account_file) == OK:
		if not is_server:
			# testes (sem janela ou --offline) não regravam o arquivo da conta do jogador
			_migrate_old_hosts(cfg, DisplayServer.get_name() != "headless" and not "--offline" in args)
		server_host = str(cfg.get_value("server", "host", server_host))
		server_port = int(cfg.get_value("server", "port", server_port))
	for a in args:
		if a.begins_with("--connect="):
			var addr := NetProtocol.parse_address(a.substr(10))
			if addr["host"] != "":
				server_host = addr["host"]
				server_port = addr["port"]
	if not is_server:
		local_host = LocalHost.new()
		local_host.name = "LocalHost"
		add_child(local_host)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_disconnected)
	if not is_server:
		apply_saved_collection()
	if not is_server and DisplayServer.get_name() != "headless" and not "--offline" in args:
		connect_to_server.call_deferred()


# ---------------------------------------------------------------------------
# Servidor
# ---------------------------------------------------------------------------
func host(port: int, p_handler: Object) -> Error:
	handler = p_handler
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, NetProtocol.MAX_CLIENTS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = _peer
	multiplayer.peer_connected.connect(func(id: int) -> void:
		_relax_timeout(id)
		handler.on_peer_connected(id))
	multiplayer.peer_disconnected.connect(func(id: int) -> void: handler.on_peer_disconnected(id))
	return OK


## Servidor: derruba a conexão de um jogador.
func kick(peer: int) -> void:
	if _peer and peer in multiplayer.get_peers():
		_peer.disconnect_peer(peer)


func send(peer: int, type: String, data: Dictionary = {}) -> void:
	if multiplayer.multiplayer_peer and peer in multiplayer.get_peers():
		msg.rpc_id(peer, type, data)


# ---------------------------------------------------------------------------
# Cliente
# ---------------------------------------------------------------------------
func connect_to_server(host_name := "", port := 0) -> void:
	if is_server or _connecting or online:
		return
	if host_name != "":
		server_host = host_name
	if port > 0:
		server_port = port
	_connecting = true
	_kicked = false
	_cancel_resolve()
	if server_host.is_valid_ip_address():
		_open_peer(server_host)
		return
	# O servidor oficial muda de IP a cada vez que a VM liga (o DNS é atualizado no boot), e o Godot
	# guardaria o endereço resolvido até fechar o jogo: o jogo ficava batendo no IP velho. Cada tentativa
	# resolve o nome de novo, fora do quadro (sem travar o jogo esperando o DNS).
	IP.clear_cache(server_host)
	_resolve = IP.resolve_hostname_queue_item(server_host)
	_resolve_until = Time.get_ticks_msec() + RESOLVE_TIMEOUT_MS
	if _resolve == IP.RESOLVER_INVALID_ID:
		_resolve = -1
		_attempt_failed()


func _open_peer(address: String) -> void:
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_client(address, server_port) != OK:
		_peer = null
		_attempt_failed()
		return
	var server := _peer.get_peer(1)
	if server:
		server.set_timeout(32, CONNECT_TIMEOUT_MIN, CONNECT_TIMEOUT_MAX)
	multiplayer.multiplayer_peer = _peer


## A resolução do nome terminou (ou estourou o tempo): conecta no endereço ou agenda outra tentativa.
func _poll_resolve() -> void:
	var status := IP.get_resolve_item_status(_resolve)
	if status == IP.RESOLVER_STATUS_DONE:
		var address := IP.get_resolve_item_address(_resolve)
		_cancel_resolve()
		if address == "" or not _connecting:
			_attempt_failed()
		else:
			_open_peer(address)
	elif status != IP.RESOLVER_STATUS_WAITING or Time.get_ticks_msec() > _resolve_until:
		_cancel_resolve()
		_attempt_failed()


func _cancel_resolve() -> void:
	if _resolve >= 0:
		IP.erase_resolve_item(_resolve)
		_resolve = -1


func _attempt_failed() -> void:
	_connecting = false
	_retry = RETRY_OFFLINE


## Endereço do servidor escolhido na tela de multiplayer (fica salvo neste aparelho).
func set_server(host_name: String, port: int) -> void:
	server_host = host_name.strip_edges()
	server_port = port if port > 0 else NetProtocol.DEFAULT_PORT
	var cfg := ConfigFile.new()
	cfg.load(account_file)
	cfg.set_value("server", "host", server_host)
	cfg.set_value("server", "port", server_port)
	cfg.save(account_file)
	apply_saved_collection()


## Troca de servidor: desconecta e conecta no novo endereço (persist: vira o servidor padrão).
func switch_server(host_name: String, port: int, persist := true) -> void:
	if persist:
		set_server(host_name, port)
	else:
		server_host = host_name.strip_edges()
		server_port = port if port > 0 else NetProtocol.DEFAULT_PORT
	disconnect_from_server()
	apply_saved_collection()
	_connecting = false
	connect_to_server()


## Endereço atual para mostrar ("host:porta", IPv6 entre colchetes).
func server_address() -> String:
	return NetProtocol.format_address(server_host, server_port)


## Guarda a coleção e os créditos da conta deste servidor no arquivo da conta (por endereço: o
## servidor da internet e o hospedado têm contas diferentes). Offline, a garagem usa esta coleção (a da
## conta, na última conexão) e mostra estes créditos; o aparelho não tem coleção própria.
func _save_collection(ids: Array, wallet := []) -> void:
	var list := ids.map(func(id: Variant) -> String: return str(id))
	list.sort()
	var sig := server_address() + "|" + ",".join(list) + "|" + str(wallet)
	if sig == _saved_collection:
		return
	_saved_collection = sig
	var cfg := ConfigFile.new()
	cfg.load(account_file)
	var by: Variant = cfg.get_value("collection", "by_server", {})
	if not by is Dictionary:
		by = {}
	by[server_address()] = list
	cfg.set_value("collection", "by_server", by)
	if wallet.size() >= 2:
		var wallets: Variant = cfg.get_value("collection", "wallet_by_server", {})
		if not wallets is Dictionary:
			wallets = {}
		wallets[server_address()] = wallet
		cfg.set_value("collection", "wallet_by_server", wallets)
	cfg.save(account_file)


## Offline: vale a coleção da conta no servidor atual (a guardada na última conexão; sem ela, só o que
## vem com o jogo) e os créditos dela. O carro fica só com o que essa coleção tem; as roletas e os
## créditos de corrida só existem conectado.
func apply_saved_collection() -> void:
	var profile := get_node_or_null("/root/Profile") as PlayerProfile if auto_profile else null
	if profile == null or profile.mode != "local":
		return
	var cfg := ConfigFile.new()
	cfg.load(account_file)
	var by: Variant = cfg.get_value("collection", "by_server", {})
	var ids: Variant = (by as Dictionary).get(server_address()) if by is Dictionary else null
	profile.other_owned = {}
	profile.other_known = false
	profile.owned = {}
	if ids is Array:
		for id in ids:
			if ShopCatalog.ITEMS.has(str(id)):
				profile.owned[str(id)] = true
	var wallets: Variant = cfg.get_value("collection", "wallet_by_server", {})
	var w: Variant = (wallets as Dictionary).get(server_address()) if wallets is Dictionary else null
	if w is Array and (w as Array).size() >= 2:
		profile.credits = maxi(int(w[0]), 0)
		profile.tickets = maxi(int(w[1]), 0)
	profile.clamp_equipped()
	profile.changed.emit()


# ---------------------------------------------------------------------------
# Cópia do perfil (no arquivo da conta, por servidor): offline o menu de perfil mostra a da última conexão
# ---------------------------------------------------------------------------
## Guarda uma resposta do servidor ("account", "profile", "ranking") com a hora em que chegou.
func cache_set(key: String, data: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.load(account_file)
	var by: Variant = cfg.get_value("cache", key, {})
	if not by is Dictionary:
		by = {}
	by[server_address()] = {"t": int(Time.get_unix_time_from_system()), "data": data}
	cfg.set_value("cache", key, by)
	cfg.save(account_file)


func _cache_entry(key: String) -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(account_file)
	var by: Variant = cfg.get_value("cache", key, {})
	var e: Variant = (by as Dictionary).get(server_address()) if by is Dictionary else null
	return e if e is Dictionary and (e as Dictionary).get("data") is Dictionary else {}


## A cópia guardada ({} sem nenhuma).
func cached(key: String) -> Dictionary:
	return _cache_entry(key).get("data", {})


## Quando a cópia chegou (hora Unix; 0 sem nenhuma).
func cached_at(key: String) -> int:
	return int(_cache_entry(key).get("t", 0))


## O que o card e o menu de perfil usam da conta, guardado a cada mudança (sem o relógio das missões).
func _cache_account() -> void:
	var keep := {}
	for k in ["id", "name", "code", "title", "titles", "missions", "race_spins", "level", "xp", "xp_next", "behavior"]:
		if account.has(k):
			keep[k] = account[k]
	if keep.get("missions") is Dictionary:
		keep["missions"] = (keep["missions"] as Dictionary).duplicate()
		(keep["missions"] as Dictionary).erase("reset_in")
	if keep.get("titles") is PackedStringArray:
		keep["titles"] = Array(keep["titles"])
	keep["wins"] = int((account.get("counters", {}) as Dictionary).get("wins", 0))
	var sig := server_address() + "|" + str(keep)
	if sig == _saved_account:
		return
	_saved_account = sig
	cache_set("account", keep)


## Nome guardado no aparelho (o mesmo que vai ao servidor no login).
func local_name() -> String:
	var cfg := ConfigFile.new()
	cfg.load(account_file)
	return str(cfg.get_value("account", "name", "Jogador"))


# ---------------------------------------------------------------------------
# Servidores salvos e histórico (no arquivo da conta deste aparelho)
# ---------------------------------------------------------------------------
## [{name, host, port}] na ordem em que foram salvos.
func saved_servers() -> Array:
	return _cfg_list("saved")


## Salva (ou renomeia) um servidor com nome.
func save_server(label: String, host_name: String, port: int) -> void:
	var list := saved_servers().filter(func(e: Dictionary) -> bool: return not _same(e, host_name, port))
	var name := label.strip_edges().substr(0, 32)
	list.append({"name": name if name != "" else NetProtocol.format_address(host_name, port), "host": host_name, "port": port})
	_cfg_store("saved", list.slice(maxi(list.size() - NetProtocol.SAVED_SERVERS_MAX, 0)))


func forget_server(host_name: String, port: int) -> void:
	_cfg_store("saved", saved_servers().filter(func(e: Dictionary) -> bool: return not _same(e, host_name, port)))


## Nome salvo para o endereço ("" se não tem).
func server_name(host_name: String, port: int) -> String:
	for e: Dictionary in saved_servers():
		if _same(e, host_name, port):
			return str(e["name"])
	return ""


## Últimas conexões que deram certo, a mais nova primeiro: [{host, port, t}].
func server_history() -> Array:
	return _cfg_list("history")


func clear_history() -> void:
	_cfg_store("history", [])


func _remember_connection() -> void:
	var list := server_history().filter(func(e: Dictionary) -> bool: return not _same(e, server_host, server_port))
	list.push_front({"host": server_host, "port": server_port, "t": int(Time.get_unix_time_from_system())})
	_cfg_store("history", list.slice(0, NetProtocol.SERVER_HISTORY_MAX))


## Troca, no arquivo da conta, os endereços antigos do servidor oficial (NetProtocol.OLD_HOSTS) pelo
## atual: servidor escolhido, servidores salvos, histórico e coleção guardada por servidor. Sem
## persist, só muda o cfg em memória.
func _migrate_old_hosts(cfg: ConfigFile, persist := true) -> void:
	var fix := func(h: Variant) -> Variant:
		return NetProtocol.DEFAULT_HOST if str(h) in NetProtocol.OLD_HOSTS else h
	var changed := false
	var host_name: Variant = cfg.get_value("server", "host", "")
	if fix.call(host_name) != host_name:
		cfg.set_value("server", "host", NetProtocol.DEFAULT_HOST)
		changed = true
	for key in ["saved", "history"]:
		var list: Variant = cfg.get_value("servers", key, [])
		if not list is Array:
			continue
		var out := []
		for e: Variant in list:
			if not e is Dictionary:
				continue
			if fix.call(e.get("host", "")) != e.get("host", ""):
				e = (e as Dictionary).duplicate()
				e["host"] = NetProtocol.DEFAULT_HOST
				changed = true
			# o mesmo servidor pode já estar na lista com o endereço novo: fica a primeira
			if out.any(func(o: Dictionary) -> bool: return _same(o, str(e.get("host", "")), int(e.get("port", 0)))):
				continue
			out.append(e)
		cfg.set_value("servers", key, out)
	var by: Variant = cfg.get_value("collection", "by_server", {})
	if by is Dictionary:
		for addr: Variant in (by as Dictionary).keys():
			var a := NetProtocol.parse_address(str(addr))
			if str(a["host"]) in NetProtocol.OLD_HOSTS:
				var new_addr := NetProtocol.format_address(NetProtocol.DEFAULT_HOST, int(a["port"]))
				if not by.has(new_addr):
					by[new_addr] = by[addr]
				by.erase(addr)
				changed = true
		cfg.set_value("collection", "by_server", by)
	if changed and persist:
		cfg.save(account_file)


static func _same(e: Dictionary, host_name: String, port: int) -> bool:
	return str(e.get("host", "")) == host_name and int(e.get("port", 0)) == port


func _cfg_list(key: String) -> Array:
	var cfg := ConfigFile.new()
	cfg.load(account_file)
	var v: Variant = cfg.get_value("servers", key, [])
	if not v is Array:
		return []
	return (v as Array).filter(func(e: Variant) -> bool: return e is Dictionary and str(e.get("host", "")) != "")


func _cfg_store(key: String, list: Array) -> void:
	var cfg := ConfigFile.new()
	cfg.load(account_file)
	cfg.set_value("servers", key, list)
	cfg.save(account_file)
	servers_changed.emit()


func disconnect_from_server() -> void:
	_cancel_resolve()
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	_set_online(false)


## Mais tolerância antes de dar a conexão por perdida (NetProtocol.PEER_TIMEOUT_*).
func _relax_timeout(peer_id: int) -> void:
	if _peer == null:
		return
	var p := _peer.get_peer(peer_id)
	if p:
		p.set_timeout(32, NetProtocol.PEER_TIMEOUT_MIN, NetProtocol.PEER_TIMEOUT_MAX)


func _on_connected() -> void:
	_connecting = false
	_relax_timeout(1)
	var cfg := ConfigFile.new()
	cfg.load(account_file)
	var token := str(cfg.get_value("account", "token", ""))
	if token == "":
		token = Crypto.new().generate_random_bytes(24).hex_encode()
		cfg.set_value("account", "token", token)
		cfg.save(account_file)
	var name := str(cfg.get_value("account", "name", "Jogador"))
	var hello := {"version": NetProtocol.VERSION, "token": token, "name": name}
	# O carro deste aparelho (visual e engenharia) vai junto: o servidor o usa nas corridas
	var profile := get_node_or_null("/root/Profile") as PlayerProfile if auto_profile else null
	if profile and profile.mode == "local":
		hello["car"] = profile.equipped.duplicate(true)
		_local_owned = profile.owned.duplicate()
	msg.rpc_id(1, "hello", hello)


func _on_failed() -> void:
	_connecting = false
	multiplayer.multiplayer_peer = null
	_retry = RETRY_OFFLINE


func _on_disconnected() -> void:
	multiplayer.multiplayer_peer = null
	_set_online(false)
	_retry = 0.0 if _kicked else RETRY_DROPPED


func _set_online(value: bool) -> void:
	if online == value:
		return
	online = value
	if online:
		last_error = ""
	else:
		room = {}
		party = {}
	var profile := get_node_or_null("/root/Profile") as PlayerProfile if auto_profile else null
	if profile:
		if online:
			profile.mode = "remote"
			# Servidor que aceita o carro do aparelho: a coleção local também vale para montar o carro
			profile.extra_owned = _local_owned.duplicate() if bool(account.get("trust_car", false)) else {}
			# Não há mais coleção "do aparelho": só a da conta no servidor (sem selos de origem)
			profile.other_owned = {}
			profile.other_known = false
			if not profile.equip_requested.is_connected(_on_equip_requested):
				profile.equip_requested.connect(_on_equip_requested)
		else:
			# Offline: volta ao perfil local do aparelho
			profile.mode = "local"
			profile.extra_owned = {}
			profile.load_profile()
			apply_saved_collection()
			profile.changed.emit()
	connection_changed.emit(online)


func _process(delta: float) -> void:
	if is_server:
		return
	if _resolve >= 0:
		_poll_resolve()
	if not online and not _connecting and _retry > 0.0:
		_retry -= delta
		if _retry <= 0.0:
			connect_to_server()
	# Equipamento: junta os cliques (sliders da engenharia) e manda no máximo 3 vezes por segundo
	if _equip_pending != null:
		_equip_timer -= delta
		if _equip_timer <= 0.0:
			send_to_server("equip", {"equipped": _equip_pending})
			_equip_pending = null


func _on_equip_requested(equipped: Dictionary) -> void:
	_equip_pending = equipped
	if _equip_timer <= 0.0:
		_equip_timer = 0.33


## Latência (ida e volta até o servidor, ms, média do ENet); -1 sem conexão.
func ping_ms() -> int:
	if is_server or not online or _peer == null:
		return -1
	var server := _peer.get_peer(1)
	if server == null:
		return -1
	return int(server.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


func send_to_server(type: String, data: Dictionary = {}) -> void:
	if online or type == "hello":
		msg.rpc_id(1, type, data)


## Pedido com resposta: manda type com um id e espera a mensagem de resposta com o mesmo id.
## Devolve o data da resposta ({"ok": false, "error": ...} se cair a conexão ou demorar 10 s).
func request(type: String, data: Dictionary = {}) -> Dictionary:
	if not online:
		return {"ok": false, "error": "Sem conexão com o servidor."}
	_req_seq += 1
	var id := _req_seq
	data = data.duplicate()
	data["req"] = id
	_pending[id] = null
	send_to_server(type, data)
	var waited := 0.0
	while _pending.get(id) == null and waited < 10.0 and online:
		await get_tree().process_frame
		waited += get_process_delta_time()
	var reply: Variant = _pending.get(id)
	_pending.erase(id)
	if reply == null:
		return {"ok": false, "error": "O servidor não respondeu."}
	return reply


## Nome guardado no aparelho (também mandado ao servidor no próximo login).
func set_local_name(name: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(account_file)
	cfg.set_value("account", "name", NetProtocol.clean_name(name))
	cfg.save(account_file)


# ---------------------------------------------------------------------------
# RPCs (mesmos nos dois lados)
# ---------------------------------------------------------------------------
@rpc("any_peer", "call_remote", "reliable")
func msg(type: String, data: Dictionary) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_server:
		if handler:
			handler.on_message(sender, type, data)
		return
	if sender != 1:
		return
	match type:
		"welcome", "account":
			account = data.get("account", {})
			var profile := get_node_or_null("/root/Profile") as PlayerProfile if auto_profile else null
			if type == "welcome":
				_set_online(true)
				_remember_connection()
			if account.has("profile"):
				_save_collection(account["profile"].get("owned", []),
					[int(account["profile"].get("credits", 0)), int(account["profile"].get("tickets", 0))])
			_cache_account()
			if profile and account.has("profile"):
				profile.from_dict(account["profile"])
				profile.store_equipped_locally()
			account_changed.emit()
		"room":
			room = data.get("room", {})
		"party":
			party = data.get("party", {})
		"error":
			if not data.has("req"):
				last_error = str(data.get("error", ""))
		"skin":
			CarSkin.receive(str(data.get("hash", "")), data.get("data", PackedByteArray()))
		"skin_need":
			# O servidor não tem a imagem da nossa skin: manda (só a que está equipada aqui)
			var h := str(data.get("hash", ""))
			var bytes := CarSkin.net_bytes(h)
			if not bytes.is_empty():
				send_to_server("skin_upload", {"hash": h, "data": bytes})
		"kicked":
			_kicked = true
			_retry = 0.0
			last_error = str(data.get("error", ""))
		"race_start":
			if auto_race:
				_enter_race(data)
		"tournament":
			# Fim de uma corrida do torneio: o placar entre as corridas (ou o resultado final)
			if auto_race:
				_show_tournament(data)
		"tournament_ready":
			var board := get_tree().root.get_node_or_null("TournamentScreen")
			if board:
				board.call("set_ready_count", int(data.get("ready", 0)), int(data.get("needed", 1)))
	if data.has("req") and _pending.has(int(data["req"])):
		_pending[int(data["req"])] = data
	message.emit(type, data)


## Placar do torneio por cima da tela atual (corrida ou menu). Quem terminou a corrida já está com
## a tela única aberta (o HUD a criou, esperando os outros): ela só recebe o placar. Senão a tela
## nasce aqui (quem assistia, ou quem a corrida fechou antes de terminar), já com a corrida por
## baixo para as abas dela.
func _show_tournament(data: Dictionary) -> void:
	var open := get_tree().root.get_node_or_null("TournamentScreen")
	if bool(data.get("cancelled", false)):
		_close_overlays(false)
		return
	if open and open.has_method("set_standings") and open.get("manager") != null and (open.get("data") as Dictionary).is_empty():
		open.call("set_standings", data)
		return
	_close_overlays(false)
	var screen := TOURNAMENT_SCREEN.new()
	screen.name = "TournamentScreen"
	screen.data = data
	screen.my_id = str(account.get("id", ""))
	var scene := get_tree().current_scene
	var manager := scene.get_node_or_null("RaceManager") as RaceManager if scene else null
	if manager:
		screen.manager = manager
		screen.hud = scene.get_node_or_null("RaceHud")
	get_tree().root.add_child(screen)


## Fecha o que fica por cima da cena (placar do torneio; com `podium`, também o pódio): a próxima
## corrida vai carregar, ou chegou um placar novo.
func _close_overlays(podium: bool) -> void:
	for n in get_tree().root.get_children():
		if n.name == "TournamentScreen" or (podium and n is PodiumScreen):
			n.name = "Closing"
			n.queue_free()


## A sala largou: monta a corrida em rede (mesma pista, mesmos carros) e troca de cena.
func _enter_race(data: Dictionary) -> void:
	_close_overlays(true)
	var st: Dictionary = data.get("settings", {})
	RaceSettings.mode = RaceSettings.Mode.RACE
	RaceSettings.laps = int(st.get("laps", 5))
	RaceSettings.time_of_day = int(st.get("time_of_day", 0))
	RaceSettings.biome = int(st.get("biome", 0))
	# Clima: o que o servidor sorteou (a tela de carregamento já mostra)
	RaceSettings.weather = int(st.get("weather", 0))
	RaceSettings.rain = bool(st.get("rain", false))
	RaceSettings.skip_menu = false
	RaceSettings.track = RaceSettings.valid_track(str(st.get("track", "monza")))
	RaceManager.client_setup = data
	var scene := RaceSettings.track_scene(RaceSettings.track)
	var loading := get_node_or_null("/root/Loading") as LoadingScreen
	if loading:
		loading.change_scene(scene)
	else:
		get_tree().change_scene_to_file(scene)


## Comandos do carro (cliente → servidor), contínuos.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func inp(data: PackedFloat32Array) -> void:
	if is_server and handler:
		handler.on_input(multiplayer.get_remote_sender_id(), data)


## Instantâneo de todos os carros (servidor → cliente).
@rpc("authority", "call_remote", "unreliable")
func snap(data: PackedByteArray) -> void:
	race_snapshot.emit(data)


## Estado da prova (posições, voltas, bandeira…), servidor → cliente.
@rpc("authority", "call_remote", "reliable")
func race(data: Dictionary) -> void:
	race_state.emit(data)
