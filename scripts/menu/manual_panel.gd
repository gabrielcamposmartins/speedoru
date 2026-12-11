extends HBoxContainer
## Manual do jogo (botão "?" da página inicial): uma coluna de capítulos à esquerda e o texto do
## capítulo à direita. O capítulo de controles é montado com as teclas e os botões que o jogador
## tem configurados agora (Configurações › Controles).
##
## Os textos falam com o jogador (regras e dicas, sem nomes de arquivo). Ao mudar uma regra do jogo,
## mude aqui também.
##
## Sem class_name: quem usa carrega com preload.

const PAD := preload("res://scripts/ui/pad_hints.gd")
const Behavior := preload("res://scripts/net/behavior.gd")
const Tournament := preload("res://scripts/net/tournament.gd")
const TYRES := preload("res://scripts/menu/manual_tyres.gd")

## Capítulo aberto (fica entre uma abertura e outra do manual).
static var chapter := 0

var _list: VBoxContainer
var _title: Label
var _text: RichTextLabel
var _scroll: ScrollContainer


## [título, texto em BBCode]. O de controles ("") é montado em _controls().
static func chapters() -> Array:
	return [
		["PRIMEIROS PASSOS", """[b]Jogar solo[/b]: corrida contra bots (3 a 20 voltas, com um pit stop obrigatório) ou treino livre, em pistas reais e de fantasia. Você escolhe adversários, dificuldade, largada, classificatória, horário e ambiente.

[b]Multiplayer › Local[/b]: tela dividida, dois jogadores no mesmo computador, cada um com o seu controle ou metade do teclado.

[b]Multiplayer › Online[/b]: salas com amigos, fila de corrida rápida, torneios, ranking, missões do dia e perfil. O servidor oficial já vem escolhido; a engrenagem ao lado dele abre as opções de outro endereço e de hospedar o seu.

[b]Garagem[/b]: o Estúdio (cores, peças, body kits, decalques, aura, efeitos extras, sons, card e engenharia do carro; o que você ainda não tem aparece apagado, e clicar mostra no carro e em qual roleta sai), a Loja (roletas) e o Piloto (capacete e macacão). As abas ficam no topo: L1/R1 trocam a aba, L2/R2 a categoria. Você tem até três carros (Carro 1, 2 e 3): escolha qual usar e dê um nome a cada um na barra CARRO, no topo da garagem.

[b]Créditos[/b]: cada volta completada paga créditos (mais com bots mais difíceis). Com eles você gira as roletas da Loja, que dão peças, decalques, luzes, auras, efeitos extras, buzinas e os ícones e banners do seu card de jogador. Item repetido devolve parte do valor.

[b]Antes de correr[/b]: dê umas voltas no treino livre para conhecer a pista. A linha ideal no asfalto mostra onde frear (tecla %s liga e desliga)."""],
		["CONTROLES", ""],
		["PNEUS", TYRES.TEXT],
		["BATERIA, DRS E VÁCUO", """[b]Bateria[/b]: a barra no painel enche quando você freia (mais ainda em alta velocidade). Segurar o boost (%s) gasta a bateria num empurrão forte do motor elétrico: uma bateria cheia dá uns 4 segundos e meio. Guarde para as retas e para as ultrapassagens. Um aviso sonoro toca quando ela enche.

[b]DRS[/b]: abre a asa traseira (%s) e o carro ganha velocidade de reta, perdendo apoio aerodinâmico. Vale acima de 80 km/h e fecha sozinho ao frear. Conforme a regra da corrida, ele é livre ou só fica disponível a até 1 segundo do carro da frente: nesse caso o painel avisa (com som) quando pode abrir.

[b]Vácuo[/b]: atrás de outro carro, acima de uns 80 km/h, o ar empurra menos e você ganha velocidade. Cole na reta e saia para o lado na hora de passar. Quando você ultrapassa na pista, a torcida vibra e as bordas da tela piscam em verde.

[b]Pedir passagem[/b]: %s pisca a luz dos retrovisores para o carro da frente e toca o som equipado (o pisca, uma buzina ou a Sirene)."""],
		["BOXES E PIT STOP", """[b]Pit stop obrigatório[/b]: nas corridas, quem não para pelo menos uma vez é desclassificado.

[b]Entrada[/b]: siga a pista dos boxes e pare na sua vaga, que tem a borda acesa. A equipe troca os quatro pneus em 2 a 4 segundos. A parada só passa disso quando falta alguma peça no carro, arrancada numa batida: aí são mais 5 segundos para recolocá-la. Peça só amassada é consertada dentro do tempo normal. A placa na frente do carro fica na face vermelha a parada inteira e só vira para a verde na hora em que você é liberado.

[b]Limite de 80 km/h[/b]: na pista dos boxes, passar disso dá +5 s. O limitador (%s) segura o carro em 80 km/h; ligue antes de entrar e desligue ao sair.

[b]Qual pneu[/b]: na pista dos boxes o seletor de pneus abre na parte de baixo da tela. Escolha o composto do próximo jogo: macio (%s), médio (%s), duro (%s) ou chuva (%s). No controle, mova o analógico direito para a direita ou para a esquerda para passar de um cartão a outro enquanto o seletor está aberto; com o mouse, clique no cartão. No grid, antes da largada, o mesmo seletor escolhe o pneu com que você larga.

[b]Chuva[/b]: com o clima no padrão, cada corrida tem 10%% de chance de chuva. Ela pode começar no meio da corrida e parar antes do fim, ou não parar mais. A pista molha e seca aos poucos: de pneu de seco a aderência vai caindo conforme a pista molha, e o pneu de chuva esquenta e se gasta depressa quando ela seca. Quando o tempo vira aparece o aviso (COMEÇOU A CHOVER ou A CHUVA PAROU) e o pneu marcado para o seu próximo pit stop já muda; você pode escolher outro. Com o clima em Chuva, chove da largada ao fim.

[b]Carro quebrado[/b]: %s (com confirmação) leva o carro direto ao box para o conserto. A volta em que você estava recomeça."""],
		["REGRAS E PENALIDADES", """[b]Limites de pista[/b]: sair da pista dá aviso; depois de três avisos, cada saída custa +5 s. Cortar a pista e ganhar tempo: +5 s.

[b]Colisão[/b]: quem causa o acidente leva +5 s ou +10 s (e perde pontos de comportamento nas corridas online).

[b]Largada queimada[/b]: mover o carro antes de as luzes apagarem dá +10 s.

[b]Bandeira amarela e safety car[/b]: entram quando uma batida arranca uma peça de um carro. Primeiro vem o aviso e uma contagem de 3 a 0 no meio da tela; no fim dela o safety car entra. Enquanto durarem, não ultrapasse e não passe o safety car. Se passar alguém, o aviso "DEVOLVA A POSIÇÃO" dá 12 s para devolver; sem devolver, +10 s. Quem bateu vai ao box consertar. Quando o safety car sai, as peças caídas somem da pista.

[b]Dano[/b]: batidas amassam e enfraquecem asas, bico e rodas; uma peça só se solta com uma pancada forte. Asa quebrada tira apoio aerodinâmico; com uma roda quebrada o carro mal anda: volte ao box.

[b]Classificação[/b]: vale quem completou mais voltas e, com as mesmas voltas, o menor tempo somado às penalidades. A volta mais rápida aparece em roxo (e toca um aviso quando é sua).

[b]Votações online[/b]: %s abre ou aprova uma votação para recomeçar ou pausar a corrida."""],
		["MULTIPLAYER E TORNEIOS", """[b]Salas[/b]: entre na fila de corrida rápida ou crie uma sala Custom (com ou sem a guia de linha ideal para todos, nome, senha, pista, voltas, bots, classificatória, horário, ambiente e clima). O anfitrião larga; os outros marcam pronto. Dá para entrar só para assistir. Quem sorteia a chuva é o servidor: chove (ou não) igual para todos.

[b]Torneio[/b]: na sala Custom, o anfitrião troca o modo para TORNEIO e escolhe de %d a %d pistas. Elas são corridas em sequência com os mesmos pilotos (e os mesmos bots). Quem termina a corrida já vê a tela do torneio, com o resultado da corrida, os detalhes em outra aba e o botão PRÓXIMA CORRIDA esperando os outros terminarem. Dali dá para ver o pódio, assistir quem ainda corre ou continuar dirigindo. Quando a corrida acaba para todos, aparece o placar: os pontos de cada um sobem e a ordem se rearruma. A próxima pista larga sozinha depois do intervalo, ou antes, se todos pedirem. "Sair do torneio", no canto, tira você da sala.

[b]Horário, ambiente e clima por pista[/b]: na lista de pistas do torneio, o anfitrião escolhe o horário, o ambiente e o clima de cada uma. Todos na sala veem. O placar entre as corridas mostra como será a próxima pista e avisa se vai chover.

[b]Pneus do torneio[/b]: cada piloto tem um jogo de cada composto de seco por pista do torneio (veja o capítulo PNEUS). O placar, a sala e o contador de cada cartão do seletor de pneus mostram quantos jogos restam.

[b]Pontos por corrida[/b]: %s para os dez primeiros, +%d para a volta mais rápida. Quem abandona não pontua. No fim, os três primeiros jogadores ganham créditos.

[b]Comportamento[/b]: toda conta tem uma pontuação de 0 a %d (começa em %d). Cada colisão em que você é o culpado tira pontos (mais se a vítima é outro jogador, e mais ainda se a batida arranca uma peça dele). Cada corrida completada sem causar colisão devolve %d. A pontuação decide o grid: sem classificatória, as melhores faixas largam na frente; com classificatória, comportamento baixo perde posições.

[b]Card de jogador[/b]: o cartão que aparece na sala, com ícone, banner, título, nível e comportamento. Ícones e banners saem nas roletas; escolha os seus na aba PERFIL do multiplayer ou no Estúdio (categoria Card).

[b]Amigos e grupo[/b]: adicione pelo código da aba AMIGOS; o líder do grupo leva todos para a mesma sala."""],
		["CÂMERAS E TELA", """[b]Câmeras[/b]: %s troca entre perseguição (perto e longe), T-Cam, piloto em primeira pessoa e capô. A câmera escolhida fica salva neste computador: a corrida seguinte já começa nela. %s olha para trás (na primeira pessoa, pelo retrovisor). %s gira a câmera em volta do carro e %s abre o modo espectador, com câmeras de TV.

[b]Painel[/b]: velocidade, marcha, giro, bateria, DRS, câmbio, controle de tração e o estado de cada pneu com a temperatura. No canto, o mapa, a classificação (%s e %s mudam de página) e o dano do carro.

[b]Engenheiro no rádio[/b]: durante a corrida o seu engenheiro fala nos momentos importantes (largada, ultrapassagens, batidas, pneus, bandeirada). O retrato aparece à direita com a legenda em português. Em Configurações › Engenheiro você escolhe, para cada engenheiro, foto, áudio, os dois ou nada, além do idioma da voz e do volume.

[b]Nomes sobre os carros[/b]: online, o nome de outro jogador aparece sobre o carro dele quando vocês estão a menos de 2 segundos um do outro.

[b]Estilo visual[/b]: em Configurações › Gráficos, escolha Realista (metal e verniz refletem a cena) ou Anime (traço de contorno e sombreado chapado).

[b]Configurações[/b]: %s abre controles, tela, gráficos, desempenho e áudio. Todas as teclas e botões podem ser trocados."""],
	]


func _ready() -> void:
	add_theme_constant_override("separation", 18)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(250, 0)
	left.add_theme_constant_override("separation", 6)
	add_child(left)
	_list = left
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	add_child(right)
	_title = Label.new()
	_title.theme_type_variation = "RetroTitle"
	right.add_child(_title)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	right.add_child(_scroll)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.add_theme_font_override("normal_font", Retro.body(500))
	_text.add_theme_font_override("bold_font", Retro.body(700))
	_text.add_theme_font_size_override("normal_font_size", 16)
	_text.add_theme_font_size_override("bold_font_size", 16)
	_text.add_theme_color_override("default_color", Retro.c("text"))
	_text.add_theme_constant_override("line_separation", 4)
	_scroll.add_child(_text)
	PAD.events().changed.connect(_show)
	_build_list()
	_show()


func _build_list() -> void:
	for c in _list.get_children():
		c.queue_free()
	var list := chapters()
	for k in list.size():
		var b := Button.new()
		b.name = "Chapter%d" % k
		b.text = str(list[k][0])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 40)
		b.add_theme_font_override("font", Retro.display(700))
		b.add_theme_font_size_override("font_size", 13)
		if k == chapter:
			b.theme_type_variation = "PrimaryButton"
		b.pressed.connect(open.bind(k))
		# Com o controle, passar o foco pelo capítulo já mostra o texto dele
		b.focus_entered.connect(func() -> void:
			if chapter != k:
				chapter = k
				_show())
		_list.add_child(b)


func open(k: int) -> void:
	chapter = clampi(k, 0, chapters().size() - 1)
	for i in _list.get_child_count():
		var b := _list.get_child(i) as Button
		if b:
			b.theme_type_variation = "PrimaryButton" if i == chapter else ""
	_show()


## Capítulo seguinte ou anterior (L1/R1 do controle).
func step(dir: int) -> void:
	open(posmod(chapter + dir, chapters().size()))
	var b := _list.get_child(chapter) as Button
	if b:
		b.grab_focus()


## Rola o texto (analógico direito do controle).
func scroll_by(pixels: float) -> void:
	_scroll.scroll_vertical += int(pixels)


func _show() -> void:
	var list := chapters()
	chapter = clampi(chapter, 0, list.size() - 1)
	_title.text = str(list[chapter][0])
	var text := _controls() if str(list[chapter][1]) == "" else _fill(chapter, str(list[chapter][1]))
	# Os termos em negrito também ganham a cor de destaque (leem como subtítulos)
	var hl := Retro.c("warn").to_html(false)
	_text.text = text.replace("[b]", "[color=#%s][b]" % hl).replace("[/b]", "[/b][/color]")
	_scroll.scroll_vertical = 0


## Tecla (ou botão, com o controle em uso) de uma ação, em destaque.
static func key(action: String) -> String:
	var settings := Engine.get_main_loop().root.get_node_or_null("Settings") as GameSettings if Engine.get_main_loop() else null
	if settings == null:
		return action
	var ev := settings.get_binding(action, PAD.active)
	if ev == null:
		ev = settings.get_binding(action, not PAD.active)
	return "[color=#%s][b]%s[/b][/color]" % [Retro.c("accent_2").to_html(false), GameSettings.event_label(ev)]


## Preenche as teclas e os números de cada capítulo.
static func _fill(index: int, text: String) -> String:
	match index:
		0:
			return text % [key("toggle_racing_line")]
		3:
			return text % [key("boost"), key("drs"), key("pass_signal")]
		4:
			return text % [key("pit_limiter"), key("pit_soft"), key("pit_medium"), key("pit_hard"), key("pit_wet"), key("go_to_pit")]
		5:
			return text % [key("vote_yes")]
		6:
			return text % [Tournament.MIN_TRACKS, Tournament.MAX_TRACKS, " ".join(Tournament.POINTS.map(func(p: int) -> String: return str(p))),
				Tournament.FASTEST_BONUS, Behavior.MAX, Behavior.START, Behavior.CLEAN_GAIN]
		7:
			return text % [key("camera_next"), key("look_back"), key("camera_orbit"), key("spectator"), key("standings_next"), key("standings_prev"),
				key("open_settings")]
	return text


## Capítulo de controles: cada ação com a tecla e o botão do controle configurados agora.
static func _controls() -> String:
	var settings := Engine.get_main_loop().root.get_node_or_null("Settings") as GameSettings if Engine.get_main_loop() else null
	var out := "Teclas e botões como estão configurados agora. Para trocar: Configurações › Controles.\n"
	if settings == null:
		return out
	var group := ""
	var accent := Retro.c("accent_2").to_html(false)
	out += "[table=3]"
	for a: Array in GameSettings.ACTIONS:
		if str(a[2]) != group:
			group = str(a[2])
			out += "[cell][b][color=#%s]%s[/color][/b][/cell][cell][color=#%s]TECLADO[/color][/cell][cell][color=#%s]CONTROLE[/color][/cell]" % [
				Retro.c("warn").to_html(false), group.to_upper(), Retro.c("muted").to_html(false), Retro.c("muted").to_html(false)]
		var keyboard := settings.get_binding(str(a[0]), false)
		var pad := settings.get_binding(str(a[0]), true)
		out += "[cell]%s    [/cell][cell][color=#%s]%s[/color]    [/cell][cell][color=#%s]%s[/color][/cell]" % [str(a[1]), accent,
			GameSettings.event_label(keyboard) if keyboard else "—", accent, GameSettings.event_label(pad).trim_prefix("Botão ") if pad else "—"]
	out += "[/table]\n\nNos menus com o controle: direcional ou analógico navegam, %s confirma, %s volta, %s e %s trocam de aba e %s é o botão principal da tela (correr, largar). Os quatro lados só movem a seleção: para mexer num controle deslizante (volume, ajustes do carro) ou trocar a pista no carrossel, aperte %s nele, ajuste com os lados e conclua com %s. Na garagem, %s e %s passam as páginas." % [
		PAD.label(JOY_BUTTON_A), PAD.label(JOY_BUTTON_B), PAD.label(JOY_BUTTON_LEFT_SHOULDER), PAD.label(JOY_BUTTON_RIGHT_SHOULDER), PAD.label(JOY_BUTTON_START),
		PAD.label(JOY_BUTTON_A), PAD.label(JOY_BUTTON_B), PAD.label(PAD.LT), PAD.label(PAD.RT)]
	return out
