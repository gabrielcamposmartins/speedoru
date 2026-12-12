# Speedoru

Jogo 3D de Fórmula 1 em estilo anime — **Godot 4.7** (Forward+) + **Blender 5.0**.

## Rodar

Antes de abrir o projeto, compile o código nativo (Rust, pasta `native/`; precisa do
[rustup](https://rustup.rs) — a versão do Rust vem do `native/rust-toolchain.toml` e é instalada
sozinha):

```
cd native
cargo build --release
```

Repita sempre que mudar algo em `native/` (com o editor fechado: no Windows ele segura a DLL). O
editor e os testes usam o build de release (`speedoru_native.gdextension`); o de debug do Rust é
lento demais para a física.

Abra a pasta no Godot 4.7 e aperte F5. A cena principal é `scenes/boot.tscn`, que abre a tela de
carregamento e carrega o menu principal (`scenes/menu/main_menu.tscn`, a garagem) por trás dela.
Jogar solo leva a `scenes/tracks/monza.tscn` (F6 nela também funciona, com o menu de corrida antigo
e sem a tela de carregamento). A área de testes antiga continua em `scenes/test/test_track.tscn`.

### Menu principal (garagem)

`scripts/menu/main_menu.gd` monta a garagem da equipe (piso brilhante, o carro numa plataforma baixa
com a luz saindo por baixo, bancada de ferramentas, portas numeradas, mezanino) e o carro do jogador com o que está
equipado. A câmera fica a nordeste do carro (frente-direita), orbita devagar e não sai da sala; arrastar
com o mouse gira, a roda aproxima (só com o mouse fora dos painéis: sobre a interface a roda é dela).
O carro fica à direita; à esquerda, os botões grandes
(`scripts/menu/menu_ui.gd`):

- **Jogar solo:** pista (abas **Reais**: Monza, Mônaco, Suzuka ou Las Vegas; **Fantasia**: Sky
  Aerobase, Atlantis Abyss, Rainbow Raceway ou Circuito Vale Real), modo, voltas, adversários, dificuldade, largada, horário
  e ambiente → Correr. A pista se escolhe num **carrossel** (`scripts/menu/track_carousel.gd`, o
  mesmo dos ajustes da sala multiplayer): o traçado de cada pista (linha central do CSV, norte para
  cima) num anel que gira ao trocar; a da frente fica grande, com nome, extensão, largada (sentido da
  corrida) e um ponto de luz dando a volta. Setas, clique nas de trás ou ←/→ com o foco; na sala, só
  o anfitrião gira (e o carrossel refeito a cada atualização continua o giro do anterior). Acima
  dele, abas das categorias (`RaceSettings.CATEGORIES`: Reais e Fantasia): o anel só tem as pistas
  da aba e, ao voltar a uma aba, volta na última pista escolhida nela (na sala, só o anfitrião vê as
  abas). Na corrida o horário/ambiente ficam como escolhidos (N/B só no treino livre) e
  o carro não muda: a garagem do Tab só existe no treino livre (e pausa o jogo enquanto aberta).
- **Multiplayer:** o botão abre ao lado uma seção com **LOCAL** e **ONLINE** (→ entra nela, ← ou B
  volta). O **SAIR** do início tem metade do tamanho dos outros botões e é vermelho escuro.
- **Multiplayer › Local (tela dividida):** dois jogadores neste computador, cada um numa metade da
  tela (veja [Tela dividida](#tela-dividida-multiplayer-local)).
- **Perfil:** o **card do jogador** (ícone, banner, nome, título e nível; no menu principal é a
  versão espelhada: ícone à direita, texto alinhado à direita e o banner virado de lado,
  `PlayerCard.icon_right` + `CardArt.banner(..., mirror)`; na sala fica a versão normal, com o ícone à
  esquerda; na garagem minimizado, só o ícone: `icon_only`; a aba CARD mostra as duas prévias) fica no canto de cima à direita
  do menu e leva ao menu de perfil (no controle, Select/Share no início); os **créditos** ficam no canto
  de baixo à direita em todas as telas. O menu de perfil (`scripts/menu/profile_panel.gd`, que estende o
  `MultiplayerPanel` para usar as mesmas peças) tem as abas **PERFIL**, **CARD**, **RANKING** e
  **MISSÕES** (LB/RB), que antes eram do multiplayer e da garagem. Funciona como a garagem: vale o que a
  conta tem no servidor. Conectado, cada aba pede os dados e guarda uma cópia no arquivo da conta, por
  servidor (`Net.cache_set` / `cached`; a conta a cada mudança, `Net._cache_account`); offline mostra a
  cópia da última conexão, com o aviso e a hora, ou pede para conectar uma vez. O CARD é a lista da
  garagem só com a categoria Card (`StudioPanel.only_category`) e a prévia do card ao lado; o ícone e o
  banner ficam no aparelho, como o carro, e o servidor confere a coleção ao conectar. Nome e título são
  da conta e só mudam conectado (o título também pela lista do Card). O perfil de um amigo (lista de
  amigos) abre no mesmo menu; o Voltar leva à tela de onde o perfil foi aberto.
- **Multiplayer › Online:** salas, amigos, grupo e a aba **Servidor**. O servidor
  oficial (`NetProtocol.DEFAULT_HOST`, `play.speedoru.padoru.org`) é o padrão: um cartão com o
  endereço, o estado dele (online e o ping, conectando, sem resposta) e CONECTAR. Ligado em outro
  endereço (ou em nenhum), o estado vem de uma sonda (`scripts/net/server_probe.gd`: resolve o
  nome, abre uma conexão ENet própria e fecha na hora; no máximo uma a cada 20 s; nunca nos testes
  sem janela nem com `--offline`). A **engrenagem** do cartão abre as opções de antes: digitar
  outro endereço (IPv4/IPv6), servidores salvos com nome, últimas conexões e **hospedar** um servidor no próprio PC (veja [Multiplayer](#multiplayer-servidor-dedicado--turso)); convites e avisos aparecem em qualquer tela do menu.
  **Servidor que acabou de ligar:** sem servidor, o jogo tenta de novo a cada 3 s (`Net.RETRY_OFFLINE`;
  2 s depois de uma queda) e cada tentativa desiste em 3 a 6 s sem resposta (`CONNECT_TIMEOUT_*`;
  antes eram até 30 s e mais 15 s de espera). O nome do servidor é resolvido de novo a cada tentativa,
  fora do quadro (`IP.clear_cache` + `resolve_hostname_queue_item`): a VM oficial muda de IP a cada
  vez que liga, e o Godot guardava o endereço velho até o jogo fechar, então o jogo aberto não achava
  o servidor religado. A sonda também resolve de novo (`tests/net_reconnect_test.gd`).
- **Sala do multiplayer em vitrine:** ao entrar numa sala, a tela mostra os pilotos e os carros deles na
  garagem. Com **até quatro pilotos**, os carros ficam lado a lado, cada um na sua plataforma iluminada,
  de frente para a câmera e com a parede do logo ao fundo; em cima de cada carro, o cartão do piloto
  (ícone, nome, nível e comportamento; a coroa marca o anfitrião) e, embaixo, o estado (PRONTO ou
  AGUARDANDO...). Com **mais de quatro**, à esquerda fica a lista dos pilotos (coroa, ícone, nome, nível,
  comportamento, pronto; os observadores no fim e as vagas livres) e, à direita, o cartão e o carro do
  piloto escolhido na lista. Em cima, o nome da sala, o modo, a pista, a categoria, as voltas e
  quantos pilotos há; embaixo, CONFIGURAÇÕES DA SALA (a tela de duas colunas com a pista, os ajustes,
  a classificatória, a senha e as outras abas; VER A SALA volta), Sair da sala, SÓ ASSISTIR, CONVIDAR
  (amigos online), PRONTO e, para o anfitrião, INICIAR CORRIDA. O servidor manda o visual do carro de
  cada membro na mensagem da sala (`car`, as chaves de `PlayerProfile.LOOK_KEYS`, sem a engenharia);
  contra um servidor que ainda não manda, os outros aparecem com o carro padrão. Código:
  `MultiplayerPanel._build_room_stage` (a tela), `MainMenu.show_lobby` (os carros na garagem) e
  `MenuUI.set_stage` (o painel some).
  **Fora da vitrine** (tela inicial, Jogar solo, as outras abas do multiplayer…), enquanto o jogador
  está numa sala, a garagem continua mostrando os carros da sala, deslocados para a direita da tela
  (`MainMenu.lobby_shift` = `LOBBY_SIDE_SHIFT`, com a lente um pouco mais aberta), com o nome de cada
  piloto em cima (`MenuUI.show_room_cars`, `_room_tags`); só na **garagem** ou **fora de sala** fica o
  carro do jogador (`MenuUI.refresh_room_cars`). Cada piloto fica na vaga em que entrou
  (`show_lobby(mode, looks, ids)` devolve a vaga de cada um; os cartões da vitrine levam o número da
  vaga), e quem **entra ou sai** ganha um feixe de luz na vaga (verde entrando, vermelho saindo;
  `MainMenu._beam`, um cilindro com shader aditivo e uma luz que pisca; o carro aparece ou some no auge
  dele) e um aviso embaixo ("Léo entrou na sala"; `MenuUI._announce_members`).
  Enquanto a sala aparece, o carro do jogador fica escondido no meio da garagem e **sem colisão**; o
  perfil que chega do servidor (que pede para o carro assentar de novo) não o solta mais ali (ele
  atravessava o chão e voltava afundado na garagem): o pedido fica guardado e o carro cai de
  `CAR_DROP_Y` e assenta quando a garagem volta a mostrá-lo (`MainMenu._resettle_car`, `_leave_row`;
  `tests/room_garage_floor_test.gd`).
- **Garagem:** as **abas principais** são as categorias do Estúdio e, no fim, o Piloto: botões do tema
  (o mesmo visual dos botões principais) com o ícone de cada uma, centralizados no topo da tela
  (`MenuUI._garage_tabs`, `IconTab.big`; LB/RB passam por elas, do Estúdio ao Piloto e de volta). As
  **sub-abas** ficam embaixo (as seções do Piloto; LT/RT, que em Peças trocam o tipo de peça). A antiga
  Loja virou a tela **TICKETS** do menu principal (botão dourado; as duas roletas, cada uma no meio da sua
  metade da tela e no meio da altura, sem texto em cima; `MenuUI._build_tickets`). Nos menus o **analógico direito** sempre
  gira o carro (`MainMenu._pad_orbit(delta, true)`); o texto que ficava pintado no chão da garagem saiu.
  A lista começa um pouco abaixo das abas e, **de 3 em 3 abas principais, a garagem espelha**: a lista
  vai para a direita e os créditos e a cruz dos botões do controle para a esquerda, com o carro e o
  degradê junto; a linha em seleção passa a crescer para a esquerda e cada linha fica espelhada (a prévia
  à esquerda, o nome alinhado à direita) (`MenuUI._apply_garage_side`, `GARAGE_SIDE_EVERY`,
  `StudioPanel.list_mirror`). Na troca de lado os itens atravessam a tela, do primeiro ao último, um depois
  do outro (`MenuUI._slide_list`, `SIDE_SLIDE_TIME` / `SIDE_SLIDE_STEP`). Depois de **ver o carro** (Y) o foco do controle volta
  ao item em que estava. **Dicas do controle:** a cruz da garagem some e volta junto com os desenhos
  dos botões (antes, mexendo o mouse, os botões sumiam e os textos ficavam; voltando ao controle elas
  demoravam: `GameSettings._input` atualiza `Retro.using_pad` antes das dicas). A **cruz (A, B, X, Y)**
  aparece em todas as telas do menu com o controle em uso: `MenuUI.set_hints` manda A, B, X e Y para ela
  (os sem função ficam apagados) e o resto para a linha do rodapé; embaixo à direita, acima dos créditos
  (à esquerda na garagem espelhada); nas telas largas (a sala, o manual) uma versão baixa no canto; as
  Configurações têm a delas e, abertas, escondem a da tela de trás (`PadCluster.push_overlay`); as janelas de
  confirmação e de informação e as **Configurações** também mostram as dicas. Nas Configurações o foco do
  controle entra nelas ao abrir e não escapa para o menu de trás (volta ao fechar). Pausar (abrir as
  Configurações) com o carro da garagem ainda assentando na plataforma prende o carro até despausar:
  antes as rodas podiam voltar com a transformação inválida (`MainMenu._notification`).
  (Antes desta rodada as abas principais eram Estúdio, Loja e Piloto, fora do painel; o Voltar fica pequeno no canto de cima à esquerda; o logo some e os créditos vão para o canto
  de baixo à direita (`MenuUI._build_garage`, `_place_wallet`). As três cores do carro ficam em
  **Pinturas**, em três quadradinhos no canto de cima à direita da lista (`StudioPanel.color_square`:
  abre o seletor de qualquer cor, com as sugestões como amostras); na aba Piloto, o capacete e o
  macacão têm o quadradinho da cor deles no mesmo lugar. A lista **não tem fundo**: as linhas flutuam,
  cada uma com o seu fundo escuro; a linha em seleção cresce um pouco e vai para a direita
  (`OptionTile.ROW_GROW` / `ROW_SHIFT`, com a margem `LIST_MARGIN`). A **prévia** de cada linha fica à
  direita, na altura toda, com um degradê para escuro na ponta esquerda (`PREVIEW_W`, `PREVIEW_FADE`).
  As linhas do Piloto mostram o **próprio piloto em 3D** nas cores do jogador com a opção trocada (a
  cabeça para os capacetes, o tronco para os macacões, o busto para quem pilota;
  `scripts/economy/pilot_thumbs.gd`, desenhado numa SubViewport e guardado em cache; sem placa de vídeo,
  o desenho antigo). Os saves de carro ficam no meio da parte de baixo da tela; o nome só abre no lápis.
  As linhas têm os cantos de cima à esquerda e de baixo à direita **chanfrados** (`OptionTile._shape`,
  e as prévias recortadas nessa forma; as linhas da engenharia ganharam o mesmo fundo, num
  `StyleBoxFlat` com `corner_detail` 1), um toque suave de sino ao passar o mouse (`UiSounds.hover`, no
  máximo um a cada 45 ms) e a lista rola sem barra (roda do mouse e foco). Ao lado das sub-abas ficam
  as dicas de L2/R2 (com o controle em uso). No controle, **X** leva aos quadradinhos de cor da
  categoria, e ↑ do primeiro item / ↓ das sub-abas também passam por eles; o seletor aberto recebe o
  foco e B/Esc fecha. A **Cor das rodas** tem a cor no quadradinho e, na lista, o acabamento das rodas
  (que saiu de Acabamento); os **Efeitos extras** (e a aura Raios no chão) têm a cor do efeito num
  quadradinho que abre uma janelinha com as opções dele (`StudioPanel.option_square`). Em **Peças** o tipo
  de peça é um seletor (filtro, `PartFilter`) no lugar das sub-abas; os **Esquemas** mostram só o padrão
  das cores, sem a forma do carro (`CarLivery.scheme_pattern`); as linhas da **Engenharia** têm a largura
  das outras; os nomes das opções vão em negrito e um pouco maiores; e, menos na Skin (que precisa das
  instruções), a lista não tem mais a nota de instrução/informação no topo. Na **Engenharia** cada grupo
  (Aerodinâmica, Freios, Pneus…) é um item que abre e fecha (seta à direita; os ajustes aparecem embaixo,
  recuados, e só abertos dá para mexer; `StudioPanel.open_groups`, a Aerodinâmica começa aberta). Na
  **Skin** as instruções ficam no "?" do canto, que abre uma janela (`MenuUI.show_info`, `SKIN_HELP`). Em
  **Pinturas** o campo do nome só aparece depois de "Salvar a atual" (com Salvar e Cancelar). Os
  esquemas têm o dobro de resolução e os ícones de aura, efeitos, sons e boost ocupam a prévia inteira,
  sem a faixa de raridade embaixo. O botão "?" virou `scripts/ui/help_button.gd` (o do manual e o da Skin).
  **Controle na garagem:** escolher um item não volta a lista para o topo (a rolagem e o foco ficam onde
  estavam); o marcador de seleção (`FocusHint`) segue a linha crescida e deslocada (`OptionTile.focus_rect`);
  passar o mouse toca o mesmo som da seleção do controle (`UiSounds.tyre_move`); A num quadradinho de cor
  abre uma paleta para o controle (sugestões, matizes, tons e cinzas; passar por uma cor já mostra no
  carro, A escolhe, B volta à de antes; `StudioPanel.pad_palette`); e os quatro botões ficam em cruz no
  canto de baixo à direita, acima dos créditos, com o que fazem (A selecionar, B voltar, Y ver o carro,
  X abrir info: o cartão do tooltip do item em foco; `MenuUI.PadCluster`, `_toggle_pad_tip`). A lista tem
  margem em volta para as bordas e a linha deslocada não serem cortadas. Na **Loja** as duas roletas
  ficam soltas, cada uma no meio da sua metade da tela (`ShopPanel.split`), com o carro no meio.
- **Menu principal:** o TUTORIAL é o último item da lista (antes do SAIR); entrar no tutorial e sair do
  jogo pedem confirmação ("Quer mesmo entrar no tutorial?", "Quer mesmo sair do jogo?", com o foco no
  "Não" no Sair; `MenuUI.confirm`, B/Esc ou clicar fora fecham). Embaixo fica o painel à esquerda
  e o carro à direita: no Estúdio e no Piloto uma **lista com rolagem vertical** (uma linha por opção,
  `StudioPanel.list_mode` / `OptionTile.row`); a Loja continua com o painel largo e as páginas. A
  **Galeria virou parte do Estúdio**: cada categoria lista tudo o que existe, o que a conta tem ativo e
  o que falta **desativado** (apagado, selo FALTA); clicar no que falta mostra no carro, sem equipar, e
  embaixo da lista ficam a raridade e o botão da roleta onde ele cai (`_pick_locked`, `_show_footer`).
  Body kits viraram uma categoria do Estúdio (o Card, que também veio da Galeria, foi para o menu de
  perfil). Cada linha tem o **nome
  na cor da raridade**; o que se vê no próprio carro (pinturas, cores, esquemas, acabamentos, peças,
  kits) leva só um **retângulo pequeno** no começo da linha (as cores, o esquema, a raridade), e o resto
  (aura, efeitos, sons, boost, neon, decalques, card) leva a arte pequena à direita. A linha com o
  mouse ou o foco ganha um destaque que desliza da esquerda (e sai da anterior: `OptionTile.hl`) e a
  lista de outra categoria entra em cascata (`intro`). **Equipar algo no carro** toca a parafusadeira
  do pit stop (`UiSounds.drill`, o mesmo `wheel_gun.wav`; só quando o carro muda por um clique do
  jogador: a engenharia, o card e o piloto não contam). As cores do **capacete** e do **macacão** ficam
  só na aba Piloto (também em lista, com a miniatura no começo da linha). O painel da garagem durante a
  corrida continua como era (abas de ícone e grade). **Saves de carro:** cada jogador tem até três
  carros (Carro 1, Carro 2, Carro 3, cada um com o nome que quiser); a barra CARRO no topo da garagem
  mostra os três, o equipado marcado, e o campo do nome dele. O carro ativo é o próprio equipamento
  (vai para o servidor e para a corrida); trocar guarda o atual no save dele e equipa o outro (um
  carro nunca usado começa como cópia do atual), com tudo o que é do carro — cores, pintura, peças,
  decalques, skin, luzes, aura, efeito, som e engenharia (`PlayerProfile.CAR_KEYS`, `select_car`,
  `set_car_name`); o piloto e o card não mudam. Os saves ficam no aparelho, ao lado do perfil
  (`profile_cars.cfg`), e valem offline e online. **Dois cliques fora dos painéis** (ou **Y / Triângulo** no controle)
  recolhem a interface inteira para inspecionar o carro (`MenuUI.set_inspect`): o carro vem para o
  meio da tela, o mouse continua girando e aproximando a câmera (mais perto do que com os painéis)
  e, no controle, os analógicos giram e os gatilhos aproximam (`MainMenu._pad_orbit`); dois cliques,
  Esc, Y ou B trazem a interface de volta. O cenário é a garagem da equipe, fechada:
  - ao fundo, o painel claro com o logo SPEEDORU, quadriculado e faixas coloridas; embaixo, a bancada
    de gaveteiros com luz no rodapé, painel de ferramentas, prateleira de capacetes, notebook, o
    quadro de atributos (SPEED, DOWNFORCE, HANDLING, DURABILITY), carrinho vermelho e rack de pneus;
    pilar com faixa de luz e, no canto, porta, extintor e o banner "DRIVE / HAVE FUN";
  - à direita, as portas de enrolar "01" e "02" entre pilares com faixa de luz e, em cima, o mezanino
    de parede clara: porta de vidro do escritório (aceso lá dentro), quadro grande, estante com
    troféus, capacete, caixas e livros, sofá com mesinha e tapete, plantas, guarda-corpo de vidro e
    pendentes;
  - teto escuro com luminárias hexagonais e pendentes iluminando a parede do logo; piso de
    porcelanato brilhante; o carro numa plataforma escura baixa com a luz saindo por baixo da borda e
    espalhando no piso; "DRIVE FAST / HAVE FUN / EVERYDAY" pintado no chão; gaveteiro com capacete,
    pneus e uma planta em primeiro plano (no canto de baixo da câmera do menu).
  - Os destaques (logo, faixas, LEDs, plataforma, quadro de atributos) usam as cores da paleta da
    interface (`Retro.c("accent")`, `accent_2`, `accent_3`) e a garagem se refaz quando ela muda;
    a iluminação geral continua branca e quente.

  Pisos e paredes usam várias texturas procedurais por material (cor com manchas, sujeira ou
  rejunte/emendas multiplicados, normal map e rugosidade variando), em mapeamento triplanar. Sem
  névoa nenhuma: o ambiente da garagem desliga a névoa comum e a volumétrica e fica de fora da opção
  "Neblina volumétrica" das Configurações (meta `no_fog`), então o fundo fica nítido.
- **Configurações** e **Sair**.

"Menu principal" na pausa ou no resultado da corrida volta para cá.

### Tela de carregamento

Autoload `Loading` (`scripts/ui/loading_screen.gd`): arte `assets/ui/speedoru.png` em tela cheia
(enquadrada pelo topo, com zoom lento), barra inclinada em degradê azul → roxo → rosa com
porcentagem, nome da etapa e uma dica. Aparece sempre que algo carrega:

* **Abrir/reiniciar o circuito** (`Loading.change_scene(path)`): 0–25 % é o arquivo da cena
  (carregado numa thread), 25–95 % é a geração da pista em etapas (asfalto, barreiras, boxes,
  arquibancadas, terreno, árvores, folhagem, pinheiros, cenário, grama), com a árvore pausada até o
  chão existir. O `RaceTrack` só gera em etapas quando a tela está aberta; no editor e nos testes
  continua gerando tudo de uma vez.
* **Montar a corrida** (ao apertar INICIAR): linha ideal e um passo por carro colocado no grid.
* O splash do Godot usa `assets/ui/speedoru_splash.png` (o mesmo recorte 16:9), então a troca do
  splash para a tela de carregamento não dá pulo.

Para mostrar em outro carregamento: `LoadingScreen.start("Texto")`,
`LoadingScreen.report_progress(0.5, "Etapa")` e `LoadingScreen.done()`.

| Ação | Teclado | Controle |
|---|---|---|
| Acelerar | W / ↑ | RT |
| Frear | Espaço | LT |
| Esterçar | A / D | analógico esquerdo |
| Ré no automático (com o carro parado; acelerar volta para a 1ª) | S / ↓ | B |
| DRS (acima de 80 km/h) | Shift | A |
| Boost da bateria (segurar) | Alt esquerdo | D-pad → |
| Marchas (manual: R ↔ N ↔ 1 ↔ 2 …; a ré só engata parado e anda com o acelerador; S não faz nada) | Q / E | LB / RB |
| Câmbio automático/manual (a escolha fica salva neste computador junto com a câmera e vale nas próximas corridas) | G | X |
| Controle de tração liga/desliga | T | — |
| Balanço de freio (dianteira +/−) | ] / [ | D-pad ↑ / ↓ |
| Trocar câmera (a escolhida fica salva neste computador e vale nas próximas corridas) | C | Y |
| Olhar para trás (segurar) | V | R3 |
| Câmera em órbita (liga/desliga) | O (arrastar mouse = girar, roda = zoom) | L3 + analógico direito |
| Recolocar o carro | R | — |
| Reparar o carro | F (ou botão na garagem) | — |
| Música liga/desliga | M (volume e faixa em Configurações → Áudio) | — |
| Horário (dia → entardecer → noite) | N (ou garagem) | — |
| Pausa (reiniciar / menu / configurações) | Esc | — |
| Configurações (dentro e fora da corrida) | F10 | — |
| Linha ideal (desligada → frenagens e curvas → completa) | L | — |
| Limitador de velocidade (80 km/h: boxes e bandeira amarela) | P | D-pad ← |
| Voltar aos boxes (popup de confirmação; apertar de novo confirma): teletransporte para o box, a volta em andamento recomeça e há um pit stop, com conserto se houver dano | K | Back |
| Pedir passagem (pisca 4× a luz âmbar dos retrovisores e toca o som equipado: o pisca, uma buzina ou a Sirene) | X | Share |
| Menus: navegar / confirmar / voltar | setas · Enter · Esc | D-pad ou analógico · A · B |
| Menus: abas da garagem e das configurações | — | LB / RB |
| Pausa (na pista; a garagem abre pela pausa) | Esc | Start |
| Páginas da classificação | PgUp / PgDn | — |
| Pneu (no grid, o da largada; nos boxes, o do próximo pit stop) | 1 macio · 2 médio · 3 duro · 4 chuva (ou clique no cartão) | Analógico direito ◄ ► (para a direita, o próximo cartão; para a esquerda, o anterior; enquanto o seletor está aberto) |
| Mostrar/esconder ajuda | H | — |
| Ambiente (verão → outono → sakura → fantasia) | B (ou garagem) | — |
| Garagem (peças e pintura) | Tab | Start |
| Votar sim na votação aberta (online: pausa, voltar, recomeçar) | Y | — |
| Botão de contexto do controle: com votação aberta (ou a corrida pausada) abre a votação — **A** aceita, **B** recusa; sem votação e com o carro quebrado, leva direto ao box, sem perguntar | — | Touchpad |
| Modo espectador (veja abaixo) | F6 (ou botão na pausa) | — |

## Instalar (Windows)

Baixe o instalador da [última release](https://github.com/gabrielcamposmartins/speedoru/releases/latest)
— o link fixo `https://github.com/gabrielcamposmartins/speedoru/releases/latest/download/Speedoru-setup.exe`
sempre aponta para a versão mais nova. Ele instala só para o usuário atual, sem pedir
administrador, em `%LOCALAPPDATA%\Programs\Speedoru` (atalho no menu Iniciar e, se marcado, na
área de trabalho). Para atualizar, instale a versão nova por cima. Perfil, configurações e conta
ficam em `%APPDATA%\Godot\app_userdata\Speedoru` e continuam depois de atualizar ou desinstalar. Até a
0.4 o projeto se chamava F1 Gatcha e a pasta era `...\app_userdata\F1 Gatcha`: na primeira vez que o
Speedoru abre, o autoload `UserDataMigration` (o primeiro da lista) copia tudo de lá — perfil,
configurações, interface, a conta do multiplayer e os SVGs — se a pasta nova ainda estiver vazia
(a antiga fica como está). O ícone (uma roda de F1: pneu com a faixa amarela, raios ciano, pinça
vermelha) sai de `python tools/make_icon.py` (`assets/ui/speedoru_icon.png` e `.ico`) e vai na janela,
no `.exe` (export com `modify_resources`), no instalador e nos atalhos do menu Iniciar e da área de
trabalho.

O instalador não é assinado com certificado de código, então o SmartScreen avisa na primeira vez:
*Mais informações* → *Executar assim mesmo*. Cada release publica o `SHA256SUMS.txt`
(`Get-FileHash .\Speedoru-setup.exe -Algorithm SHA256` no PowerShell para conferir).

**Atualização automática:** ao abrir, o jogo instalado consulta a última release no GitHub; se
houver versão mais nova, baixa o `Speedoru-setup.exe`, confere o SHA-256 com o `SHA256SUMS.txt`
da release, roda o instalador em silêncio (`/VERYSILENT`, sem janela nem administrador) e fecha;
o instalador termina e abre o jogo de novo. Um aviso no canto mostra o progresso; sem internet ou
sem release, o jogo abre normalmente. Se o download terminar no meio de uma corrida, a instalação
espera a volta ao menu. Desliga em **Configurações → Jogo → Atualizar o jogo sozinho ao abrir**
(`scripts/update/auto_updater.gd`; não roda no editor, no servidor dedicado nem com `--no-update`).
Quem está na 0.1.0 precisa instalar a 0.2.0 na mão uma vez (a 0.1.0 não tinha o atualizador).

A pasta do jogo tem também o `Speedoru.console.exe` (o mesmo jogo, com console), que roda o
servidor dedicado: `Speedoru.console.exe --headless -- --server --db-url=... --db-token=...`
(veja [Multiplayer](#multiplayer-servidor-dedicado--turso)).

## Publicar uma versão

A publicação é automática: **criar uma tag `vX.Y.Z` na main** dispara a action
(`.github/workflows/release.yml`), que baixa o Godot 4.7 e os templates de exportação de Windows
(em cache entre execuções), importa o projeto, roda os testes rápidos (`compile_check`, economia,
configurações, câmbio, menus pelo controle), exporta o jogo (preset "Windows Desktop" de
`export_presets.cfg`: um `Speedoru.exe` com o pacote embutido + `Speedoru.console.exe`), monta o
instalador com o Inno Setup (`installer/speedoru.iss`) e cria a release com
`Speedoru-X.Y.Z-setup.exe`, a cópia `Speedoru-setup.exe` (o link fixo) e o `SHA256SUMS.txt`.

```bash
# troque config/version no project.godot (Projeto → Configurações → Aplicação → Versão)
git commit -am "Versão 0.2.0" && git push origin main
git tag v0.2.0 && git push origin v0.2.0
```

A action confere se a tag aponta para um commit da **main** e se a versão do `project.godot` bate
com a tag. Ela também roda à mão em *Actions → Release → Run workflow* (escolhendo a tag), útil
para repetir uma publicação que falhou.

**Exportar na mão** (com os templates do Godot 4.7 instalados no editor):

```bash
mkdir -p build/windows
godot --headless --path . --export-release "Windows Desktop" build/windows/Speedoru.exe
iscc /DAppVersion=0.2.0 installer\speedoru.iss     # gera build/installer/Speedoru-0.2.0-setup.exe
```

## O carro (escala real)

Gerado proceduralmente por `blender/build_f1_car.py` (regulamento 2022–2025, aproximado):
5,6 m de comprimento · 1,98 m de largura · entre-eixos de 3,6 m · rodas de 720 mm (aro de 18") ·
pneus de 305/405 mm · 1.100 kg (os 880 kg da cena mais 25%, `F1Car.MASS`, postos no `_ready`: bem acima do
mínimo real, para o carro ter peso — assenta mais, demora mais para ganhar e perder velocidade e as batidas
pesam). A suspensão do `VehicleBody3D` é proporcional à massa (mesma altura do chão e mesma frequência); motor,
freios e aerodinâmica não mudaram, então a relação peso/potência piorou 25% e a downforce pesa menos nas curvas
rápidas. Os limiares de impulso medidos com 880 kg (dano em `CarDamage`, penalidade por batida entre carros)
são corrigidos por `F1Car.MASS_SCALE`, e o perfil de velocidade dos bots (`RacingLine`) foi refeito com as
medidas do carro novo. No `drive_test` (antes → depois): 0–100 km/h 2,52 → 2,62 s, 0–200 5,0 → 5,4 s, 0–300
10,6 → 12,4 s; freada de 330 km/h até parar 122 → 136 m; curva a 120 km/h 2,14 → 1,99 g e a 220 km/h 3,07 →
2,69 g. A volta lançada do bot difícil ficou 4% a 6% mais lenta (Monza 1:32,9 → 1:36,7; Mônaco, a mais
afetada, 1:34,3 → 1:43,4).

Cada peça é um `.glb` separado em `assets/car/parts/<slot>/<variante>.glb`:

| Slot | Variantes |
|---|---|
| `chassis` (monocoque com cockpit) | standard |
| `nose` (nos kits: com os braços dianteiros) | standard; kits: pointed (Vega), hammer (Sirius), duckbill (Altair), drill (Spica), tusks (Antares), dragon_snout (Capella), shark (Rigel), polaris (Polaris); fora dos kits: lance (Estelar, exclusivo) |
| `front_wing` (nos kits: divisor baixo, pontões e placas até o bico, sem planos de Fórmula 1) | standard (4 elementos); kits: gull (Vega), biplane (Sirius), bat (Altair), ring (Spica), scales (Antares), delta (Capella), lowdf (Rigel), polaris (Polaris) |
| `rear_wing` (+ beam wing, `DRSFlap` animado) | standard; kits: lowdf (Vega), dragon (Sirius), omega (Altair), highdf (Spica), twin (Antares), blade (Capella), phoenix (Rigel), butterfly (Polaris); fora dos kits: royal (Estelar, exclusivo) |
| `sidepods` (nos kits: discretos — um ombro na linha de cintura sobre um rebaixo escuro, mais curtos e estreitos que o padrão) | downwash; kits: gills (Vega), bulge (Sirius), slim (Altair), periscope (Spica), jet (Antares), vents (Capella), scales (Rigel), polaris (Polaris) |
| `engine_cover` (T-cam, estrutura de impacto, luz de chuva; nos kits: espinha, ancas e braços traseiros) | standard; kits: twin_airbox (Vega), sharkfin (Sirius), spine (Altair), twing (Spica), antares (Antares), exhaust (Capella), scales (Rigel), horns (Polaris) |
| `floor` (assoalho, difusor, prancha) | standard |
| `halo` | standard; kits (todos cockpit fechado de vidro): winged (Vega), crown (Sirius), ribbed (Altair), horned (Spica), antares (Antares), capella (Capella), rigel (Rigel), polaris (Polaris); fora dos kits: airfoil (Aeroscreen) |
| `mirrors` (`MirrorGlassL/R` no mesmo lugar em todas) | standard, bullet (Cápsula: carcaça longa em gota sobre uma lâmina), eye (Câmera: caixa facetada com colar e LED), fin (Aleta: o espelho no alto de um leme varrido), spiked (Delta: ponta de flecha com asinha), winglet (Asa: o espelho no meio de uma asa com plaquinha) |
| `fender_front`, `fender_rear` (coberturas das rodas dianteiras e traseiras, escolhidas à parte) | none (o padrão: sem cobertura, não tem `.glb`); kits: petals (Vega), sirius (Sirius), shell (Altair), drop (Spica), ribbon (Antares), wave (Capella), rigel (Rigel), polaris (Polaris) |
| `suspension_front`, `suspension_rear` | standard |
| `cockpit` (`SteeringWheel` animado, encostos) | standard |
| `driver` (piloto: veja **Pilotos** abaixo; feito por `blender/build_racers.py`) | racer_guy, racer_girl |
| `tyre` (`_front` / `_rear`) | slick |
| `rim` (`_front` / `_rear`) | covered, spoked (Raios de luz: dez raios finos com filete aceso), turbine (Turbina: doze pás curvas em volta de um cone), star (Estrela: cinco raios em cunha), mesh (Hexa: calota com seis janelas hexagonais), yspoke (Tri-lâmina: três pás largas), disc (Disco aero: calota lisa abaulada com anel de luz), shuriken (Shuriken: quatro lâminas curvas e o miolo aceso) |

**Peças ganháveis: oito kits de supercarro futurista.** A primeira variante de cada lugar é o
carro base, um Fórmula 1 (não muda). As outras formam oito **kits**, cada um desenhado a partir
de um carro de referência (os carros dos pilotos do anime de corrida HIGHSPEED Étoile); os kits
têm nomes de estrelas, cada lugar do carro tem uma variante de cada kit (com o nome do kit e na
mesma ordem) e montar as oito peças de um kit dá o carro inteiro:

| Kit | Carro de referência | O que marca |
|---|---|---|
| Vega | Rin | origami: cunhas e quinas, pontões em escudo, um plano de asa largo sobre dois pilares |
| Sirius | Kanata | paredes laterais com lâminas empilhadas e LED, cúpulas nas rodas de trás, duas asas em V |
| Altair | Towa | tudo redondo: pontões em bulbo, conchas nas rodas, duas asas curvas como orelhas |
| Spica | Sophia | art nouveau: para-lamas em gota, arcos, asa larga com placas esculpidas e barra de luz |
| Antares | Youran | fitas que se cruzam, cápsula com moldura, braços em X, duas asas em braços altos |
| Capella | Alice | caça a jato: canopy comprido, frisos nas bordas, prancha de asa de ponta a ponta |
| Rigel | Richard | furtivo: facetas planas, faróis em pé, lâminas baixas apontadas para trás no lugar da asa |
| Polaris | Lorenzo | garras na frente, chifres atrás do cockpit, aro fechado com pontas |

A pasta `refs/highspeed_etoile/` tem as imagens de referência de cada carro (9 vistas, uma
subpasta por piloto; as imagens ficam fora do git) e o `mapa_pecas.json`, que diz, peça a peça,
o que o carro de referência tem e como isso foi desenhado no Speedoru (o que muda por o Speedoru
ser um monoposto de rodas à mostra, e o que não entra: pinturas, patrocinadores e nomes do
anime). Em `refs/highspeed_etoile/comparacao/` há uma folha por kit com a referência em cima e o
kit no jogo embaixo. Fora dos kits ficam o bico e a asa traseira Estelar (exclusivos) e o
Aeroscreen.

Cada variante troca a peça inteira (a forma, não um enfeite na peça padrão). Os ids das variantes
antigas são os de sempre (estão nos perfis e nas contas do servidor), só os nomes e as formas
mudaram, e os efeitos na aerodinâmica (`stats`) delas são os mesmos; as variantes que faltavam
para completar os kits ganharam ids com o nome do kit (`polaris`, `antares`, `capella`, `rigel`,
`sirius`). No `build_f1_car.py` ficam na seção "Kits" (`build_<lugar>_future`; a tabela de qual
variante é de qual kit está no começo dela), com os blocos de montar: `fin` (lâmina de perfil fino varrida em
qualquer direção), `fender_solid` (para-lama: sólido em volta do eixo da roda, recortado por baixo no arco do pneu, com a
silhueta lateral dada por um contorno), `pod_shoulder` e `pod_hull` (ombro e casco dos sidepods), `shell` (casca
com espessura sobre uma grade de pontos), `loft_point` (ponto na superfície de um loft, para
assentar rasgos, frisos e placas na curva da carroceria), `strip`, `lathe_s`, `swept_blade` (pá
curva de roda). O que limita as formas:
- cabem na caixa da skin (`CarSkin.BOX_*`: ±1,05 m de largura, 1,18 m de altura);
- a roda dianteira esterça e a suspensão sobe (medido no jogo: até ~3,5 cm em relação à
  carroceria): coberturas a 41 cm do eixo (o pneu tem 36, e esterçado cabe em 39); o script
  confere cada cobertura e imprime `AVISO` se algum ponto entrar ali, e o `parts_test` confere de
  novo no jogo. Só as traseiras do Sirius e do Altair cobrem a face de fora da roda (cúpula e
  tambor, como nos carros de referência): no box, o pneu trocado atravessa a calota;
- **braços no lugar dos arames**: nos carros de referência as rodas não ficam presas por arames,
  o corpo abre em braços e ombros até elas. Todo bico de kit traz os braços dianteiros
  (`front_arms`: uma pá na cor do carro em volta do triângulo de cima, outra escura em volta do
  de baixo, o tirante e a barra de direção carenados, mais os detalhes do kit — dobra, réguas com
  luz, faróis, fita, garras) e toda cobertura do motor de kit traz os traseiros (`rear_arms`) e
  as **ancas** (`haunch`: um convés largo que nasce na espinha atrás da cabine, abre até a face
  de dentro da roda de trás e sobe com o arco dela; atrás, as duas fecham numa cauda só, com as
  saídas de ar e as luzes). A suspensão do carro base continua no lugar, por dentro das
  carenagens (o dano de suspensão é dela). As carenagens param onde o pneu passa: `in_wheel`
  conta o esterço máximo padrão (0,36 rad, só abaixo de 18 km/h) e a subida da suspensão; com
  um acerto de esterço acima do padrão o pneu pode encostar nas pontas em manobra. O script
  avisa (`AVISO`) e o `parts_test` confere de novo no jogo;
- **a frente dos kits não tem asa de Fórmula 1**: nos carros de referência a asa dianteira quase
  não aparece, ela se mistura com o bico e com as coberturas das rodas. Toda asa dianteira de kit
  é um *divisor* (`fw_splitter`: lâmina escura rente ao chão, de ponta a ponta, com friso de cor
  no bordo de ataque; o bico de qualquer kit pousa nele), os *pontões* à frente das rodas
  (`front_pod`: a continuação, para a frente, da cobertura da roda — escudo, parede, bulbo ou
  cunha, conforme o carro; o Spica não tem, a frente das rodas fica à mostra) e as peças que os
  ligam ao bico (escudos inclinados no Vega, lâminas empilhadas no Sirius e no Capella, um ombro
  facetado no Rigel, bigodes no Spica, uma garra no Polaris). Os bicos do Sirius, Altair, Spica e
  Rigel ganharam um *capô* largo por cima (`nose_hood`), como o dos carros de referência. Nos
  previews (`--sheets`, conjuntos dos kits) cada kit sai nas cores do seu carro de referência
  (`SET_COLORS`, as mesmas do `tests/capture_parts.gd`);
- **onde cada peça começa e termina foi medido nas referências**: a lateral de cada carro de
  referência e a do kit (vista ortográfica do `--sheets`) são postas na mesma escala pelo raio
  do pneu e alinhadas pelos eixos (`refs/highspeed_etoile/comparacao/medida_<kit>.jpg`, com
  linhas a cada 0,5 m). Os carros do anime têm entre-eixos mais curto (2,6 a 3,1 m, contra
  3,6 m) e a frente **mais curta** que a de um Fórmula 1: de 0,76 m (Spica) a 1,26 m (Antares)
  além do eixo dianteiro, medidos pelo contorno do carro. Por isso os bicos e as asas dianteiras
  dos kits são encurtados (`NOSE_K`, `WING_K`, `squash_front`: o bico encurta além de s 2,30,
  para os braços das rodas ficarem como estão, e a asa além de s 2,245) até o comprimento do seu
  carro de referência. Cada cobertura de roda tem o contorno tirado dessa
  medida: as do Altair descem até perto do chão na frente e atrás, a traseira do Sirius e a do
  Altair cobrem a face da roda até abaixo do eixo, as do Spica e do Antares seguem o pneu por trás até o limite de baixo do carro e acabam numa
  saia rente ao chão, a dianteira do Polaris é só uma saia baixa;
- **a traseira: cobertura, cauda e asa** (medido na lateral de cada referência, a partir do eixo de
  trás, na escala do pneu). Nos carros de referência a asa traseira não é um plano fino sobre
  pilares no centro: do alto e de trás da cobertura de cada roda nasce uma **cauda** — a placa,
  o braço ou a lâmina lateral da asa — que sobe para trás até a ponta da asa, uns 1,3 m atrás do
  eixo, e os planos da asa ligam as duas caudas de lado a lado. No Speedoru a cauda é gerada a
  partir da superfície da própria cobertura (`rear_tail`, tabelas `REAR_COVER` e `REAR_TAIL` no
  script): começa rente a ela, com a mesma parede de fora, a mesma pintura e o mesmo friso, e a
  borda de baixo é o raio que vai do eixo à ponta. A cobertura é da peça `fender_rear` e a cauda
  é da peça `rear_wing` (com a asa de um kit e a cobertura de outro a emenda não casa). As
  coberturas ficaram na altura medida (o alto delas de 0,81 a 0,97 m do chão, em vez de até
  1,08 m). Kit por kit (refeito na rodada 19 pelas vistas de trás e de 3/4): Vega, um plano largo em
  gaivota rasa entre as caudas, um segundo plano mais curto por cima, montantes escuros e uma
  antena fina em pé em cada ponta; Sirius, duas asas em bumerangue — cada uma sobe da cauda da
  cúpula para dentro até um pico e dali desce, numa quebra, até o dorso (um M visto de trás), com
  o centro aberto; Altair, a cauda gorda do tambor e, saindo do alto dela, uma pá larga que dobra
  para dentro por cima do carro, de ponta quadrada, com uma segunda pá mais curta por baixo;
  Spica, o plano largo com as pontas viradas para cima e para fora e, por baixo, um segundo plano
  com a barra de luz; Antares, duas asas separadas e inclinadas (a ponta de fora alta, na cauda,
  e a de dentro baixa, num montante escuro); Capella, a prancha em coroa (um pico no centro, um
  trecho baixo e um degrau que sobe para as pontas); Rigel, sem asa alta: a lâmina comprida de
  cada lado, uma barbatana alta de faces planas por cima de cada cobertura e uma lâmina baixa em
  flecha do dorso até cada cauda; Polaris, um plano largo sobre as caudas, preso no centro por um
  mastro em A cujo pico passa acima dele, com uma antena fina em cada ponta;
- **vidro sem fresta e em degradê, coberturas em chapa dobrada e detalhes de bico e asas**
  (rodada 19). *Vidro*: abaixo da linha mais larga a bolha voltava para dentro e, como só a face
  de fora do vidro é desenhada, de lado ficava uma faixa sem vidro até a lataria; agora o vidro
  desce dali em parede reta (uma saia) até 5 cm para dentro da carroceria (`glass_loft`,
  `glass_floor`). O vidro ganhou um degradê por cor de vértice (`glass_tint`; o material
  `Glass` do `CarLivery` multiplica por ela): no alto, onde o piloto está, é o vidro de antes
  (alfa 0,82) e escurece para a frente e para as bordas (alfa 0,985); o `export_glb` só exporta
  cor de vértice dos objetos que têm. *Coberturas arredondadas* (as dianteiras do Altair e do
  Spica e as traseiras do Sirius, Altair, Spica, Antares e Polaris): em vez de uma casca contínua
  que acompanha o pneu, uma chapa com uma dobra pequena ao longo da crista — a metade de fora
  inclinada para fora (20°) e a de dentro para dentro (14°), com bordas curtas em pé
  (`fold_section`, `FOLD`; onde a chapa é fina a dobra fica mais rasa). *Bicos*: Vega com frisos
  claros dos lados do vidro e quilha escura sob a ponta; Sirius com friso claro na borda do capô;
  Altair de ponta arredondada na cor do carro e faixa dupla contornando o capô; Spica com um
  queixo arredondado, a boca de ar escura no alto do capô e um quadro claro; Antares com os
  braços do X em lâminas facetadas na cor do carro, que acabam na face de dentro dos pontões, e
  ponta em bico; Capella com divisas na cor 3 nos flancos; Rigel com a faixa em U do capô dupla;
  Polaris com as garras na cor do carro. *Asas dianteiras*: Vega com uma segunda lâmina clara sob
  cada escudo e aletas em pé nas pontas do divisor; Sirius com as lâminas em divisa (sobem para
  fora), uma barra com cinco faróis redondos e aletas no alto das paredes; Altair com o plano
  curvo na cor do carro, de bordo claro, e aletas escuras nas pontas; Spica com a lâmina em
  diagonal do alto da cobertura até o divisor (no lugar dos bigodes) e a barra de três luzes;
  Capella com a prancha do divisor em gaivota; Rigel com os três faróis no dorso do pontão;
  Polaris com marcas na cor 3 no divisor. As asas traseiras estão no item da traseira, acima;
- **dobra nos corpos da frente, encaixe do vidro, Antares em cúpula e a frente do Altair** (rodada
  20). Os corpos da frente dos kits com pontão (Vega, Sirius, Antares, Capella e Rigel — pontão da
  asa e cobertura da roda, uma superfície só) também são duas chapas que se encontram numa
  crista, a de fora e a de dentro (`FRONT_FOLD`; mais marcada no Antares e no Sirius): no pontão,
  onde o corpo é alto, a dobra tem o ângulo cheio, e por cima da roda fica rasa. Na base de todo
  vidro de kit há um **filete preto** na linha em que ele entra na lataria (`glass_seal`, no
  objeto do vidro): o encaixe. O vidro do Antares perdeu o arame na cor 3 e virou uma cúpula
  inteira, que nasce na lataria (`dome`: a linha mais larga desce até a borda do dorso, sem
  parede em pé). As faixas de lataria que vão do bico à cobertura da roda no Spica e no Altair
  são uma casca (`cover_bridge`) que, sobre a roda, acompanha o arco da cobertura e entra no
  painel de dentro dela sem degrau: a do Spica mais grossa e mais larga, a do Altair bem mais
  curta (fica por baixo do capô até x 0,36 e só então sobe). O bico do Altair ficou mais largo e
  mais alto (o capô abre até 44 cm de cada lado). Os sidepods do Altair são dois de cada lado: o
  de cima fino, colado à cabine, com a boca (uma gota escura de aro de metal) junto do vidro,
  logo atrás do retrovisor; o de baixo escuro e bojudo, com a boca em V vista de lado (um lábio
  de cima que desce para trás e um de baixo que sobe para trás);
- **pinturas dos body kits** (rodada 21). Cada kit tem a sua pintura exclusiva
  (`ShopCatalog.KIT_PAINTS`, só de quem tem o item do kit): as três cores do carro de referência,
  tiradas das imagens (as dominantes das vistas 01, 02, 04 e 05, sem o vidro, o carbono e os
  pneus). Aplicar uma delas põe as três cores e o esquema Clássico, e as cores caem nos mesmos
  lugares que na referência porque as peças do kit já são pintadas assim (cor 1 no corpo; cor 2 e
  cor 3 onde a referência as tem; o que é preto na referência é carbono). Marcas, adesivos e
  texturas ficam de fora. Vega: rosa, branco-rosado (escudos da frente, painel de trás) e verde
  menta nos frisos; Sirius: azul, branco (lâminas) e laranja; Altair: azul claro, azul-marinho
  (flanco de baixo) e lima; Spica: pérola, prata e cinza; Antares: lavanda, branco e rosa;
  Capella: verde, preto (dorso dos pontões) e ouro; Rigel: verde escuro, verde quase preto e verde
  claro; Polaris: vermelho, branco e amarelo. No Estúdio > Pinturas, as dos kits da conta vêm no
  topo e as dos outros, apagadas, no fim. São as mesmas cores das prévias (`SET_COLORS` no script e
  `tests/capture_parts.gd`). Na mesma rodada: o bico do Altair ficou mais alto, o vidro do Antares
  mais arredondado (frente em arco de elipse e dorso descendo em curva) e a base do vidro do
  Polaris passou a cobrir a abertura do cockpit;
- **o corpo do Altair e do Antares numa peça só** (rodadas 23 a 26). Como num carro comum, o vidro
  nasce de um corpo largo e alto. Nos dois kits o corpo é UMA superfície mestra (`KIT_BODY`, em
  `build_f1_car.py`), da ponta do bico até o fim da cabine, gerada de uma vez e cortada em duas
  peças num plano: da ponta até o corte é do bico (`kb_nose`), do corte para trás é da cabine
  (`kb_canopy`). As duas metades passam pelo mesmo anel no corte, com a mesma seção e a mesma
  pintura (`kb_paint`): com o kit inteiro não há degrau, fresta nem quebra de linha (a mesma
  ideia do corpo da frente, que a asa e a cobertura da roda dividem). Para cada peça ficar
  inteira também sozinha, a do bico continua atrás do corte numa cauda que encolhe até o
  monocoque, e a da cabine, à frente dele, numa proa que encolhe até o fim comum dos bicos; as
  duas saem do corte na tangente da mestra e, com o kit inteiro, ficam por dentro da outra
  metade. A seção tem uma capa em cúpula por cima (a linha mais larga fica na altura `zw`) e um
  casco por baixo; a capa é aberta por dentro do vidro e fechada por uma parede escura que desce
  até o dorso do carro, e o filete do encaixe do vidro pousa nela. O corpo chega a 50 cm de
  meia-largura ao lado das rodas da frente (o volume da roda esterçada, `in_wheel`, começa a uns
  54): não há mais a cintura estreita no eixo dianteiro. **Altair**: uma capa larga e lisa — o
  capô em colher, que segue em volta da cabine — por cima de um casco mais estreito e escuro (na
  frente a capa avança bem além dele, por cima da suspensão). Detalhes da referência: a faixa na
  cor 3 no chanfro por baixo da borda da capa, o filete de metal na borda, o lábio de metal na
  frente do capô e, por baixo dele, o recesso com a boca escura; o casco é da cor 2. **Antares**:
  uma gota — a ponta fina do bico engrossa em linha contínua até o corpo largo da cabine —, com o
  casco em V na frente (uma proa) e a borda de cima, em volta do vidro, numa faixa clara (a
  moldura da cápsula). (as versões anteriores — ombros de caixa, depois um casco à parte
  encostado no bico — pareciam coladas por cima do carro)
- **bordas em chapa, tampas das rodas e pequenos acertos** (rodada 27). *Altair*: a borda do corpo
  (do bico até a cabine) é de chapa, não redonda — a capa chega a ela inclinada (`cap="lens"`), numa
  quina viva, e a borda desce em faces retas (`edge` em `KIT_BODY`): um filete de metal, um sulco
  escuro e a faixa na cor 3, com a parte de baixo um pouco para dentro. *Antares*: o vidro um
  pouco mais chapado (seção de topo mais plano, para-brisa mais deitado). *Spica*: o bico acabava
  num queixo caído abaixo do capô; agora a frente é uma boca de ar, entre o lábio do capô e a
  ponta do bico, que subiu. *Rodas traseiras fechadas* (Sirius e Altair): a calota chata, de
  bordas marcadas e furo pequeno, virou um anel liso (`wheel_dish`) com a abertura do meio três
  vezes maior (o aro aparece por ela); por fora o anel acaba na aresta da parede da cobertura, a
  borda da abertura é enrolada para dentro e as pontas afinam até sumir;
- **alturas e posição da cabine medidas nas referências** (perfil de cima do carro ao longo do
  comprimento, na vista lateral; larguras por altura nas vistas de frente e de trás, que são em
  perspectiva e por isso só valem como proporção; as referências não têm vista de cima). O que
  a medida mostrou e o que mudou: (1) a cabine dos carros do anime começa já sobre o eixo
  dianteiro e chega a 0,95–1,12 m de altura. Os canopies dos kits (`CANOPY`, `build_canopy`)
  seguem o comprimento e a altura medidos em cada carro: a bolha de vidro começa junto do eixo
  dianteiro (a do Antares, uma cápsula de contorno redondo, começa sobre o bico) e acaba logo
  atrás da cabeça do piloto. Daí para trás, a cabine e o dorso formam uma gota só: a carenagem
  do canopy continua a bolha na cor do carro, desce e afina em S até a seção do dorso da
  cobertura do motor do mesmo kit (`CANOPY[...]["end"]` é a chave dele em `SPINE`; as duas peças
  usam a mesma seção, `spine_head`). A seção é em **sino** (`flare_loft`, `flare_pt`), sem parede
  em pé nem quina: ao lado dos sidepods ela abre numa **saia** que desce em curva até a crista do
  ombro do sidepod do kit e chega nela deitada (`skirt_edge`, `skirt_weight`), de modo que a
  capa e o sidepod viram uma superfície só; daí para trás é uma lombada estreita pousada no
  corpo da cobertura, ladeada pelas ancas. A crista desce aos poucos até a cauda (0,92 m atrás
  da cabine, 0,70 m no meio, 0,42 m na cauda) e a T-cam desce com ela. O dorso são duas peças
  (`spine_parts`): a boca da tomada de ar, fina, que fica dentro da carenagem do canopy, e a
  lombada com saia, que começa 2 cm antes da emenda, ali 12 mm rebaixada, para nada aflorar na
  emenda. A carenagem, os dorsos e as tomadas de ar dos kits são de uma cor só, a do carro
  (`paint_spine`, `paint_hump`). Os canopies ficam entre 0,95 e 1,04 m de altura (o capacete
  chega a 0,85 m). O contorno de cada
  cabine (a meia-largura ao longo do comprimento e o expoente da seção) vem das vistas de
  frente e de 3/4 da referência: dardo de lados retos (Vega), cúpula larga de frente
  arredondada (Sirius, Altair, Spica), cápsula redonda (Antares), ogiva estreita (Capella),
  trapézio de faces planas (Rigel), cunha estreita e baixa (Polaris). O vidro é uma bolha
  inteira, que desce até o dorso do carro (nas referências ele pousa numa cintura alta na cor
  do carro; isso foi experimentado e retirado). A frente das bolhas do Sirius, do Altair,
  do Antares, da Capella e do Rigel é gerada em arco (`canopy_nose`), com um expoente para a
  largura (perto de 2: contorno redondo em planta, sem ponta) e outro para a altura (perto de 1:
  para-brisa raso, que sobe quase em rampa, em vez de uma cúpula rombuda); a do Rigel é de vidro
  inteiro, como as outras. Dentro do vidro não aparece lataria na cor do carro: o canopy leva um
  **forro escuro** (`canopy_liner`, no objeto do vidro), uma folha logo acima do monocoque e do
  capô, do tamanho do que o vidro cobre e com o buraco do cockpit; no Spica, o trecho do dorso
  que fica dentro do vidro também é escuro. O canopy do Spica fica mais atrás, como na
  referência. O vidro
  vai no objeto `CockpitGlass_*`, que some nas câmeras do piloto e do capô. Com os sete canopies de cabine
  avançada (todos menos o do Spica) o
  **piloto e o cockpit também avançam** 0,45 m (`CarPartCatalog.COCKPIT_SHIFT`; variantes de
  halo marcadas com `cockpit_shift`): o `CarAssembly` desloca as peças `cockpit` (banco,
  volante), `driver` e `mirrors`, troca o monocoque pelo de abertura avançada
  (`assets/car/parts/chassis/forward.glb`, gerado por `build_chassis(col, COCKPIT_SHIFT)`; não é
  peça de escolher) e guarda o valor em `cockpit_shift`; a `RaceCamera` soma o mesmo valor às
  câmeras de bordo voltadas para a frente (piloto, capô e T-Cam; a lente de trás da T-Cam fica
  no lugar, sobre a tomada de ar). O carro base, e
  qualquer carro com outro halo, fica como sempre. É só visual: massa, colisão e física não
  mudam; (2) o
  dorso atrás da cabine segue alto (0,90–0,96 m) até a roda de trás (`cover_spine`) e o alto
  das coberturas traseiras fica entre 0,93 e 1,10 m, como medido; (3) a altura total continua
  limitada pela caixa da skin (1,18 m): as asas traseiras das referências (1,2 a 1,5 m) não
  cabem. As coberturas do Spica abraçam o pneu quase inteiro, da frente (perto do chão) até
  atrás (perto do chão), nas duas rodas; a traseira mantém a ligação com o sidepod;
- **a lateral da asa dianteira e a cobertura da roda são uma superfície só**: no Vega, Sirius,
  Antares, Capella e Rigel o corpo da frente é gerado de uma vez (`front_body`) e cortado em
  duas peças num plano que passa pelo eixo da roda — da ponta até o corte é da asa, do corte
  para trás é da cobertura. As duas metades saem do mesmo contorno (`FRONT_LINE`: o arco por
  cima da roda e, do ponto de tangência para a frente, a reta `h = c − m·d` até a ponta), da
  mesma seção e da mesma pintura: no corte não há degrau, fresta nem quebra na linha da
  pintura. No Altair e no Spica a asa fica por baixo da cobertura; no Altair uma cunha baixa
  da cor do carro sai de dentro do bulbo. Para mudar o desenho muda-se o contorno
  (`FRONT_LINE`, `FRONT_BODY`), nunca uma das metades;
- **sidepods, coberturas das rodas e cobertura do motor formam um desenho só**, como nos carros
  de referência. Todo sidepod de kit é discreto: um *ombro* no alto, na linha de cintura
  (`pod_shoulder`: a boca fica 24 cm atrás da do padrão e o lado de fora não passa de x 0,645,
  contra 0,75), sobre um rebaixo com um casco fino colado ao chassi (`pod_hull`); o que muda de
  kit para kit é o corte do ombro e o que há no rebaixo (garras, placas, fitas, um painel). Toda
  cobertura é um para-lama com volume (`fender_solid`): por baixo, um arco rente ao pneu; por
  fora, a face no plano da roda; de lado, a silhueta do carro do kit. A dianteira liga-se ao
  ombro do bico por uma ponte em gaivota, por cima do pneu e do braço da roda (`front_bridge`).
  A traseira encosta a parede de dentro na anca da cobertura do motor (com a cobertura padrão,
  um convés fino, `rear_deck`, faz a ligação) e a ponta da frente recolhe para dentro até o
  flanco do sidepod (`tuck`), fechando a cintura do carro. São só visuais (sem efeito na
  aerodinâmica);
- a asa traseira tem sempre o seu `DRSFlap_<variante>`, e os retrovisores os dois vidros no lugar,
  com a face de trás da carcaça sendo o que há de mais recuado perto do vidro (o jogo lê dela o
  contorno do espelho, `CarOnboard.mirror_outline`);
- **cockpit fechado** (Canopy, Canopy de caça, Aeroscreen): o vidro é fumê escuro e levemente fosco (dá para ver o piloto, de leve)
  e um pouco reflexivo (material `Glass` do `CarLivery`: alfa pré-multiplicado, para o brilho e o
  reflexo do céu ficarem inteiros por cima da transparência), e o piloto aparece dentro. As
  armações são finas e escuras (5 a 8 mm de raio, em carbono); o Canopy não tem nenhuma. O vidro,
  com as molduras que cruzariam a vista, é um objeto à parte (`CockpitGlass_<variante>`) que o
  `CarAssembly` põe na camada da cabeça do piloto: aparece em todas as câmeras menos na do piloto
  e na do capô, que ficam dentro dele (e não faz sombra). Na câmera do piloto o Canopy deixa a
  vista sem o pilar do halo.

Para regenerar tudo (glb + `blender/f1_car.blend` + imagens em `blender/renders/`):

```
"C:\Program Files\Blender Foundation\Blender 5.0\blender.exe" -b -P blender/build_f1_car.py
```

`-- --only=driver` (ou outra lista de slots separados por vírgula) exporta só essas peças;
`-- --future` exporta só as variantes ganháveis (os `.glb` do carro base ficam como estão);
`-- --sheets=<pasta> [--sheet-slots=nose,rim,sets]` não exporta nada: renderiza cada variante
montada no carro (e alguns conjuntos de peças) para conferir as formas; `-- --hash` imprime um
resumo da geometria de cada peça (para conferir que uma peça não mudou entre duas versões do
script). No jogo, `tests/capture_parts.gd` tira as mesmas fotos com a pintura de verdade, mais as
câmeras de bordo com cada halo e cada retrovisor.

**Pilotos** (`blender/build_racers.py`, a partir dos modelos em `blender/racers_src/`): `racer_guy`
(padrão) e `racer_girl`, escolhidos no slot `driver` (os dois são do jogador desde o começo:
`CarPartCatalog.FREE_SLOTS`; no grid, um em cada três bots é pilota). Os dois modelos de origem são
bem diferentes (um low poly de peças rígidas soltas, sem esqueleto, com 1,4 mil triângulos; uma
malha única de 21 mil triângulos com esqueleto Biped) e saem padronizados:
- **Tamanho**: 1,78 m até o topo do capacete, pés no chão, de frente para +Z.
- **Esqueleto**: os mesmos 21 ossos com os nomes do perfil humanoide do Godot (`Hips`, `Spine`,
  `Chest`, `Neck`, `Head` e, de cada lado, `Shoulder`, `UpperArm`, `LowerArm`, `Hand`, `UpperLeg`,
  `LowerLeg`, `Foot`, `Toes`), a mesma hierarquia e a mesma regra de orientação; as juntas ficam
  onde estão em cada modelo (as proporções de cada um são mantidas). A mesma animação serve nos dois.
- **Malha**: ~6 mil triângulos (5.997 e 5.995), com o mesmo orçamento por peça e os mesmos nomes:
  `DriverHelmet` 900, `DriverHelmetVisor` 150, `DriverHelmetOrnaments` 350 (respiros, pivôs e
  presilhas do capacete), `DriverHead` 300, `DriverSuit` 2.800, `DriverGloves` 800, `DriverBoots` 500
  e `DriverHans` 200 (a racer-girl não tinha HANS: usa o do racer-guy, ajustado a ela; as mãos dela,
  que eram sem luva, viraram as luvas, com os dedos fechados em pegada). No racer-guy as peças
  rígidas soltas do macacão (tronco em três, braços, antebraços, coxas, canelas) são fundidas numa
  superfície só (pontas fechadas, união por voxels, emendas alisadas, pesos trazidos das peças e
  suavizados): não há mais degraus nas juntas. As botas dele são novas (`make_boots`: calcanhar,
  peito do pé e bico arredondados, sola reta e cano até acima do tornozelo; as do modelo eram
  cunhas pontudas). Capacete e luvas são subdivididos e arredondados; a malha densa da racer-girl
  é simplificada.
- **Mãos**: o osso da mão é orientado pela palma de cada modelo (`PALMS`): a palma é sempre +X do
  osso na mão esquerda e -X na direita. O `DriverRig` usa isso para pôr a manopla dentro do punho
  (`palm_distance` ao longo da mão e `palm_depth` para o lado da palma). No IK dos braços o cotovelo
  aponta para -Z do osso (nas pernas o joelho aponta para +Z): com o sinal trocado o braço girava
  meia volta e torcia o ombro e o pulso. A luva do modelo do racer-guy era um punho em bola com um
  cano que cobria meio antebraço: dela ficou só o cano, cortado no pulso (`WRIST_AT`) e preso ao
  antebraço, e a mão é a da racer-girl (`borrowed_hands`: palma, dedos fechados em pegada e pulso
  de verdade), 18% maior. A pegada de cada piloto vem do catálogo (`"palm"` em `CarPartCatalog`).
  Depois o cano também saiu: o punho da luva agora é uma peça nova (`borrowed_hands`), que nasce
  justa na seção do pulso da mão e alarga em 9,5 cm até cobrir a ponta da manga (o cano reto e
  largo fazia a mão parecer um espaguete saindo dele). A manga do modelo acabava 12 cm abaixo do
  cotovelo (o resto do antebraço era o cano da luva): `extend_sleeves` leva a manga até 6 cm do
  pulso com um tubo que afina, centrado no braço e fundido ao macacão, e o punho fica curto por
  cima dela (antes ele subia até quase o cotovelo e a dobra do braço caía na boca do punho). Mão e punho usam a mesma conta de peso ao
  longo do antebraço (`wrist_weight`, passagem suave de 7,5 cm em volta do pulso), então dobram
  juntos e um não atravessa o outro; a ponta da manga é apertada para dentro do punho
  (`tuck_sleeves`). No UV das luvas o pulso cai sempre em 62% da altura do retângulo, nos dois
  pilotos (`GLOVE_WRIST_V`): abaixo a mão, acima o punho, pintado igual no dorso e na palma.
- **Dobras**: no racer-guy o joelho fica um pouco para a frente e o cotovelo um pouco para trás do
  eixo do membro (o lado de fora da junta mantém o volume ao dobrar) e a simplificação deixa mais
  triângulos em volta de ombros, cotovelos, quadril e joelhos. Os dois modelos levam a sombra das
  dobras na cor de vértice.
- **Cotovelo**: a divisão do peso entre braço e antebraço é refeita pela posição ao longo do braço
  (`elbow_blend`: planos perpendiculares ao eixo ombro-pulso, passagem suave de 15 cm centrada no
  cotovelo), na manga e no punho da luva dos dois pilotos. Com a faixa curta que saía da distância
  aos ossos o braço dobrava como uma dobradiça, com vinco por dentro e quina por fora. O piloto
  sentado (pose gravada como repouso) é dobrado no Blender com o volume preservado (quatérnios
  duais), então o cotovelo dobrado não afina.
- **Polegar no volante**: no piloto sentado o polegar passa por cima da manopla, do lado do
  piloto, e deita na frente do volante (`THUMB_WHEEL`; a pegada fechada continua no modelo em pé
  e na equipe de box, que segura pneu e ferramenta). A mão da racer-girl é posada duas vezes no
  esqueleto original (`load_girl(thumb)`), e a diferença entre as duas poses, vértice a vértice, é
  aplicada às luvas já simplificadas dos dois pilotos na hora de exportar o glb do carro
  (`thumb_on_wheel`).
- **UV**: um atlas só, igual nos dois (a mesma skin veste os dois), por projeção anatômica: capacete
  aberto como um mapa-múndi (frente no meio, nuca nas bordas), enfeites do capacete no mesmo mapa,
  tronco de frente e de costas, braços e pernas como cilindros abertos, dorso e palma das luvas, lado
  de fora e de dentro das botas, HANS e duas áreas livres. `python tools/generate_driver_skin.py`
  escreve `assets/driver/skin_template.png` (gabarito com o nome de cada região e a malha dos dois
  modelos), `assets/driver/skin_default.png` (skin padrão) e `assets/driver/skin_crew.png`
  (uniforme da equipe de box). Na skin, o alfa diz onde entra a cor
  do jogador: alfa 255 = cinza claro multiplicado pela cor do capacete (faixa de cima do atlas) ou
  do macacão (o resto); alfa 2 = a cor pintada fica como está (`shaders/car/driver_skin.gdshader`,
  material `RacerSkin`; a viseira usa o material `Visor`).
- **Arquivos**: `assets/driver/racer_guy.glb` e `racer_girl.glb` (em pé, pose em A),
  `assets/car/parts/driver/racer_*.glb` (sentados no cockpit com as mãos nas manoplas como pose de
  repouso, para o IK do volante) e `assets/driver/pit_crew.glb` (equipe de box: racer-guy numa malha
  só, sem HANS, com as animações). `-- --renders <pasta>` salva renders de conferência (esqueleto em
  raio-x, peças por cor, pose de teste dos pesos, sentado, quadros das animações).

O piloto antigo (`build_driver` em `blender/build_f1_car.py`, variante `standard`) saiu do catálogo;
a descrição dele: humanoide de ~1,75 m sentado no cockpit (~6,8 mil triângulos, shade
smooth): tronco reclinado com o quadril no fundo do monocoque, joelhos logo abaixo do volante, pés
nos pedais dentro do bico (botas com sola, salto e biqueira, tira de velcro e cano), luvas com
punho largo sobre a manga, HANS de carbono, cinto de 6 pontos com fivela e capacete com queixeira,
viseira em relevo e aerofólio. As juntas usam calotas arredondadas (deltoide entrando no tronco,
glúteo na base do tronco) com pesos de pele divididos entre os ossos. Cores: macacão `Suit`,
faixas `Livery_Secondary`, luvas/botas/gola `Livery_Accent`, capacete `Helmet`. Prévia sem trocar a
peça: `blender ... -- --driver-preview <pasta>` (renders sozinho, no carro e em raio-x + `.glb`) e
`godot --path . -s res://tests/capture_driver.gd -- <pasta>/driver_preview.glb <pasta>` (o `.glb` no
carro do jogo, com o IK, de fora e da câmera do piloto).

Convenções: todas as peças compartilham a origem do carro (chão, meio do entre-eixos), com a frente
em +Z e a esquerda em +X no Godot. Os **nomes dos materiais são slots de pintura** (`Livery_Primary`,
`Livery_Secondary`, `Livery_Accent`, `Carbon`, `Rim`, `Helmet`, `Suit`, `Tire_Stripe`...) que o Godot
troca por materiais toon (`scripts/car/car_livery.gd`). A borracha dos pneus (`Tire`) é preta e
lustrosa: faixa de brilho toon forte, verniz fino (clearcoat) e borda de luz. As rodas refletem
20% menos que antes (`CarLivery.RIM_REFLECT` 0,8: o reflexo do aro em todos os acabamentos e o
brilho e o verniz da borracha).

### Adicionar uma variante de peça

1. No script do Blender, crie a função/variante e registre em `PART_BUILDERS` (ou `WHEEL_BUILDERS`).
2. Rode o script para exportar o `.glb`.
3. Registre a variante em `scripts/car/car_part_catalog.gd` (rótulo e `stats` aerodinâmicos).
   A garagem passa a mostrá-la sozinha.

## Estrutura no Godot

- **Código nativo** (`native/`, Rust com [godot-rust](https://godot-rust.github.io) 0.5): tudo o que roda
  a cada passo de física ou a cada quadro para todos os carros. Cada classe é a base de um script
  (`F1Car extends F1CarCore` etc.), que continua com o resto (montagem, materiais, regras que só
  acontecem às vezes) — as cenas usam o tipo nativo no nó e o script por cima:
  - `F1CarCore` (`car.rs`) — `F1Car`: pneus, motor, câmbio, freios, aerodinâmica, direção, DRS,
    bateria, fumaça e a marionete da rede;
  - `BotDriverCore` (`bot.rs`) — `BotDriver`: direção, velocidade, tráfego, boxes e sair do muro;
    lê os outros carros numa foto por passo de física, comum a todos os bots;
  - `RaceEntryCore` / `RaceManagerCore` (`manager.rs`) — `RaceEntry` (os campos que mudam a cada
    passo) e `RaceManager`: posição na pista, voltas, marcas de progresso, boxes, limites de pista,
    contramão, carros-fantasma, posições, regra do DRS e colisões punidas; as regras do GDScript
    (`_on_line_crossed`, `_penalize`, `_notify`, pit stop do jogador) são chamadas de lá;
  - `PathCore` / `LineCore` (`path.rs`) — cópia da `TrackPath` e da `RacingLine` depois de
    montadas: projeção na pista, posição/direção num ponto e perfis (o GDScript delega a elas);
  - `RaceNative.update_slipstream` (`race.rs`) — o vácuo de todos os carros;
  - `CarAudioCore` (`audio.rs`), `CarDamageCore` (`damage.rs`), `CarEffectsCore` e
    `TrailRibbonCore` (`fx.rs`) — som, contatos/faíscas/peças soltas, efeitos e rastros do carro;
  - `RacingLineGuideCore` (`guide.rs`), `SceneryAnimatorCore` e `TrackOffshoreCore`
    (`scenery.rs`) — linha ideal e o cenário em movimento (`SlipstreamFxCore`, em `fx.rs`, era o
    vácuo visual antigo e ficou sem uso: o novo é uma malha fixa animada no shader).
  Ficaram em GDScript só os scripts que custam menos de ~2 ms por segundo (HUD, câmeras, música,
  menus). As tabelas dos pisos vêm do `track_surface.gd`. Medido com `tests/frame_probe.gd`.
- `scenes/car/f1_car.tscn` — `F1CarCore` (um `VehicleBody3D`: 880 kg na cena, 1.100 kg em jogo — `F1Car.MASS` —, centro de massa customizado)
  com 4 `VehicleWheel3D` e caixas de colisão. O nó `Visual` (`CarAssembly`) instancia as peças
  conforme o `CarConfig`.
- `scripts/car/f1_car.gd` + `native/src/car.rs` — motor (curva de torque + limite de 760 kW), câmbio de 8 marchas, ré,
  controle de tração, freios limitados pela carga, downforce ∝ v² dividida entre os eixos, arrasto,
  DRS e animação do flap/volante. Entradas em `throttle_input`, `brake_input`, `steer_input` (prontas
  para IA quando `player_controlled = false`).
- **Esterço máximo pela velocidade** (`F1Car.steer_limit` / `steer_limit_at` no nativo): vai do
  "esterço em baixa" (`max_steer_angle`, 20,6°) parado ao "esterço em alta" em 60 m/s, pela raiz da
  velocidade. Essa curva tirava ângulo cedo demais (a 40 km/h sobravam ~60%) e, com a aderência dos
  pneus, não dava para fazer os grampos de Mônaco (o do Fairmont tem ~10 m de raio na linha
  central). Por cima dela há um reforço de baixa: o ângulo todo até `low_speed_steer_full` (5 m/s)
  e voltando à curva de sempre até `low_speed_steer_blend` (16,7 m/s = 60 km/h). Só nos carros
  dirigidos por gente (`CarSetup.HUMAN_STEER`, posto por `CarSetup.apply` e no segundo jogador da
  tela dividida; o padrão do nativo é sem reforço): nos bots ele fazia o `race_test` ter mais que o
  dobro de batidas entre eles (média de 5,7 contra 2,3 em três corridas). Raio com o volante todo
  (carro do jogador): a 30 km/h 10,7 m (antes 15,5), a 40 km/h 12,7 m (antes 16,9); de 60 km/h
  para cima, igual. O bot traduz o ângulo que quer em comando com a mesma conta (`bot.rs`).
  Protocolo 16 (`tests/steer_low_speed_test.gd`).
- **Modelo de pneu** (em `native/src/car.rs`, `update_tires`): o atrito embutido do VehicleBody3D é desligado
  e cada pneu calcula a própria força:
  - carga vertical por roda (a compressão das molas divide peso + downforce entre as rodas →
    transferência de peso em curva, frenagem e aceleração);
  - força lateral pela curva de Pacejka em função do ângulo de deriva, com pico em ~6° e queda
    depois dele; μ diminui com a carga;
  - elipse de atrito: frear/acelerar consome aderência lateral; acima do limite a roda **trava**
    ou **patina** e quase não segura de lado.
  Resultado: **subesterço** ao esterçar demais ou frear em curva com a frente travada, e
  **sobreesterço** ao acelerar forte na saída de curva (principalmente sem controle de tração).
  Assistências (controle de tração e de freio) ficam na garagem; elas reservam aderência lateral.
  O HUD mostra o uso de aderência de cada pneu; os pneus soltam
  fumaça quando deslizam. Parâmetros no grupo "Pneus" do inspetor (`front_grip`, `rear_grip`,
  `peak_slip_angle_deg`, `tire_shape`, `load_sensitivity`...).
- **Câmeras** (`scripts/camera/race_camera.gd`): perseguição, perseguição longe, T-Cam, piloto
  (1ª pessoa) e capô (rodas da frente, bico e retrovisores); órbita separada. **As mãos do piloto
  e o volante virando aparecem nas três câmeras de bordo**: a T-Cam fica alta (1,24 m, inclinada
  11°) e olha por cima do capacete para o volante; a do capô fica acima do capacete, inclinada 15°
  para baixo, com o volante (e o display) e as mãos embaixo do quadro — nela não são desenhados a
  cabeça (`CarAssembly.HEAD_LAYER`) nem o halo (`HALO_LAYER`, que taparia a vista); o volante e o
  corpo do piloto ficam na `INTERIOR_LAYER`, visível em todas.
  - *Perseguição*: com vida — afasta ao acelerar/no boost e aproxima na frenagem, desliza para
    fora e inclina um pouco nas curvas olhando para dentro delas, acompanha a derrapagem, treme de
    leve em alta velocidade e nas zebras, bem mais fora da pista (brita sacode mais que a grama,
    `shake_offtrack`) e forte nas batidas; o FOV abre no boost. Recuo, deslize lateral, olhar e
    mergulho são **molas com um pouco de sobra** (`chase_*_spring`: a câmera passa do ponto e
    assenta): o tranco da largada, do boost (`chase_boost_kick`) e das trocas de marcha
    (`chase_shift_kick`), a frenagem (a câmera chega perto, sobe um pouco e olha para baixo,
    `chase_pitch_*`) e a saída de curva. Com a velocidade ela **baixa, recua e olha mais longe**
    (`chase_speed_*`, `chase_look_ahead`); em lombadas, zebras e saltos segue a altura do carro
    com um pequeno atraso (`chase_height_follow`: o carro trabalha no quadro); devagar alinha com
    mais calma (o carro gira no quadro nos grampos) e em alta fica mais firme; a tremida também
    balança de lado e a batida dá um soco no FOV (`impact_fov`). As
    forças G são medidas no passo de física (sem picos quando o FPS difere da física). Toques
    pequenos no volante quase não mexem a câmera (desvios abaixo de ~8° são seguidos devagar e o
    olhar/deslize têm zona morta); curvas de verdade, na velocidade normal. Nas curvas ela vai
    bem para o lado: desliza 0,55 m por G lateral (`chase_lateral_swing`) e o olhar entra 1,4 m
    por rad/s de giro (`chase_look_into_turn`).
  - *Piloto, olhando para trás*: a câmera vira para o retrovisor do lado para o qual se esterça,
    com zoom. A mira usa a posição do vidro no espaço do carro levada pela transformação
    interpolada (com a posição global do vidro, que só anda a cada passo da física, a mira saltava
    até 16° por quadro em velocidade); a troca de um retrovisor para o outro é suave, e o
    retrovisor em foco é desenhado a cada quadro em 1080×400 (`CarOnboard.focus_mirror`).
  - *Apresentação antes da largada* (`IntroDirector`): com os carros no grid, a câmera passa por
    cada um do pole para trás (close pela frente, legenda "P3 · nome · dificuldade") e termina
    numa órbita no seu carro que entrega para a perseguição; depois vem o semáforo. O HUD some
    durante a apresentação; Enter / A pula; desliga em Configurações → Jogo. No online o servidor
    espera a duração dela antes das luzes (todos largam juntos).
  - *Piloto*: olhos do piloto com a cabeça escondida (camada de render `CarAssembly.HEAD_LAYER`),
    inércia da cabeça com as forças G e olhar acompanhando o esterço; vê braços, volante girando
    com display e os retrovisores.
  - *Olhar para trás*: nas externas a câmera dá a volta até a frente do carro; na 1ª pessoa o
    piloto foca o retrovisor (esquerdo, ou direito se esterçando à direita); nas de bordo usa a
    lente traseira.
  - *Órbita*: gira em volta do carro (gira sozinha quando parada); um raycast impede atravessar
    objetos, outro mantém a câmera acima do chão, e um envelope elíptico impede entrar no carro.
- `scripts/car/car_onboard.gd` — retrovisores funcionais (câmeras traseiras em SubViewports,
  imagem espelhada sobre os vidros `MirrorGlassL/R`) e display do volante. A imagem de cada
  espelho tem o **formato do retrovisor de verdade**: o contorno da face de trás da carcaça, lido
  da malha (`CarOnboard.mirror_outline`), com 4 mm de borda — não o retângulo do vidro do modelo,
  cujos cantos passavam da carcaça arredondada (o vidro retangular fica invisível; carcaça sem
  face reconhecível cai no retângulo). A câmera de cada espelho fica 13 cm acima do vidro e
  virada 24° para fora (`mirror_raise`, `mirror_outward_deg`), para o próprio carro ocupar só o
  canto de dentro e de baixo (antes a roda traseira e a carroceria tomavam metade do espelho)
  (`scripts/ui/steering_display.gd`: luzes de troca, marcha, velocidade, giro, balanço de freio,
  TC, DRS, composto).
- `scripts/car/driver_rig.gd` — IK dos braços do piloto (`TwoBoneIK3D` + `CopyTransformModifier3D`,
  criados em tempo de execução dentro do `Skeleton3D` da peça `driver`): as mãos ficam presas às
  manoplas, os punhos giram com o volante e os cotovelos seguem um polo calculado da pose de repouso.
  **Trocar o personagem:** exporte um `.glb` para `assets/car/parts/driver/` com um esqueleto que use
  os nomes do perfil humanoide do Godot (`LeftUpperArm`, `LeftLowerArm`, `LeftHand` e os `Right…`;
  ou ajuste os nomes no inspetor do nó `DriverRig`). Malhas chamadas `DriverHelmet*` e `DriverHead*`
  são escondidas na câmera de 1ª pessoa. Não é preciso que as mãos já estejam no volante: com `snap_to_grips` o IK
  leva a palma até as manoplas.
- `scripts/car/car_config.gd` — recurso com peças, cores e composto de pneu (`resources/cars/default_car.tres`).
- `shaders/outline_post.gdshader` — contorno anime em tela cheia (profundidade + normais).
- `scripts/track/test_circuit.gd` — circuito de teste procedural (editável pelos pontos de controle).

## Modo de jogo (corrida)

Ao abrir a cena aparece o menu (`RaceModeHud`): **Corrida** (3–20 voltas, padrão 10, com 1 pit stop
obrigatório) ou **Treino livre**; número de adversários (3–13), dificuldade dos bots (fácil, médio,
difícil ou mista) e posição de largada. Tudo em `scripts/race/`:

- **`RaceManager`** (nó na cena de Monza): grid, luzes de largada, contagem de voltas pela linha de
  chegada, tempos de volta, volta mais rápida, intervalos (marcas de progresso a cada 25 m),
  posições, pit stops e chegada; quando o primeiro recebe a bandeirada, todos os outros veem o
  aviso "BANDEIRADA! fulano venceu" (`leader_flag`; online pelo evento `leader_finished`). Ao final
  vem a **tela de vitória** (`scripts/ui/podium_screen.gd`): os três primeiros carros, cópias com
  as peças, cores e skin de cada um, estacionados num pódio num estúdio próprio (mundo 3D separado),
  com a plaquinha 1º/2º/3º em ouro, prata e bronze e o nome em cima. Cada **piloto fica em pé ao
  lado do seu carro** (o banco fica vazio), com as cores, os desenhos e o formato de capacete do
  jogador (`DriverLook.figure`), cada um num laço animado em código (pés plantados por IK de dois
  ossos, peso do corpo, ombros, quadril e cabeça participando; cada piloto começa num ponto
  diferente do laço): o 1º dá golpes de punho e abre os dois braços em V para o público, o 2º
  acena com o braço de fora e a outra mão na cintura, e o 3º, de mãos na cintura, concorda com a
  cabeça e solta um "isso!" com o punho; os dos lados do lado de fora (as cópias são marionetes como
  os carros online, `set_puppet`: congeladas, o VehicleBody3D regravava as rodas na origem do mundo); depois o resultado (tempo +
  penalidades), com os créditos ganhos (online chegam quando a sala fecha: "Calculando prêmio…"),
  as missões e conquistas completas e, para quem venceu online, o botão da roleta do vencedor.
- **Bots** (`BotDriver`, filho de cada carro): seguem a linha de corrida de curvatura mínima de Monza
  (`assets/track/monza/monza_raceline.csv`, TUMFTM) com um perfil de velocidade calculado pela
  aderência lateral/downforce, frenagem e potência (`RacingLine`), escalado pela dificuldade
  (fácil 84% da aderência, médio 91%, difícil 97,5%; reação na largada e ruído de trajetória).
  As contas do perfil são as do carro de 1.100 kg (medidas no `drive_test`), e nas **trocas de
  lado** (chicanes, esses: a curvatura troca de sinal a menos de 24 m) vale a curva mais fechada
  do trecho com 88% da aderência — sem isso o bot acelerava entre os dois ápices e, com o carro
  mais pesado, saía da pista na 1ª chicane de Monza a cada volta.
  Mantêm a faixa do grid na largada e **ultrapassam sem medo**: começam com 90 m de reta à frente
  e um pouco mais rápidos que o da frente (escolhem um lado e mantêm até passar), seguem perto o
  bastante para pegar o vácuo e não desistem já lado a lado na entrada da curva; para evitar a
  batida abrem espaço lado a lado, tiram o pé se sobrepõem e só voltam para a linha 10 m à frente.
  Fazem o pit stop numa volta sorteada (80 km/h nos boxes, param no box da equipe, trocam para
  duro/médio). **Presos** (encostados no muro, rodados, sem avançar querendo andar — e sem carro
  logo à frente, para não confundir com tráfego): dão ré esterçando para apontar de volta à pista
  (até 3 vezes, cada vez mais longa); se não saírem, são levados de volta à pista num vão do
  tráfego (`tests/bot_recover_test.gd`).
  Usam os mesmos carros e a mesma física do jogador (sem retrovisores, mais leves). Um bot
  que perde uma roda abandona (DNF). Na corrida o reparo instantâneo (F) fica desligado.
  Com jogadores humanos: todos deixam mais espaço (folga maior atrás de você e uma faixa mais
  larga em volta), sem frear nem desviar instantâneo — a batida continua possível. Bots fácil e
  médio **respeitam ataques**: com você chegando por trás (até 25 m, mais rápido) ou lado a lado,
  abrem para o outro lado e tiram um pouco o pé (10% / 5%); o difícil defende a posição. Sob
  bandeira amarela ninguém dá passagem (`tests/bot_yield_test.gd`). Na corrida online os humanos
  de todos os aparelhos contam como jogadores para essas regras.
- **Pneus** (`scripts/car/tyre_model.gd`, um nó `Tyres` em cada carro; o desgaste roda a roda é
  do código nativo):
  - **Desgaste** por roda conforme a potência dissipada no contato — a carga do pneu × (quanto
    ele escorrega + o esforço pedido × a velocidade): frear e tracionar forte em alta, curva no
    limite, travar e patinar gastam mais, e o pneu mais carregado gasta mais — e o composto
    (macio ~55% mais rápido, duro ~32% mais devagar que o médio). O ritmo acompanha a
    **duração da corrida** (`race_scale`): **3 voltas 300%, 5 voltas 200%, 10 voltas ou mais
    100%** (em linha reta entre esses pontos), para um jogo de pneus durar uma fração parecida de
    qualquer corrida. No ritmo dos bots difíceis, numa corrida de 10 voltas, o médio gasta por
    volta (média dos quatro; entre parênteses o pneu mais exigido) 7,5% (10%) em Monza, 10% (12%)
    no Vale Real e 12% (15%) em Suzuka; quem escorrega e trava rodas gasta mais.
  - **Aderência pelo desgaste:** o pneu gasto perde até 26% (`WORN_GRIP_LOSS`, desgaste^1,6: 5% a
    menos com 35% de desgaste, 13% com 65%, 26% no fim). Dá para completar a volta com o pneu
    acabado, devagar.
  - **Temperatura** de cada pneu (`F1Car.tire_temp`, °C): esquenta com a mesma potência do
    desgaste e esfria para o ambiente (30 °C), mais depressa em velocidade; pneu novo sai do
    cobertor a 70 °C. Cada composto tem a sua **janela ideal** (macio 85–105, médio 90–112, duro
    92–118, intermediário 60–85, chuva 45–70), o quanto esquenta com o mesmo esforço e a sua
    inércia: no ritmo dos bots em Monza o macio rende o que tem em ~30 s, o médio em ~45 s e o
    duro só depois de mais de um minuto; o macio passa da janela fácil quando abusado e o duro
    pede direção forte para ficar nela. Esses tempos são os de uma corrida de 10 voltas ou mais:
    o **aquecimento acompanha a duração da corrida** (`warmup_rate` do nó `Tyres`, o mesmo
    multiplicador do desgaste, `race_scale`): numa corrida de 5 voltas o pneu que está **abaixo
    da janela** esquenta 2× mais depressa e numa de 3 voltas 3× (o reforço some nos últimos 8 °C
    antes da janela, `WARMUP_BLEND`), para ele não estar gasto quando enfim esquenta. Esfriar, e
    tudo o que acontece dentro e acima da janela, não muda: o pneu não perde o calor do cobertor
    mais depressa na largada nem superaquece mais. Medido em Monza com um bot de médios, corrida
    de 3 voltas: os quatro pneus entram na janela em ~30 s (antes ~50 s, e os dianteiros nem
    chegavam), com ~6% de desgaste em vez de ~12%; o desgaste por volta ficou igual. Dentro da
    janela a aderência é total; **frio**
    perde até 10% (a 40 °C abaixo) e **superaquecido** até 12% (a 30 °C acima), e acima da janela
    o pneu se gasta até 40% mais depressa. Dá para aquecer de propósito (zigue-zague, freadas e
    aceleradas fortes) e para poupar (sem escorregar, sem travar roda).
  - **HUD:** ao lado de cada pneu, o que resta (%) e a **temperatura**, na cor do medidor —
    **branco** gelado, **azul** frio, **amarelo** na janela ideal, **laranja** quente, **vermelho**
    superaquecido —, repetida num filete na borda do pneu.
  - **Rede:** o servidor simula e manda desgaste e temperatura no instantâneo (72 bytes por
    carro); o cliente roda o mesmo modelo no carro previsto.
  - **Bots:** param nos boxes numa fração da corrida conforme o composto de largada (macio:
    30–45%; médio: 45–65%), pondo duro (ou macio, com pouca corrida pela frente), e ajustam o
    ritmo à aderência que os pneus têm agora (frios na largada e depois do safety car, gastos no
    fim do jogo): `RaceManager._update_bot_tyres`, em degraus de 2,5%, pelo eixo pior.
  - Testes: `tests/tyre_model_test.gd`.
- **Clima e chuva** (`scripts/race/weather.gd`): o clima é uma opção ao lado do horário e do
  ambiente (corrida local, tela dividida, sala online e cada pista do torneio). **Padrão** = 10% de
  chance de chuva em qualquer corrida (`RAIN_CHANCE`); **Chuva** = chove da largada ao fim. Na
  Atlantis Abyss, na Sky Aerobase e na Rainbow Raceway nunca chove (`NO_RAIN`). O `RaceManager`
  sorteia uma vez por corrida (`_draw_weather`; online quem sorteia é o servidor e todos recebem o
  mesmo).
  - **Chuva que começa e para durante a corrida:** no padrão, quando o sorteio dá chuva ela não
    vale a corrida inteira. `Weather.timing` faz o plano `[início, fim]` em fração do percurso
    (pelo carro mais adiantado; no treino livre, sobre 10 min): começa entre 5% e 60% e, em metade
    das vezes, para depois de 20% a 45% do percurso (se isso ainda cai antes dos 95%); nas outras
    vai até a bandeirada. O clima de agora são três números do `RaceManager`: `rain` (está
    chovendo), `rain_level` (0 a 1: quanto chove — céu, riscos e som; vai ao máximo ou a zero em
    12 s, `RAIN_FADE`) e `wet` (0 a 1: quanto a pista está molhada — física de todos os carros,
    `F1Car.track_wet`, brilho do asfalto e spray; com chuva forte a pista fica toda molhada em
    ~33 s, e seca ~100 s depois de a chuva parar — dá mais ou menos uma volta para trocar o pneu
    de chuva, que na pista seca esquenta e acaba depressa: `WET_TIME`, `DRY_TIME`). A aderência de cada
    composto acompanha o `wet`; o pneu de chuva passa a valer a pena perto de 50% (`WET_LINE`).
    `_update_weather` anda isso a cada passo de física; `set_rain(true/false)` põe de uma vez
    (testes e capturas). Online o plano é só do servidor: o estado da prova leva `wx` = [chove,
    quanto chove, pista molhada] 5 vezes por segundo, o cliente acerta o dele por aí
    (`_net_weather`) e anda sozinho entre um estado e outro; `settings.rain` diz só que há chuva
    naquela corrida. Quando o tempo vira, cada piloto recebe o aviso (COMEÇOU A CHOVER / A CHUVA
    PAROU) e o pneu marcado para o próximo pit stop já muda (o de chuva, ou o de seco; ele pode
    escolher outro); no grid de uma corrida com chuva no plano aparece PREVISÃO DE CHUVA. O céu
    fecha e abre aos poucos (`Daylight.rain_amount`, em degraus de 1%, só luz, céu e neblina:
    `_apply_sky`) e o chão por `Daylight.set_wet`. O efeito de chuva (`scripts/world/rain_fx.gd`)
    é montado no carregamento de toda corrida com chuva no plano e fica invisível e calado até ela
    chegar (`level`, `wet`), para não travar na hora.
  - **Física** (`tyre_model.gd`, sem mexer na biblioteca nativa): na pista molhada a aderência de
    cada composto é multiplicada por `Weather.GRIP_WET` (macio 0,62, médio 0,61, duro 0,59, chuva
    1,12): os pneus de seco perdem quase 40% e não esquentam (a água esfria), e o **pneu de chuva**
    (composto `WET`, "Chuva", azul) fica com 0,87 da aderência de um médio no seco. No seco o pneu
    de chuva é o mais lento (0,78), esquenta 2,4× e se gasta 2,2× mais depressa (`DRY_HEAT`,
    `DRY_WEAR`); na pista molhada ele se gasta 0,55× (`WET_TRACK_WEAR`: dura mais ou menos como um
    duro no seco). O intermediário existe no modelo, mas não é oferecido ao jogador.
  - **Bots:** com chuva desde a largada, largam e param com o pneu de chuva; o ritmo sai do mesmo
    recálculo pela aderência (`_update_bot_tyres`), com até 5% de folga conforme a pista molha
    (`Weather.BOT_PACE`), porque com o pneu de chuva gasto eles erravam a freada da Parabolica. Em
    Monza, 3 voltas com 5 bots: a corrida na chuva levou de 5:58 a 6:24 e a seca de 5:41 a 6:19
    (`tests/rain_race_test.gd` e `tests/race_test.gd`). Quando o tempo vira no meio da corrida, o
    plano de parada do código nativo (uma parada só, na volta `pit_lap`) não basta: o
    `RaceManager` marca o composto certo e manda o bot ao box na próxima passagem pela entrada
    (`_review_weather_pits`, `_send_weather_pits`: põe o bot no modo de entrada, como o código
    nativo faz na volta planejada), inclusive quem já tinha parado. Com chuva vão buscar o pneu de
    chuva já (uma parte só na volta seguinte); sem chuva voltam ao de seco assim que a pista cai
    abaixo de 70% (`BOT_DRY_LINE`: macio, médio ou duro pelo que falta de corrida), todos na
    primeira passagem pela entrada — o pneu de chuva numa pista que seca esquenta e acaba em uma
    volta — e nunca na última volta. Enquanto andam com o pneu errado (de seco na pista molhada, de
    chuva na pista seca), o ritmo cai junto com a aderência, com a mesma folga (o perfil de
    velocidade desce até 0,4 da aderência de um médio no seco). Safety car, pit stop obrigatório e penalidades não mudam.
  - **Jogador:** quando chove desde a largada o carro já vem com o pneu de chuva (e o pit stop
    também) e o aviso CHUVA aparece no grid; no seco, um carro configurado com pneu de chuva larga
    de médio. O seletor de pneus diz o estado da pista (MOLHANDO, MOLHADA, SECANDO, SECA).
- **Seletor de pneus** (`scripts/ui/tyre_selector.gd`, um por HUD; o mesmo no grid e nos boxes),
  **na parte de baixo da tela**, no centro (`RaceModeHud.TYRE_SELECTOR_BOTTOM`; os avisos "AGUARDE
  AS LUZES APAGAREM", "BOXES · LIMITE 80 KM/H" e a distância até a vaga continuam em cima, com os
  tempos): quatro cartões (macio, médio, duro, chuva) com a cor do composto, a tecla, um aviso
  quando o composto não combina com o clima e a marca de esgotado. Em **torneio** cada cartão tem
  um **contador** grande com os jogos daquele composto que restam para o torneio inteiro ("×3";
  amarelo com um só, vermelho sem nenhum; o de chuva mostra o infinito), que pisca quando um jogo
  é gasto; fora de torneio os cartões dizem "sem limite". O cartão escolhido tem
  um marcador que desliza, pulsa ao trocar e treme quando o composto é recusado; os sons são
  sintetizados e baixos (`UiSounds.tyre_move`, `tyre_confirm`, `tyre_denied`). No **grid** (em
  qualquer modo) dá para trocar à vontade até as luzes apagarem (`RaceManager.choose_start_compound`);
  nos **boxes** ele escolhe o pneu do pit stop (`choose_pit_compound`). Teclado (1/2/3/4; o segundo
  jogador da tela dividida usa 8/9/0/−), mouse (clique no cartão) e controle (o analógico direito
  para a direita passa para o próximo cartão e para a esquerda volta ao anterior, um por movimento
  — `RaceManager.stick_side`, com folga entre apertar e soltar; o botão da câmera continua
  trocando a câmera).
- **Pneus limitados no torneio** (`scripts/net/tyre_stock.gd`): num torneio de N pistas cada
  piloto tem N jogos de macio, N de médio e N de duro para o torneio todo; o que sobra vale nas
  pistas seguintes e o pneu de chuva não tem limite. Um jogo é gasto **quando as luzes apagam** (o
  composto que está no carro, `_start_sets`) e a cada jogo novo num pit stop (`_spend_set`).
  Composto sem jogos aparece como ESGOTADO e é recusado. Com os três esgotados sobra um **jogo de
  médios usado**, que começa com 40% de desgaste e pode ser usado quantas vezes for preciso
  (ninguém fica sem opção). Fora de torneio não há limite. O saldo fica no servidor, por conta
  (`Tournament.tyres_of`, dentro do estado do torneio da sala: sobrevive a sair e voltar), vai para
  o cliente na largada (`settings.tyres`) e a cada gasto (evento `tyres`); a corrida trabalha numa
  cópia e o servidor só grava o que sobrou quando ela termina (recomeçar a corrida por votação
  devolve os jogos). Quem entra no torneio pelo meio recebe um jogo de cada por pista que falta. Os
  bots não têm estoque: a estratégia deles usa no máximo um jogo de cada composto por corrida.
  - Testes: `tests/weather_test.gd`, `tests/tyre_grid_test.gd`, `tests/rain_race_test.gd` e a parte
    de torneio do `tests/tournament_test.gd`.
- **Boxes:** a entrada fica logo depois da Parabolica; o retângulo da sua vaga ganha uma borda
  luminosa discreta (linha no chão e um véu baixo pulsando, `shaders/track/pit_box_glow.gdshader`); pare na
  vaga para o pit stop (sorteado entre 2 e 4 s a cada parada; só passa disso quando **falta alguma
  peça** no carro, arrancada numa batida — `CarDamage.missing_parts` —, e aí soma 5 s para
  recolocá-la, `RaceManager.PART_SWAP_TIME`, ou os 6 s do `RaceControl` quando o carro foi levado ao
  box depois da batida; peça só amassada é consertada dentro do tempo normal; ao sair aparece
  "PIT STOP 2,8 s"); 1/2/3/4 escolhem o composto no seletor de pneus. Os bots também param
  de 2 a 4 s (e somam os mesmos 5 s se faltar peça). O chão da área de trabalho dos boxes (da linha tracejada até as garagens, ao longo
  do prédio) é de **cimento polido**, como na F1 de verdade, com as juntas das placas e só o
  contorno branco de cada vaga (não é mais pintado na cor da equipe); a pista dos boxes continua
  de asfalto. O cimento entra **no lugar** do asfalto naquela faixa, na mesma superfície e com
  colisão (`TrackRoad._concrete_strip`, piso "PitConcrete", `TrackMaterials.surface("concrete")`);
  as juntas são pedaços da própria malha. (Uma malha de cimento por cima do asfalto, na mesma
  altura, brigava com ele por profundidade e aparecia em retalhos.)
- **Equipe de pit stop** (`scripts/race/pit_crew.gd`): 21 pessoas por carro, como numa parada de
  verdade: 12 nos pneus (por roda, o pistoleiro ajoelhado, quem tira o pneu velho e quem põe o
  novo), macaco dianteiro e traseiro, 2 de reserva dos macacos, 2 estabilizando o carro pelos
  lados, 2 no ajuste da asa dianteira e o da **placa** (pirulito), que fica de lado para o carro, um pouco de trás
  (do lado das garagens) e segura a haste na horizontal, com a placa na frente do piloto: face
  vermelha "FREIO" durante a parada inteira; a haste só gira para a face verde "1ª" e sobe na
  hora em que o carro é liberado de fato (`release()`; um bot pode ficar esperando a pista dos
  boxes ficar livre, e até lá a placa continua vermelha e baixada: `SIGN_HOLD`, `sign_green()`). A haste é desenhada pelas duas palmas de quem segura.
  - **Sempre no box**: as equipes de todos os carros são montadas no começo (uma por passo de
    física) e ficam a corrida inteira no box, já em posição, com o lugar do carro livre (o do
    macaco traseiro espera de lado, porque o carro entra por trás). Ninguém aparece nem some.
    Fases: pronta → trabalho → segura → abre caminho → fora do caminho até o carro se afastar 9 m →
    volta à posição → pronta.
  - **Uniforme nas cores da equipe**: `assets/driver/skin_crew.png` é uma máscara (vermelho = cor 1
    do carro, verde = cor 2, azul = cor 3, o resto escuro) e o shader põe as três cores do carro
    (`CarConfig.primary_color`, `secondary_color`, `accent_color`): macacão na cor 1, faixas e
    painéis na cor 2, frisos, dorso das luvas e faixa das botas na cor 3.
  - **Sombreado** (`shaders/car/driver_skin.gdshader`, o mesmo do piloto): sem contorno
    (`ROUGHNESS = 1` marca "sem contorno" para o `outline_post`; a viseira usa `ROUGHNESS = 0`),
    luz de tecido em duas faixas com passagem macia, luz de borda, brilho recortado no capacete e
    a sombra das dobras, que vem na cor de vértice (`bake_cavity`: virilha, axilas, vincos) e dos
    vincos desenhados na skin (cotovelo, joelho, tornozelo, cintura, axila).
  - **Animações** (`gun`, `tyre_off`, `tyre_on`, `jack_front`, `jack_rear`, `steady`, `wing`,
    `lollipop`, `spare`, mais as espelhadas `tyre_off_m`, `jack_front_m` e `jack_rear_m` para quem
    trabalha do outro lado; feitas por alvos e IK em `blender/build_racers.py`), todas com os
    mesmos tempos: 0 = pronto; 0 a 2,0 s o serviço; 2,0 a 3,0 s quem está na frente do carro sai
    do caminho (o do macaco dianteiro baixa o carro e sai 1,75 m para o lado das garagens levando
    o macaco) — esse trecho todo é tocado na velocidade que faz ele acabar 0,1 s antes da
    liberação, então o caminho já está aberto quando o carro sai; 3,0 a 4,0 s a liberação (placa
    levantada); 4,0 a 6,3 s a volta (a pose final é igual à do tempo 0). Quem anda usa o
    **andador de passos** (`Crew.steps`): cada pé fica plantado até se afastar do lugar dele em
    relação ao corpo e então dá um passo com arco, um pé de cada vez. Os alvos são interpolados
    por uma cúbica monótona, o IK é resolvido em todos os quadros, a cabeça e o tronco chegam um
    pouco depois das mãos e há uma respiração por cima. O bake avisa quando a mão não alcança o
    alvo de uma pose (`AVISO: ... a mão fica a até N mm do alvo`): era o que deixava pneus e
    ferramentas "flutuando". No jogo: interpolação cúbica entre as chaves, respiração e balanço
    enquanto esperam (só a até 55 m da câmera) e as cabeças acompanhando o carro que vem
    chegando. A importação de `pit_crew.glb` tem a redução de chaves desligada
    (`optimizer/enabled=false`).
  - **Troca dos pneus**: em cada roda o pistoleiro fica em ângulo (55°), do lado de trás e a 1,15 m da porca, com a parafusadeira de haste longa (ao recuar joga o corpo para trás e a haste sai do caminho do pneu; o som dela, `assets/audio/car/wheel_gun.wav`, feito por `tools/generate_pit_sounds.py`, toca ao soltar e ao apertar a porca: um silvo agudo que dispara de ~900 Hz a ~2,7 kHz, rasgado por 66 marteladas por segundo e cortado de uma vez, em 0,3 s); quem tira o
    pneu fica agachado de frente para a roda, com as palmas na banda do pneu (uma de cada lado, a
    0,36 m do centro), puxa-o para fora do cubo, levanta e sai pelo outro lado; quem põe espera
    1,25 m atrás com o pneu novo, entra pela vaga que abriu, alinha, encaixa, segura enquanto a
    pistola aperta e recua. O pneu carregado fica sempre entre as palmas de quem segura (centro
    no meio delas, de frente para a pessoa) e, ao sair do cubo e ao entrar nele, parte e chega
    exatamente na roda do carro (o novo só vai das mãos para o cubo depois de as mãos chegarem lá, em 0,08 s); a roda do carro some e volta nesses dois
    instantes (os nós da roda do carro são buscados na hora: o conserto e a troca de peças os
    recriam, e com a referência guardada a roda não sumia e o jogo travava na parada seguinte a
    um conserto). Depois da saída o pneu velho é posto no chão, onde fica até a parada seguinte.
  - **Macacos**: andam com quem opera (a travessa do cabo passa pelas duas palmas), entram
    debaixo do bico e da traseira (quem opera fica a 0,7 e 0,6 m do carro; o de trás espera de
    lado e entra em 0,45 s) e levantam a carroceria 4,5 cm antes de os pneus saírem, até o
    serviço acabar.
  - **Ninguém em cima de ninguém**: `tests/capture_pit_crew.gd` mede, a cada quadro do ciclo
    inteiro, a menor distância no chão entre o tronco (quadril, cabeça) de cada par da equipe e
    entre os pés, e lista os pares com tronco a menos de 0,45 m. Os lugares (pistoleiro afastado,
    placa vindo de lado e de trás, estabilizadores em z = -0,4, reservas e ajustadores da asa
    mais à frente) e os caminhos de saída foram acertados por essa medição.
  - **Estabilizadores**: as palmas ficam em cima da carroceria. A equipe mede a lateral do carro
    pelas malhas das peças (sidepods, chassi, capô, assoalho; guardado por combinação de peças),
    para a 0,5 m da borda e um `TwoBoneIK3D` leva os pulsos a alvos presos ao carro (7 cm para
    dentro da borda, na altura da superfície) enquanto seguram; as mãos sobem com o carro nos
    macacos.
  - **Chão**: a equipe fica em pé na altura do piso do box (não na do carro) e a montagem das
    animações avisa quando joelho, tornozelo, pé, pulso ou mão passam para baixo do chão
    (`AVISO: ... fica N mm abaixo do chão`); o pistoleiro foi reposado por esse aviso.
  - **Ritmo**: as chaves das animações são gravadas a 30 quadros por segundo e o Blender exportava
    a cena nos 24 de fábrica: tudo tocava 25% mais devagar que o planejado e o pneu novo só
    chegava ao cubo 0,4 s depois de o jogo passá-lo para o carro (parecia sumir). A exportação
    agora usa os mesmos 30; a sonda mede as mãos a 2 mm do cubo no instante da troca. As figuras planas
    antigas dos mecânicos nas garagens saíram. Sem janela (servidor, testes) não há equipe.
- **Penalidades** (iguais para todos; as do jogador aparecem num banner grande na lateral):
  limites de pista (todas as rodas fora do asfalto/zebra: 3 avisos, depois +5 s por infração),
  cortar a pista e ganhar vantagem (+5 s), colisão causada — quem bate por trás e mais rápido —
  (+5 s, ou +10 s se forte), largada queimada (+10 s), mais de 80 km/h nos boxes (+5 s), pit stop
  obrigatório não cumprido (desclassificação). Contramão gera aviso.
- **HUD da corrida:** classificação no canto superior esquerdo em páginas de 5 (PgUp/PgDn; se você
  não está na página, a 5ª linha mostra você), com intervalo para o da frente, composto, BOX,
  penalidades e um relógio roxo em quem tem a volta mais rápida; minimapa no canto superior
  direito; no centro, a posição, o **tempo da volta em destaque** (ao fechar uma volta, o tempo
  dela fica grande por 5 s: roxo se é a mais rápida da corrida, verde se é o seu recorde, amarelo
  nos outros casos, com a diferença para o seu melhor), última e melhor volta, a linha **VOLTA MAIS
  RÁPIDA · piloto · tempo** (pisca em roxo quando alguém bate o recorde) e o status do pit.
- **DRS** (escolhido ao criar a corrida — Jogar solo ou ajustes da sala): **livre** ou **só a até
  1 s do carro da frente** (tempo nas marcas de progresso, as mesmas dos intervalos; o líder e quem
  está nos boxes não têm). Com a regra, o "DRS" do painel fica destacado quando está disponível e
  apagado quando não está, e aparece **"DRS LIBERADO"** no centro da tela quando passa a valer.
  No painel o DRS é uma **plaqueta inclinada**: riscada sem permissão, contornada quando
  permitido, **pulsando em ciano com uma luz correndo** quando dá para abrir agora e cheia em
  verde aberto. Quando passa a dar para abrir numa reta (permitido, acima de 80 km/h, sem frear,
  pé embaixo e volante quase reto por 0,35 s) toca um **bipe duplo** e sobe por cima do painel a
  faixa **"DRS ››› DISPONÍVEL"** (no máximo a cada 5 s); ao abrir, a faixa vira **"DRS ABERTO"**.
- **Alertas sonoros discretos** (`scripts/ui/hud_alerts.gd`, sons sintetizados por
  `tools/generate_alert_sounds.py` em `assets/audio/ui/`): o bipe do DRS disponível, quatro
  sininhos quando o jogador faz a **volta mais rápida da corrida** e três tons subindo quando a
  **bateria fica totalmente cheia** (só depois de ter caído abaixo de 90%)
  (`tests/hud_alerts_test.gd`).
- **Nome dos outros jogadores** (`scripts/ui/name_tags.gd`, só corridas em rede): um rótulo com o
  nome e a cor do carro aparece acima do carro de outro jogador (nunca bot, nunca o próprio)
  quando ele está a **menos de 2 s** na pista, na frente ou atrás — a distância pela pista
  dividida pela velocidade de quem vem atrás —, sumindo aos poucos ao passar disso. O rótulo não
  tem fundo: as letras levam um **contorno escuro** (`draw_string_outline`) para o contraste, com o
  ponto da cor do carro ao lado.
- **Devolver a posição:** ganhar uma posição de forma irregular — ultrapassar sob bandeira amarela
  ou passar alguém por fora da pista — mostra **"DEVOLVA A POSIÇÃO PARA XXX"** com contagem de 12 s;
  deixando o carro passar, fica sem penalidade ("POSIÇÃO DEVOLVIDA"); senão, +5 s. Vale para o
  jogador (os bots são punidos na hora) (`tests/give_back_test.gd`). No online o servidor decide (`tests/drs_rule_test.gd`).
- **Vácuo** (`scripts/race/slipstream.gd`): atrás de outro carro, a mais de ~80 km/h, há uma faixa
  no rastro dele onde o **arrasto aerodinâmico some** — total colado (3–14 m) e no centro, sumindo
  até 42 m e para os lados (a faixa abre um pouco com a distância). Vale para todos (bots e
  online; o servidor calcula). Pista visual, **só no carro da frente**
  (`scripts/race/slipstream_fx.gd` + `shaders/track/slipstream_wind.gdshader`): fitas de ar
  contornam a carroceria dele, um pouco para fora da silhueta, e se soltam para trás abrindo de
  leve, com um rastro torcido em cada ponta da asa traseira e traços de luz correndo para trás;
  mais fortes e numerosas quanto maior o vácuo. Nada chega ao carro de trás: a cauda tem no máximo
  4,2 m e encolhe até sumir quando ele cola (fica sempre a 0,8 m do bico). A malha é feita uma vez
  no espaço do carro e o shader vira as fitas para a câmera e anima; por quadro só mudam a posição
  e dois uniforms. Além disso as linhas de velocidade ficam azuladas e o painel
  mostra "VÁCUO" aceso no lugar do câmbio (`tests/slipstream_test.gd`:
  em roda livre a 250 km/h o carro perde 28 km/h em 1 s sozinho e 11 km/h no vácuo).
- **Ultrapassagem** (`scripts/ui/overtake_fx.gd`, um por HUD): quando o jogador passa outro carro
  na pista a **torcida vibra** — uma das gravações da plateia, sem posição, no canal `Crowd`, com
  o volume subindo em 0,35 s, ficando 0,8 s e caindo aos poucos em 3,4 s — e as **bordas da tela
  ganham um gradiente verde** suave que some em 1,8 s. Só vale ultrapassagem de verdade: os dois
  carros a até 32 m um do outro, o jogador acima de 40 km/h, o outro fora dos boxes e ainda na
  corrida; ganhar a posição de quem parou, bateu longe ou entrou nos boxes não comemora. Há um
  intervalo mínimo entre comemorações (2,5 s) e por rival (10 s), para a posição que vai e volta
  lado a lado não repetir.
- **Volta de aquecimento** (`scripts/race/formation_lap.gd`; opção "Volta de aquecimento" no Jogar
  solo, no menu da corrida e na sala online — `RaceSettings.formation_lap`, `formation` nos
  ajustes da sala; desligada por padrão): antes da largada os carros saem em fila, na ordem do
  grid, de **650 m antes das vagas** (no máximo 42% da pista), andam devagar e a volta **sempre
  acaba na linha de largada**, cada um na sua vaga; só então vêm a apresentação dos carros e o
  semáforo de sempre. Estado
  `RaceManager.State.FORMATION`. Serve para aquecer os pneus: nela o pneu **esquenta 3× mais
  depressa** (`TYRES.FORMATION_HEAT`, até o topo da janela ideal: patinar não o superaquece) e
  **não se gasta** (`F1Car.formation` → `tyre_wear_rate` 0). O seletor de pneus fica aberto, como
  no grid (trocar de composto põe um jogo novo, frio). As regras são garantidas pelo jogo, sem
  penalidade: **limite de 80 km/h** (o limitador fica ligado e a velocidade é cortada acima dele),
  **ninguém segura ninguém** (nessa volta os carros se atravessam, sem colisão entre eles; um
  jogador lento — o da pole, por exemplo — não freia os bots nem os outros jogadores que vêm
  atrás; só os bots guardam 6,5 m do bot da frente, e o jogador não passa um bot) e **ir até a
  vaga** (perto dela o limite cai; parado dentro dela OU chegando à altura dela, mesmo andando,
  torto ou na outra coluna, o carro é colocado na vaga, de frente para a pista, e preso; a vaga
  fica marcada no chão e o HUD mostra quantos metros faltam). Só quem não chegou até o fim — 20 s
  depois de todos os outros estarem nas vagas (ou 110 s no total) — é levado para a vaga. No
  online o cliente põe o próprio carro na vaga, parado e de frente, assim que a volta acaba
  (`NetPrediction.reset_to`; a correção aos poucos da predição podia deixá-lo torto por um
  tempo), e os carros dos outros não colidem com o dele durante a volta. Os bots vão "nos
  trilhos" (seguem a pista na coluna da vaga, a 76 km/h, respeitando o bot da frente, e freiam
  até parar; os pneus deles chegam ao começo da janela).
  O trilho é seguido pela **velocidade** do carro (apontada para um ponto 8 m à frente, com o giro
  acompanhando) e o corte de velocidade do jogador **tira a tração do motor** antes de frear
  (`F1Car.damage_power`): reposicionar o carro a cada passo fazia a suspensão regravar as rodas
  (pneus tremendo), e frear com o motor empurrando fazia as rodas patinarem o tempo todo. Na
  volta o pneu **não esfria** e, abaixo da janela, ganha um pouco de calor só de rodar
  (`TYRES.FORMATION_ROLL`): quem anda reto chega morno (uns 76 °C), quem faz zigue-zague e freia
  chega na janela.
  **Pneus guardados:** no fim da volta o composto e a temperatura de cada carro ficam guardados
  (`RaceManager.formation_saved`, por sala no servidor). Se a corrida **recomeça** (Reiniciar /
  Correr de novo; online, a votação de recomeçar), ela larga **direto do grid**, sem repetir a
  volta, com esses pneus (mesma pista e mesmo clima; um reinício no meio da volta a refaz).
  Online roda no servidor (`RaceManager.net_go`, evento `formation` com a vaga de cada carro) e
  vale também na tela dividida e depois da classificatória. Para os pneus dianteiros esquentarem
  é preciso fazer zigue-zague: em linha reta a 80 km/h eles esfriam.
- **Desistir da corrida:** depois que o primeiro recebeu a bandeirada, a pausa (Esc / Start) de
  quem ainda corre tem **"Desistir da corrida"** (`RaceManager.can_give_up` / `give_up`): o
  jogador termina ali, classificado com as voltas que completou (como quem leva volta), o carro
  sai da pista e vem o resultado — sem precisar fechar a última volta. Online vai pelo comando
  `give_up` (o servidor confere); na tela dividida desiste quem ainda corre deste computador
  (`tests/give_up_test.gd`).
- **Fim da corrida:** nas telas de resultado o **som dos motores cai para 10%**
  (`GameSettings.set_engine_duck`, por cima do volume das configurações, com passagem de 0,5 s)
  e volta em "Continuar dirigindo", em "Assistir" e ao sair. O pódio e o resultado têm o botão
  **Assistir** enquanto há carros correndo: abre o modo espectador num carro que ainda não
  terminou (`RaceModeHud.watch_others`); ao sair do modo (F6) o resultado volta.
- **Classificatória** (`scripts/race/qualifying.gd`; escolhida no Jogar solo, no menu da corrida e
  na sala online): sem, 1, 2 ou 3 voltas cronometradas ou **voltas livres** até o tempo acabar, com
  ou sem colisão entre os carros, **tempo limite** (Automático, 3, 5, 10 ou 15 min; voltas livres
  no automático = 10 min) e a opção **"infração anula a volta"**. **Sempre há um tempo limite:** o
  "Automático" (`Qualifying.auto_limit`) é a volta de saída + as voltas cronometradas a ~137 km/h
  de média + 45 s, em blocos de 30 s (Monza com 1 volta: 6 min; Mônaco: 4 min); online o servidor
  manda esse relógio para todos. Os carros saem espalhados
  pela pista, fazem a volta de saída e as cronometradas; vale a melhor volta válida. Com a opção
  ligada, sair da pista (as quatro rodas além da borda e da zebra) ou levar qualquer penalidade
  **anula a volta** (sem somar segundos); desligada, as infrações não têm efeito na classificatória.
  Ir rápido ao box recomeça como volta de saída. O HUD mostra o **tempo restante**; quando acaba,
  **a sessão acaba na hora**, mesmo com alguém no meio de uma volta (ela não vale: fica a melhor
  volta que a pessoa já tinha) — um piloto parado ou perdido não segura mais a sala. No fim o grid é a ordem das melhores voltas (sem tempo larga atrás), os carros são
  consertados e a corrida larga do zero (`tests/qualifying_test.gd`, `tests/qualifying_time_test.gd`).
- **Pausa na largada:** pausar com o semáforo acendendo congela a sequência; ao voltar ela continua
  (`tests/start_pause_test.gd`).
- **Pausa congela tudo:** com o jogo pausado nenhum som da pista toca (motores, chuva, rádio, semáforo)
  e a música para junto, voltando de onde estava (`MusicPlayer._process`; a tela de carregamento, que
  também pausa a árvore, não para a música). Na corrida online, a pausa aprovada por votação pausa a
  árvore também no cliente (`RaceManager._apply_net_pause`, `net_hold`): carros, sons, efeitos e
  música param junto com o servidor; os menus (pausa, boxes, configurações), que em rede não pausam,
  não a desfazem ao fechar, e o relógio da pausa anda pelo `NetRaceClient` (`tick_pause`)
  (`tests/pause_all_test.gd`).
- **Boxes:** os bots fazem fila indiana na pista dos boxes e esperam qualquer carro que esteja no
  caminho que vão fazer (na faixa rápida, entrando ou saindo de uma vaga, ou parado na vaga perto
  da sua, humanos inclusive); só passam para a faixa da vaga nos últimos 18 m (antes passavam por
  cima das vagas vizinhas) e só saem do box quando ninguém vem avançando pela faixa rápida.
  Enroscados saindo do box são postos na faixa rápida logo à frente. Numa corrida de 3 voltas os
  toques nos boxes caíram de 7 para 0 (`tests/race_test.gd` mede toques nos boxes, ultrapassagens,
  colisões punidas, ré e voltas à pista).
- **Colisões no box** (Jogar solo, menu da corrida e sala online; **desligadas por padrão**): desligadas,
  nenhum carro — jogador e humanos online inclusive — colide com outro enquanto um dos dois está
  nos boxes (a menos de 40 m); voltam a colidir quando os dois saem e se afastam. Os bots já se
  atravessam entre si nos boxes sempre (`RaceManagerCore.update_pit_ghosts`, `pit_collisions`;
  online o cliente faz o mesmo com o carro previsto). `tests/pit_collisions_test.gd`.
- `tests/race_test.gd` roda uma corrida inteira sem janela (o jogador também pilotado por bot) e
  confere que todos terminam e fazem o pit; `tests/capture_race.gd` gera capturas do HUD.

## Economia: loja, roletas, galeria e estúdio

**Molde da skin e as peças novas** (`CarSkinTemplate`): o molde é sempre o carro com as peças que estão
nele; a camada de linhas mostra, em cinza listrado, onde ficam as peças pintáveis de todos os body kits
que não estão no carro (`_coverage`: os carros de cada kit juntos, em branco). Como a skin é projetada
pela posição em cada vista, pintar também essa área faz a mesma skin servir com qualquer peça.

Mesmo modelo de negócio do Pokeru (nada se vende por dinheiro real; o gacha é o sumidouro da moeda
e a meta de longo prazo). Catálogo e regras em `scripts/economy/shop_catalog.gd`; perfil do jogador
(autoload `Profile`, `scripts/economy/player_profile.gd`) salvo em `user://profile.cfg`.

- **Moeda:** créditos. Conta nova: 10.000. Corrida: 200 / 300 / 400 créditos por volta completada
  (bots fácil / médio / difícil; mista 300), ou seja 2.000 / 3.000 / 4.000 em 10 voltas; abandono recebe
  metade (online, sair depois que os três primeiros chegaram recebe inteiro), desclassificado e treino livre não recebem. O resultado mostra quanto entrou.
- **Ticket = um giro** numa roleta, 2.500 créditos. Sem estoque, sem pacote, sem giro de 10, sem
  desconto. Duas roletas temáticas e sem sobreposição, com **peças, decalques, as cores de luz
  (brilho do boost e neon), auras, efeitos extras e buzinas**: **Neon** (asas leves, bico, sidepods; sakura,
  asas, cometa, coração, onda, listras, raio; boost Hiperluz, Gelo, Rosa choque, Violeta; neon
  Aurora, Ciano, Sakura; auras Raios no chão, Pétalas de sakura, Arco-íris, Estrelinhas, Bolhas de
  sabão e Flocos de neve; o efeito extra Raios; a Buzina clássica) e
  **Dragão** (id `inferno`, o nome antigo, que fica nos perfis e no servidor; asas traseiras, barbatana, rodas raiadas; chamas, garras, logo S, xadrez, shuriken,
  faixas duplas; boost Chama solar, Rubi, Ouro; neon Lava, Âmbar, Carmesim, Violeta; partículas
  Fogo no chão, Brasas, Chuva de moedas e Fumaça colorida; o efeito extra Fogo de escapamento; a
  Buzina a ar), 77 e 78 itens.
  Peças: as dos oito kits (veja "O carro") se dividem entre as duas roletas, de modo que montar
  um kit inteiro pede girar as duas; as exclusivas (Estelar) só saem como prêmio.
- **Sorteio:** um degrau de raridade com fatia fixa e, dentro dele, uma peça com chance igual. Sem
  pity nem garantia. Gerador criptográfico (`Crypto`), e a loja mostra a mesma tabela que o sorteio
  usa.

| Raridade | Fatia | Itens (Neon / Dragão) | Chance de cada (Neon / Dragão) | Repetida devolve |
|---|---|---|---|---|
| Lendário | 2,5% | 9 / 10 | 0,28% / 0,25% | 3.600 a 4.680 |
| Épico | 6% | 13 / 19 | 0,46% / 0,32% | 2.100 a 2.730 |
| Raro | 10% | 21 / 18 | 0,48% / 0,56% | 1.350 a 1.755 |
| Incomum | 26% | 17 / 15 | 1,53% / 1,73% | 900 a 1.170 |
| Comum | 55,5% | 11 / 10 | 5,05% / 5,55% | 600 a 780 |

- **Tickets ganhos:** a roleta do vencedor (online) pode dar um ticket; na loja aparece "USAR TICKET"
  em cada roleta, um giro sem gastar créditos (`Profile.tickets`, `spin(roleta, true)`; online o
  servidor confere e gasta).
- **Exclusivos** (roleta `exclusive`, oculta: `ShopCatalog.is_hidden`, fora da loja e das chances):
  só saem como prêmio — roleta do vencedor, prêmio da semana das missões e conquistas. São a
  **asa traseira Estelar** e o **bico Estelar** (ids `royal` e `lance`), os títulos
  **Tempestade**, **Fantasma** e **Soberano do Céu** (`ShopCatalog.EXCLUSIVE_POOL`) e o som
  **Sirene** (só pela conquista Interceptor). `Profile.grant_item` entrega (repetido
  vira créditos) e `pick_exclusive` sorteia um que a conta ainda não tem. A Galeria mostra a Sirene
  (aba "Sons") e os títulos (aba "Títulos") com "prêmio exclusivo" no lugar da chance.
- **Ícones e banners do card de jogador** (tipos `icon` e `banner`): 8 ícones e 6 ou 7 banners em
  cada roleta da loja, de comum a lendário (Diamante e Aurora na Neon; Olho de dragão e Magma na
  Dragão), mais o Capacete e a Grade neon que vêm com a conta. A arte vem das sprite sheets de
  ícones (ver "Ícones e sprite sheets" abaixo; `scripts/ui/card_art.gd`, com o desenho em código de
  antes como reserva); a Galeria ganhou as abas "Ícones do card" e "Banners do card", e
  EQUIPAR põe o item no card (`Profile.equip_card`, só o que a conta tem). Ver "Card de jogador" no
  Multiplayer.
- **Faíscas de titânio aposentadas** (`ShopCatalog.RETIRED`): viraram efeito de todo carro (abaixo);
  quem tinha recebe 780 créditos uma vez (carregar o perfil não grava: a troca vai para o arquivo
  na próxima gravação, e até lá cada carga devolve o mesmo valor).
- **Som do giro** (`scripts/audio/ui_sounds.gd`, gerado por código): um "toc" macio de lingueta de plástico a cada
  cartão que passa pelo marcador (no máximo 20 por segundo no começo, mais grave ao desacelerar) e
  um arpejo de sino quando o prêmio aparece (uma nota a mais no raro e no lendário).
- **Prêmio novo** (algo que a conta ainda não tinha): chuva de confetes (`scripts/ui/confetti.gd`,
  dois canhões nos cantos, com a cor da raridade) e, logo depois do arpejo, um brilho suave no som
  (`UiSounds.discovery`: acorde de dó com sétima e nona entrando nota a nota e três pingos agudos
  baixinhos). Repetidas não têm.
- **Repetida vira créditos:** 30% do preço de tabela; o giro nunca sai vazio. Um lendário
  específico custa em média 240 giros (600 mil créditos).
- **O que se coleciona:** peças de desempenho (asas, bico, sidepods, cobertura, rodas raiadas:
  trocam aderência por velocidade, nunca melhores em tudo), decalques, as cores do **brilho do
  boost** e do **neon** (`ShopCatalog.GACHA_COLORS`: só se equipa cor ganha) as **auras**
  (rastros de partículas, tipo `trail`, um equipado por vez, ou nenhum), os **efeitos extras** (tipo
  `fx`: fogo de escapamento e raios, que aparecem nas trocas de marcha e no limite do giro; um equipado
  por vez, ou nenhum, na cor escolhida entre as opções de `ShopCatalog.FX_COLORS`) e os **sons** do
  pedir passagem (tipo `signal`: as duas buzinas; a Sirene é exclusiva). Vêm com a conta, fora
  do sorteio: todas as peças padrão, os decalques Estrela e Disco de número e o boost Ciano. Conta
  nova não tem neon (desligado até ganhar um).
- **Cores livres:** pintura (3 cores), capacete, macacão e rodas são de graça e com qualquer cor
  (seletor de cor e sugestões). As 25 pinturas prontas (`ShopCatalog.PAINTS`) aplicam as 3 cores
  de uma vez; a pintura equipada é a que bate com as cores (ou nenhuma).
- **Minhas pinturas** (aba Pinturas do Estúdio): salva a combinação atual — 3 cores, esquema e
  acabamento — com um nome (mesmo nome substitui, até 24), aplica e apaga. Ficam no aparelho, fora do
  perfil (`user://paint_presets.cfg`, `PlayerProfile.custom_paints`), e valem offline e online.
- **Peças** (aba do Estúdio e da Galeria): separadas por categoria (bico, asas, sidepods, cobertura,
  halo, retrovisores, rodas), com quantas a conta tem de cada; o efeito principal fica no canto do
  cartão. A arte do cartão (e a do giro da loja) é a **silhueta branca da peça**
  (`scripts/economy/part_silhouette.gd`): a peça é desenhada uma vez numa SubViewport de fundo
  transparente, toda branca, na vista que mais diferencia as variantes (bico e sidepods de cima ou
  de lado, asas de frente/de trás, cobertura de lado, rodas só a face de fora) e fica em cache;
  todas saem em ~0,6 s, juntas, na primeira vez que a aba abre. Sem placa de vídeo (headless) o
  cartão mostra o nome do lugar. Conferência: `tests/part_silhouette_probe.gd`.
- **Esquemas de pintura** (aba do Estúdio, grátis; `CarConfig.PAINT_SCHEMES`): como as 3 cores se
  dividem pela carroceria. Clássico (as cores nas peças como o modelo foi pintado), Dois tons
  (cima/baixo com filete), Faixas de corrida, Diagonal, Flechas (chevrons), Degradê (frente → trás),
  Metades (esquerda/direita), Relâmpago (zigue-zague), Ondas, Camuflagem, Pontas (bico e asas) e
  Faixa lateral. A pintura é o shader `shaders/car/car_paint.gdshader` (toon, com os acabamentos
  como parâmetros): como todas as malhas da carroceria ficam no espaço do carro, a posição de cada
  ponto decide a cor (bordas suavizadas em ~1 pixel); rodas, volante, piloto e flap do DRS usam a
  variante `#plain` (cor do slot, para o desenho não "andar" quando giram). As prévias do Estúdio
  (carro de lado e de cima, nas cores atuais) usam as mesmas contas em `CarLivery.scheme_weights`.
  Os bots têm um esquema por equipe.
- **Acabamento** (aba do Estúdio, grátis): pintura brilhante, metálica (flocos + verniz),
  perolada (borda iridescente + verniz), acetinada, fosca ou cromada; rodas polidas, cromadas,
  acetinadas ou foscas (`CarLivery.apply_paint_finish`, shader `car_rim` com reflexo e rugosidade
  por acabamento; na pintura, `CarLivery.PAINT_FINISH_PARAMS` → parâmetros do shader `car_paint`).
- **Piloto** (aba PILOTO da garagem, `scripts/economy/pilot_panel.gd`): a tela de personalização
  do piloto. Ele aparece em pé ao lado do carro (`MainMenu.show_pilot`, com a câmera nele) e cada
  clique equipa na hora. Três seções:
  - *Piloto*: quem pilota (Piloto ou Pilota, os dois modelos);
  - *Capacete*: **formato** (Liso, Orelhas de gatinho, Orelhas de coelho, Chifres, Viking,
    Gladiador, Moicano, Unicórnio, Auréola, Coroa), **desenho** (Clássico, Faixa central, Metades,
    Chamas, Estrelas, Quadriculado, Anéis, Raio, Gomos) e **cor**;
  - *Macacão*: **desenho** (Clássico, Faixas, Bicolor, Flechas, Chamas, Estrelas, Camuflagem,
    Quadriculado, Raio, Furtivo) e **cor**. O desenho troca só a pintura da roupa.
  O seletor de cor livre (capacete e macacão) muda o piloto ao vivo e a tela só é refeita depois
  que ele fecha, no quadro seguinte (refazer a tela de dentro do sinal de fechamento tirava o
  botão da árvore no meio do fechamento da janela dele e derrubava o jogo:
  `tests/pilot_color_test.gd`).
  Tudo vem com o jogo (`CarPartCatalog.LOOK_SLOTS`, slots gratuitos fora da loja e das roletas) e
  viaja com as peças do carro (`CarConfig.parts`, perfil e rede; um servidor antigo descarta os
  slots que não conhece, então os outros jogadores só veem depois de o servidor ser atualizado).
  Os **desenhos** são máscaras RGB em `assets/driver/designs/` (`tools/generate_driver_skin.py`:
  vermelho = a cor do capacete ou do macacão, verde = cor 2 do carro, azul = cor 3; o shader
  `driver_skin` troca pelas cores). Os **formatos** são enfeites montados em código e presos ao
  osso da cabeça (`scripts/car/driver_look.gd`), no piloto sentado (somem na câmera do piloto,
  junto com o capacete) e no piloto em pé. As miniaturas dos desenhos são o pedaço do atlas já
  nas cores do jogador. `tests/capture_pilot_look.gd` fotografa todos e confere enfeites e máscaras.
- **Estúdio** (garagem e Tab na corrida): coluna de abas só com ícones (pinturas, esquema, cor 1/2/3,
  capacete, macacão, rodas, boost, neon, partículas, efeitos extras, sons, decalques, peças; o nome no tooltip) e uma grade de 2
  colunas em que toda opção tem o mesmo tamanho. As abas de cor livre têm o seletor (o carro muda
  enquanto se arrasta) e uma grade de sugestões; boost e neon mostram só as cores ganhas (o neon
  com Desligado; as partículas, os rastros ganhos e Nenhum; os efeitos extras, os ganhos e Nenhum; os sons, o Pisca padrão e os ganhos). Nas abas Efeitos extras e Aura, quando o item equipado tem cores de opção, elas aparecem numa fileira de discos acima da lista (fora da paginação: ficam à vista em qualquer página). Peças e decalques só os da conta. Tudo é conferido de novo antes de ir para o
  carro (peça, decalque, boost ou neon que a conta não tem volta para o gratuito; cor livre só
  precisa ser válida).
- **Decalques** (aba do Estúdio com a estrela, grátis; `scripts/car/car_decals.gd`): adesivos SVG
  nas **laterais**, no **bico**, na **entrada de ar** e nas **placas da asa traseira** (os lugares de
  dois lados recebem o mesmo desenho: o lado direito, o que a garagem mostra, é a referência e o
  esquerdo é o **reflexo exato** dele — imagem virada, posição e giro espelhados no meio do carro —,
  então chamas, setas e asas apontam para o mesmo lado nos dois lados; "Espelhar no lado
  esquerdo" desligado faz cada lado ler o desenho normalmente, para textos, e já vem desligado no
  logo S e nos SVGs do jogador). Cada um com **cor livre** (só o seletor de
  cor), e posição e tamanho livres numa **prévia do lugar** (`StudioPanel.PositionPad`: o lugar na
  proporção real e na cor da pintura, o limite até onde o desenho pode ir e o desenho como fica;
  arrastar move, roda = tamanho, Shift+roda = giro, Ctrl+roda = largura, duplo clique centraliza)
  ou nos sliders **tamanho**, **largura**, **giro**, **horizontal** e **vertical**, e um botão que
  centraliza e volta ao tamanho padrão. Na garagem a câmera vai até o lugar escolhido. Arrastar e
  sliders mudam o carro na hora; o perfil grava (e, online, manda ao servidor) quando os valores
  param de mudar. 15 desenhos (`assets/decals/`, gerados por `python tools/generate_decals.py`: estrela,
  raio, chamas, bandeira quadriculada, sakura, coração, asas, listras, garras, disco de número,
  onda, logo S, cometa, shuriken, faixas duplas): estrela e disco de número vêm com a conta, os
  outros saem nas roletas. Os **SVGs do jogador** são livres: "Abrir pasta dos meus SVG" abre `user://decals` (desenho branco com fundo
  transparente, até 512 KB) e "Recarregar" os lista. No carro são nós `Decal` projetados só na
  carroceria (camada `CAR_LAYER`) e tingidos com a cor. Ficam em `equipped["decals"]` (validado
  também pelo servidor); online os outros veem os padrão, os SVGs próprios só aparecem para quem
  tem o arquivo.
- **Skin (pintura livre)** (aba do Estúdio com o rolo de pintura; `scripts/car/car_skin.gd`,
  `car_skin_template.gd`, shader `car_paint`): o jogador pinta o carro inteiro num editor de
  imagem. **Exportar molde…** salva (diálogo do sistema, começa em Documentos/Speedoru) um PNG
  2048×2048 com o carro **planificado**: lado esquerdo, lado direito, cima (vale também para baixo),
  frente e trás, do jeito que o carro está (cores, esquema e skin atual), sem luz, só as superfícies
  pintáveis, com contorno e legendas fora do carro, e ao lado o **`_linhas.png`** (guia, para usar
  como camada de cima e esconder antes de exportar): o contorno de cada peça e de cada parte dela,
  as bordas onde uma superfície passa por cima de outra (elementos da asa dianteira, sidepods sobre
  o assoalho, cobertura do motor sobre o monocoque), **hachura vermelha nas áreas muito inclinadas**
  para a vista (o desenho estica ali) e o nome das peças em cada região; linhas pretas com contorno
  branco, visíveis sobre qualquer cor (uma passada de identificação por quadro: peça, profundidade e
  inclinação, com as linhas achadas por um shader 2D onde esses valores mudam). **Importar skin…** lê o PNG/JPG/WebP pintado por
  cima (numa thread: uma imagem grande leva alguns segundos e o jogo não pode travar online) e já
  equipa; o que ficar **transparente** mostra a pintura normal. "Tirar a skin" volta às cores; "Suas
  skins" lista as importadas (clique usa, botão direito apaga).
  - **Planificação por projeção** no espaço do carro (todas as peças da carroceria estão nele): cada
    face pega a vista para a qual mais aponta (maior componente da normal), na caixa X ±1,1 m,
    Y 0–1,2 m, Z ±3,2 m (cabe em todas as peças). O molde vale para qualquer combinação de peças
    (um UV por peça quebraria a cada troca; e cada peça é uma malha só, a asa dianteira inteira
    inclusive). **Duas camadas por vista**, para nenhuma superfície dividir a pintura com outra:
    os quadros **visíveis** (250 px/m: o que se vê de cada lado) e os **escondidos** (120 px/m: o
    que fica atrás de outra superfície virada para o mesmo lado — o monocoque atrás do sidepod, a
    face de dentro do outro sidepod, os elementos de baixo da asa), mais o quadro de **baixo**.
    Quem é escondido sai do **mapa de profundidade** (`CarSkinTemplate.depth_texture`): em cada
    vista, a profundidade (16 bits) da superfície visível, renderizada uma vez por combinação de
    peças e guardada; o shader compara a profundidade do ponto com a do mapa (folga de 2 cm). Sem
    isso, um desenho na lateral aparecia repetido em tudo que estava atrás dela. O molde é
    renderizado com câmeras ortográficas do tamanho exato de cada quadro (`CarSkin.face_camera`)
    e o shader em modo molde (`template_view`/`template_layer`/`template_out`), com o mesmo mapa,
    então o que se pinta cai exatamente onde aparece; o `skin_test` confere a ida e volta (molde →
    importado → molde de novo dá a mesma imagem) e que pintar o visível não pinta o escondido e
    vice-versa. Peças que se mexem (rodas, volante, piloto, flap do DRS) ficam com a cor do slot.
    Skins feitas na 0.7.0 (layout antigo, sem as camadas) precisam ser pintadas de novo.
  - **Arquivos** (`user://skins/`): `<hash>.hd.webp` (2048 px, de quem importou) e `<hash>.webp` (versão
    da rede, 1024 px, até 1 MB; se não couber cai para 768/512). O hash SHA-256 dessa versão é o que
    fica em `equipped["skin"]`.
  - **Online** todos veem: ao equipar (ou entrar), se o servidor não tem a imagem ele pede ao jogo
    (`skin_need` → `skin_upload`, só da skin equipada pela conta, conferida: hash, tamanho, WebP
    quadrado). Quem precisa de uma skin que não tem (carros dos outros na corrida) pede
    (`skin_get` → `skin`) e o carro troca a pintura quando ela chega; fica guardada no aparelho. O
    servidor guarda as imagens em `user://server_skins/` (o hospedado, na pasta do host).
- **Engenharia** (primeira aba do Estúdio, a da chave inglesa, na garagem e no Tab da corrida): o
  comportamento do carro, nunca a aparência. Grupos Aerodinâmica (carga, arrasto, balanço), Freios
  (força, balanço), Pneus (aderência dianteira/traseira, ângulo de pico, queda depois do limite,
  sensibilidade à carga), Direção (esterço em baixa/alta, velocidade do volante), Motor e câmbio
  (relação final, giros de troca do automático, freio-motor), Suspensão (molas, amortecedores,
  alturas e barras estabilizadoras por eixo) e Assistências (margem). Cada parâmetro tem nome
  amigável, limites que fazem sentido, um slider largo com trilho fino e uma marca no valor
  padrão, botões redondos − / + (passo fino; com Shift, grosso), ↺ ao lado do valor só quando ele
  mudou (volta ao padrão) e um tooltip em cartão (`Retro.make_tooltip`: explicação com quebra de
  linha, valor atual, padrão, limites, passos e o efeito do botão). O padrão é o de fábrica, menos
  na direção do jogador (`CarSetup.PLAYER_DEFAULTS`): esterço em alta de 1,0° e volante 0,5 — contas
  novas já começam assim e "Restaurar" volta a isso; contas que já existiam mantêm o que tinham, e os
  bots usam o de fábrica. No controle, ↑/↓ andam pelos sliders (←/→ ajustam). Fica salvo no perfil
  (`equipped.setup`) e vale na corrida. Potência, desgaste e regras não entram
  (são iguais para todos). Catálogo em `scripts/economy/car_setup.gd`.
- **Aba Peças (Estúdio e Galeria):** dentro da aba, uma sub-aba por tipo de peça, da frente para a
  traseira (Asa dianteira, Bico, Cob. dianteira, Canopy, Retrovisores, Sidepods, Cob. do motor, Cob.
  traseira, Asa traseira, Rodas; `StudioPanel.PART_TABS`), acima da grade e fora da paginação; a nota diz
  quantas peças daquele tipo a conta tem. A sub-aba aberta é a mesma nos dois painéis e fica lembrada
  (`StudioPanel.part_slot`). No Estúdio a câmera da garagem vai até a peça da sub-aba aberta.
- **Galeria:** mesmo layout do Estúdio (abas Peças, Body kits, Decalques, Boost, Neon, Aura, Efeitos extras e Sons, grade de 2 colunas); cada item
  com arte, raridade e selo ("✓", "FALTA", "GRÁTIS"). Clicar mostra **no carro** como ficaria (sem
  equipar): a câmera orbita até a peça (ou até a lateral, onde o decalque aparece) e a centraliza,
  alternando o sentido a cada clique (horário, anti-horário). O cartão de detalhes traz o nome, a raridade e a roleta; passando o
  mouse na raridade, um tooltip mostra o estado, a chance exata e quanto devolve se sair repetida. O
  botão Equipar (se for sua) ou Girar na roleta (se faltar) fica embaixo da paginação. Num body
  kit, o tooltip da descrição lista as oito peças dele (em verde as que a conta já tem). O ícone da
  aba Body kits é um pictograma da folha `abas` (`tools/build_icons.py`, id `kit`).
  A aba **Body kits** traz os oito kits (Vega, Sirius, Altair, Spica, Antares, Capella, Rigel,
  Polaris) como itens do tipo `kit`, todos lendários, quatro em cada roleta da loja
  (`ShopCatalog.KITS` diz as oito peças de cada um). Clicar num kit mostra o carro inteiro dele,
  Equipar equipa as oito peças de uma vez, e quem ganha um kit ganha também as oito peças
  (`PlayerProfile._give`), que passam a aparecer na aba Peças e no Estúdio; kit repetido devolve
  créditos como qualquer item. O pictograma da aba é desenhado no código (`StudioPanel.IconTab`,
  `GalleryPanel.CODE_ICONS`), sem imagem na folha `abas`.
- **Origem dos itens** (Estúdio e Galeria): a coleção da conta no servidor e a deste aparelho
  podem ser diferentes; o selo diz de onde vem o que é de um lado só — **CONTA** (só no servidor),
  **APARELHO** (só aqui), e apagados, sem dar para usar agora, **SÓ ONLINE** (offline, item só da
  conta) e **SÓ OFFLINE** (servidor que não aceita os itens do aparelho). Nos dois lados: sem selo.
  O Net guarda a coleção da conta a cada conexão no arquivo da conta (`[collection] by_server`,
  por endereço: o servidor da internet e o hospedado são contas diferentes); sem nunca ter
  conectado ao servidor atual, não aparece selo. `PlayerProfile.origin()`/`badge_of()`;
  captura em `tests/capture_origin.gd`.
- **Loja:** só tickets. Nenhum cosmético se compra direto; sem rotação nem ofertas. As paletas da
  interface vêm todas com o jogo (troca em Configurações → Tela).
- Não há presentes/vínculo como no Pokeru (o jogo não tem personagens para presentear).

### Ícones e sprite sheets

Os ícones do jogo são arte ilustrada gerada por IA (OpenAI, o mesmo modelo de imagem dos retratos
dos engenheiros) e montada em quatro sprite sheets em `assets/ui/icons/` (com mipmaps):

| Folha | Conteúdo | Célula |
|---|---|---|
| `perfil_icones` | os 17 ícones do card de jogador (ids = `art` do `ShopCatalog`) | 256×256 |
| `perfil_banners` | os 14 banners do card, faixas 4:1 opacas | 1024×256 |
| `loja` | as 10 auras e os 2 efeitos extras (`trail_<efeito>`), os sons do pedir passagem (`signal_amber`, `signal_police`, `signal_horn`, `signal_airhorn`), o brilho do boost e o neon em cinza (o jogo tinge com a cor do item), os emblemas das três roletas, ticket e créditos | 256×256 |
| `abas` | os pictogramas brancos das abas do Estúdio e da Galeria (o jogo tinge com a cor do texto ou com a cor equipada) | 128×128 |

Quem desenha é `scripts/ui/icon_atlas.gd` (`draw_fit`, `draw_cover`, `texture`); o índice de cada
folha (`scripts/ui/icon_sheets.gd`) é gerado. Usam as folhas: o card de jogador e a Galeria
(`CardArt`), os ladrilhos e as abas do Estúdio, os ícones das auras e dos efeitos extras (`CarParticles.draw_icon`), os sons
do pedir passagem (`StudioPanel.draw_signal_art`), o brilho do boost e o neon na Galeria e no
Estúdio, os cards das roletas da Loja (emblema, créditos no GIRAR, ticket no USAR TICKET) e a roleta
do vencedor. Sem a folha (ou sem o id nela) cada lugar volta ao desenho em código de antes. As
peças continuam com as silhuetas renderizadas do modelo 3D (`PartSilhouette`) e os decalques com
os próprios SVG, porque mostram a forma de verdade.

Para refazer ou acrescentar: `python tools/build_icons.py gerar [--folha F] [--id ID] [--refazer]`
(precisa da chave da OpenAI, procurada como na ferramenta dos engenheiros e nunca impressa), depois
`folhas` (monta as folhas e o índice) e `contato` (folhas com os nomes em `build/icones/`). O estilo
e a descrição de cada ícone ficam na própria ferramenta; as imagens originais ficam em
`tools/data/icons/src/` (fora do git) — sem elas, refazer as folhas pede gerar de novo
(`tests/icon_atlas_test.gd`; captura: `tests/capture_icons.gd`).

## Interface: estilos Speedoru e Retrô

A interface tem dois estilos (`scripts/ui/retro.gd`, classe `Retro`), escolhidos em
Configurações → Tela → Estilo da interface (salvo em `user://interface.cfg`, chave `ui/style`):

- **Speedoru (padrão):** pop/anime da paleta de referência do jogo: magenta `#FF2BD6`, ciano
  `#00E8FF`, amarelo `#FFE73B`, roxo `#A259FF`, vermelho `#FF2E66` sobre tinta `#0D0D14` e
  azul-noite `#1E1342` (mais rosa `#FFB0F0`, ciano claro `#6CF3FF` e branco; o verde-menta
  `#3DFFA8` é o único tom extra, para status bom/recorde pessoal). Paleta fixa. Exo 2 itálica
  pesada nos títulos e números (`assets/fonts/exo2/`, OFL); botões em paralelogramo
  (`StyleBoxFlat.skew`) com sombra dura deslocada no lugar do brilho; painéis com faixa magenta à
  esquerda, filete ciano embaixo e retícula no canto; cantos em triângulo; etiquetas inclinadas
  com "///"; barras em paralelogramo; logo com bandeira quadriculada e "AM I RIGHT?". Fundo dos
  menus: `shaders/ui/speedoru_backdrop.gdshader` (linhas de velocidade animadas e retícula).
  `Retro.is_pop()` diz se ele está ativo; cada peça de desenho (`draw_panel`, `draw_tag`…) tem
  as duas versões.
- **Retrô (synthwave):** o visual original, descrito abaixo, com as cinco paletas.

Trocar o estilo refaz o `Theme` no lugar, reabre as configurações na mesma aba e remonta o menu
principal (`MenuUI._restyle`).

Retrô: visual synthwave + monitor CRT + HUD de ficção científica:

- **Tokens:** tudo sai de uma paleta (`Retro.c("accent")`, `"surface"`, `"text"`…); bordas são o
  acento com transparência (`Retro.line(1..3)`), o brilho é acento e nunca massa. Cinco paletas:
  Synthwave (padrão), Tron, Vaporwave, Fósforo verde e Âmbar (as duas últimas monocromáticas:
  cores de equipe e de composto viram o acento, como num monitor de uma cor só). O roxo da volta
  mais rápida é o mesmo em todas.
- **Fontes:** Orbitron (títulos, números, rótulos curtos em caixa alta) e Chakra Petch (texto),
  em `assets/fonts/` (licença OFL).
- **Peças:** painel com degradê, filete de luz no topo, trama de varredura e brilho só na borda
  (`draw_panel`); cantoneiras em "L" (`draw_corners`/`add_corners`); etiqueta chanfrada em
  degradê com texto escuro (`draw_tag`/`tag_label`); barras segmentadas com brilho
  (`draw_segments`); texto com halo (`draw_glow_text`); botão principal em degradê neon
  (`theme_type_variation = "PrimaryButton"`). `Retro.theme()` é o `Theme` dos Controls (botões,
  seletores, popups, sliders, painéis) e é atualizado no lugar ao trocar a paleta.
- **Menus** (início, pausa, resultado) sobre o céu synthwave com sol no horizonte e grade em
  perspectiva (`shaders/ui/retro_backdrop.gdshader`, estático).
- **Paleta** (só no estilo Retrô) escolhida em Configurações → Tela (salva em `user://interface.cfg`); todas vêm com o jogo.
- **HUD da corrida minimalista**, com fundos quase transparentes e as peças espalhadas pelas bordas:
  classificação (sup. esquerdo), posição e tempos (topo, centro), minimapa e nome do carro (sup.
  direito), velocidade/marcha/giro/bateria, a plaqueta do DRS e câmbio·TC·ABS em texto (`CarCluster`, inf.
  direito), status do carro num desenho compacto (`CarCluster.Status`, inf. esquerdo: o carro de
  cima com o dano por peça; cada pneu é uma mini barra — preenchimento = quanto resta, contorno =
  aderência em uso — com o % e a temperatura na cor do medidor; composto e dano numa linha) e o monitor de desempenho numa faixa
  fina na borda. Texto pequeno tem contorno escuro para ler sobre céu e grama.

## Tutorial

Botão **TUTORIAL** no menu principal (`scripts/race/tutorial.gd`, `RaceSettings.tutorial`): um
treino livre em Monza, de dia, sem chuva e sem bots, em que o **Gerald** (engenheiro `genzo`) ensina
pelo rádio cada funcionalidade, uma etapa por vez. São 19 etapas: apresentação, acelerador (até
150 km/h), freio (de 110 para 60), direção (900 m sem sair do asfalto), linha ideal, câmeras,
câmbio manual/automático, controle de tração, DRS, boost, pneus na janela, limites de pista,
balanço de freio, recolocar o carro, entrada dos boxes com o limitador, pit stop, saída dos boxes,
uma volta inteira e o fim. Cada etapa tem uma fala do Gerald (voz em inglês ou japonês, legenda em
português) e uma tarefa no quadro do canto de cima à esquerda, com as teclas/botões de verdade do
jogador e uma barra de progresso; a etapa passa quando a tarefa foi feita e a fala terminou, com
um "boa" curto antes da próxima. Ajudas: saiu da pista na etapa da direção, rápido demais nos
boxes sem o limitador e etapa demorando (uma vez por etapa). A pausa do tutorial tem **Pular esta
etapa**, **Recomeçar o tutorial** e **Sair do tutorial**. O Gerald fala mesmo desligado nas
configurações (`RaceEngineer.forced`) e só as falas pedidas (`scripted`, `say_id`); o engenheiro
sorteado da corrida não aparece. As 25 falas são `tutorial_*` na ficha
`tools/data/engineers/genzo.json`, geradas com `tools/build_engineer.py voz` no laptop, como as
outras (`tests/tutorial_test.gd`).

## Engenheiros de corrida (retrato, falas e voz)

O engenheiro é o parceiro que fala com o piloto pelo rádio: um retrato 2D em estilo anime com
várias expressões, falas por categoria (instrução, informação, parabenização, repreensão, cômico)
e a voz de cada fala, dita no tom que a expressão pede. Na corrida, `scripts/race/race_engineer.gd`
toca cada fala pelo gatilho (`event`) e mostra o texto em português como legenda. Há dois: **Kaede**
(`kaede`, 7 expressões, 112 falas) e **Gerald** (id `genzo`, 6 expressões, 90 falas). As falas têm
texto em inglês, japonês e português (a legenda); a voz é gerada nos idiomas de `languages` da
ficha (hoje inglês e japonês). Cada um fica em `assets/engineers/<id>/`:

- `portraits/<expressão>.png` — neutral, talking, happy, angry, worried, laughing (e extras, como
  flustered): a figura inteira dentro do quadro, a mesma escala em todas, fundo transparente;
- `voice/<idioma>/<id da fala>.wav` e `manifest.json` (por fala: tom, instrução de emoção, seed e
  o timbre medido);
- `engineer.json` — o que o jogo lê: retratos, `portrait_size`, `face_rect`, `radio` (as
  características da voz de rádio) e cada fala com categoria, gatilho, expressão, tom, texto por
  idioma e o caminho do áudio (`null` se não existe).

**As falas** são escritas como rádio de equipe de F1 de verdade (pesquisa de 2026-12-03: os
glossários da F1, a lista de mensagens permitidas da FIA e o que os engenheiros contam do
trabalho): curtas (1 ou 2 frases, de 3 a 12 palavras em inglês, uns 2 a 4 s de áudio), a
informação primeiro (o que aconteceu, o que fazer) e a personalidade numa pitada só — a Kaede seca
e precisa, com um elogio curto de vez em quando; o Gerald, o veterano calmo e caloroso. O
engenheiro **insinua para o piloto, sem pronomes**: em inglês não há *we*, *us*, *our*, *you* nem
apelidos (*kiddo*); o estado é dito seco ("P1. Leading the race.", "Position lost.", "There is
damage.") e a instrução vai no imperativo ("Box this lap.", "Hold position.", "Keep this rhythm."),
em conjuntos de frases curtas e afirmativas; na legenda, infinitivo ou frase nominal ("Manter a
posição.", "Posição perdida."), sem "nós" nem "você". (Até 2026-12-03 as falas começavam quase
todas com *We*; as que o autor do jogo reescreveu à mão ficam como ele escreveu.) As falas tratam
só do **estado do carro e da corrida** (posição, ritmo, pneus, danos, paradas, punições, bandeiras,
resultado): avisos do que o painel já mostra (DRS liberado, bateria cheia, vácuo) ficaram de fora,
e os gatilhos `drs_available` e `slipstream` não têm mais falas. Vocabulário de rádio (box, gap,
pace, delta, safety car, track limits). As falas de antes desta rodada ficam guardadas em
`tools/data/engineers/<id>/falas_antes_do_radio_we_2026-12-03.json`. Como o
áudio é sempre o mesmo, nenhuma fala cita o que o gatilho não garante (nomes, gaps, curva, volta ou
posição exata). A **ficha é a fonte das falas** (`"lines_source": "ficha"`): as da Kaede vieram de
`resources/dialogue/engineer_lines_*.jsonc`, foram reescritas na ficha, e o passo `importar` agora
recusa trocar falas de uma ficha assim (só com `--forcar`). As regras de escrita estão em
`RADIO_RULES` no `build_engineer.py` e valem também para a ficha nova e para "Pedir falas ao
Claude" no estúdio.

**Estúdio (página local):** `tools/engineer_studio.bat` ou `python tools/engineer_studio.py` abre
`http://127.0.0.1:8770` (só biblioteca padrão do Python; escuta só na própria máquina). Ali se cria
um engenheiro a partir de uma direção, edita-se a ficha e as falas, aprova-se o retrato neutro
antes das outras expressões e a voz (uma amostra por tom, ao lado da mesma fala no tom calmo, e o
timbre medido) antes de gerar todas as falas, ouve-se e refaz-se um áudio, e exporta-se para o
jogo. A página mostra quantas imagens (pagas) ou áudios vai gerar antes de cada clique.

**Voz de rádio (aba Rádio).** Como as falas soam no rádio do jogo é ajustado por engenheiro na aba
**Rádio** do estúdio, com 13 características (`voice.radio` na ficha → `"radio"` no
`engineer.json`; as mesmas de `RADIO_SPEC` no `build_engineer.py`, de `RADIO_DEFAULT` em
`scripts/race/race_engineer.gd` e de `tools/engineer_studio/radio.js`):

| Grupo | Característica | Faixa | Padrão | O que faz |
|---|---|---|---|---|
| Faixa | `low_cut` corte de graves | 60–1000 Hz | 300 | mais alto = voz mais fina |
| Faixa | `high_cut` corte de agudos | 1800–9000 Hz | 3600 | mais baixo = mais abafada |
| Timbre | `body` corpo (320 Hz) | −12 a +9 dB | +1 | o peso da voz |
| Timbre | `mids` médios (1 kHz) | −9 a +12 dB | +4 | a voz "de corneta" |
| Timbre | `presence` presença (3,2 kHz) | −15 a +9 dB | −2 | o brilho: é o controle do "agudo demais" |
| Sujeira | `drive` saturação | 0–1 | 0,3 | overdrive com +0 a +12 dB de entrada |
| Sujeira | `crush` serrilhado digital | 0–1 | 0 | quantização de 12 a 5 bits |
| Sujeira | `compress` compressão | 0–1 | 0,6 | limiar −6 a −32 dB, razão 2 a 10:1, ganho 0 a +7 dB |
| Canal | `hiss` chiado de fundo | 0–1 | 0,35 | −52 a −20 dB enquanto o canal está aberto (0 = sem) |
| Canal | `crackle` estalos | 0–1 | 0,15 | estática ao acaso junto com o chiado |
| Canal | `click` clique do botão | 0–1 | 0,6 | −24 a −4 dB, ao abrir e ao fechar (0 = sem) |
| Canal | `beep` bipe de fim | 0–1 | 0,5 | 1050 Hz, 70 ms, −26 a −8 dB (0 = sem) |
| Canal | `gain` volume final | −9 a +9 dB | 0 | além do volume das configurações |

Na aba: escolhe-se uma fala e um idioma, "▶ com rádio" / "▶ sem rádio" e "repetir enquanto ajusto";
arrastar um controle muda **na hora** o som que está tocando e a curva de resposta (banda +
timbre, com a região de 2 a 5 kHz marcada); soltar grava na ficha **e** troca o `"radio"` do
`engineer.json` já exportado (vale na próxima corrida, sem exportar). Há predefinições (Quase
limpo, Rádio leve, **Rádio de equipe** — o padrão —, Abafado, Carregado, Walkie-talkie), "↺" por
controle, "Voltar tudo ao padrão" e "Copiar estes ajustes para os outros engenheiros". No topo de
todas as abas ficam o interruptor "ouvir as falas com a voz de rádio" (a escolha fica no
navegador) e "▶ sem rádio × com rádio". O preview é uma aproximação: o equalizador e o compressor
do navegador não são os do Godot.

Até 2026-12-03 havia uma "máscara" única de 0 a 1 (`radio_mask`): ela fechava a banda até
720–2300 Hz com ressonância nos cortes, realçava 1 e 3,2 kHz e somava saturação e serrilhado — o
som ficava agudo demais, e o preview nem aplicava o serrilhado que o jogo aplicava. O campo antigo
é ignorado; a predefinição "Walkie-talkie" é o som parecido com o de antes.

**Linha de comando:** `tools/build_engineer.py` faz o mesmo, a partir da ficha
`tools/data/engineers/<id>.json`:

    python tools/build_engineer.py status
    python tools/build_engineer.py ficha --id <id> --direcao "como é o personagem"
    python tools/build_engineer.py retratos --id <id>
    python tools/build_engineer.py voz --id <id> --amostras     # uma fala por tom (e a mesma calma) e a medida
    python tools/build_engineer.py voz --id <id>                # todas as falas (lotes de 6, 2 candidatos por fala)
    python tools/build_engineer.py voz --id <id> --idioma ja --refazer-falas grid_01,spin_02
    python tools/build_engineer.py exportar --id <id>
    python tools/build_engineer.py conferir --id <id>           # inclui a tabela de timbre por tom

Serviços: o Claude Code local (`claude -p`) para a ficha e as falas; a API de imagens (com a chave
já cadastrada em variável de ambiente ou em `assets-pipeline/local-server/.env`; nunca no
repositório) para os retratos; e, para a voz, o **servidor de voz dos engenheiros**,
`tools/engineer_voice.bat` (`tools/engineer_voice_server.py`, porta 8766). Ele roda com o Python
do servidor de modelos do assets-pipeline (`assets-pipeline/local-server/.venv`, com torch e
`qwen-tts==0.1.1`; outro Python em `SPEEDORU_VOICE_PYTHON`), usa os modelos
`Qwen3-TTS-12Hz-1.7B-CustomVoice` e `Qwen3-TTS-12Hz-1.7B-Base` de `D:\modelos\qwen3-tts`
(`SPEEDORU_QWEN3_TTS`), ocupa uns 4,5 GB de GPU e confere o timbre com o verificador ECAPA se o
`speechbrain` estiver instalado nesse Python (`pip install speechbrain`; sem ele, o WavLM-SV, menos
preciso).

**Voz nova pela descrição.** Criar a voz de um engenheiro novo, ou "Outra voz" no estúdio, usa o
modelo `Qwen3-TTS-12Hz-1.7B-VoiceDesign`. Se essa pasta está na pasta de modelos do servidor de
voz, é ele mesmo que cria (rota `/design`; `"design"` em `features` do `/health`): os outros
modelos saem da GPU, o desenho roda num processo à parte (os dois modelos não cabem juntos em
6 GB) e a fala seguinte recarrega o CustomVoice — uns 40 s no laptop. Sem a pasta, a ferramenta
recorre ao servidor de modelos do assets-pipeline (`iniciar-personagens.bat`, porta 8765). Se
ninguém no ar tem o modelo, "Outra voz" recusa **antes** de guardar a voz atual (até 2026-12-03
ela era guardada primeiro, e a ficha ficava sem voz até o servidor de modelos ser ligado). O laptop
tem o modelo desde 2026-12-03 (copiado de `D:\modelos\qwen3-tts`).

**Seed.** O seed fixa o sorteio da geração: o mesmo seed com o MESMO texto (e a mesma instrução,
amostragem e servidor) repete o áudio — medido em 2026-12-03 pelo caminho remoto: duas gerações
com o mesmo seed deram WAVs idênticos bit a bit, e o seed vizinho, outro áudio (correlação ~0). Com
texto diferente ele não garante a mesma entonação; só mantém o mesmo ponto de partida do sorteio.

- **Onde aparece:** na aba Falas, ao lado de cada áudio ("seed 542", e "(manual)" se foi escolhido à
  mão); na aba Voz, o de cada amostra de tom e o da mesma fala no tom calmo, e o **seed base** da
  ficha (`voice.seed`, 42), que vale para as gerações em lote e para as falas novas. O manifest
  guarda `seed` e `seed_manual` de cada áudio, e o `engineer.json` leva `lines[].seed`
  (`{"en": {"seed": 542, "manual": true}, …}`; o jogo não usa).
- **Escolher na hora de gerar:** o ↻ de uma fala (ou de uma amostra) abre o campo de seed já com o
  seed atual daquela fala — manter (mudou o texto e quer o mesmo seed), digitar outro ou "Sortear".
  Com seed escolhido, a fala é gerada **uma vez só, exatamente com ele** (um pedido por fala, sem os
  2 candidatos e sem trocar de seed sozinho); se o timbre ou o silêncio sair fora do limite, o
  áudio fica, com o aviso, e a pessoa decide (aceitar, ou gerar com outro seed). "Gerar os áudios
  que faltam" mostra o seed base, editável ali mesmo (e gravado na ficha); o lote, sim, usa os
  candidatos e as novas tentativas automáticas.
- **Linha de comando:** `python tools/build_engineer.py voz --id kaede --idioma ja --refazer-falas
  grid_01 --seed 542` (mesma regra: uma vez, exatamente com o seed); o registro de cada fala mostra o
  seed usado.

**Servidor de voz em outra máquina (o laptop).** O estúdio e o `build_engineer.py` são leves (só
numpy e Pillow); tudo o que é pesado — gerar, aparar o silêncio, medir o timbre (ECAPA) — roda no
servidor de voz, que pode estar em outra máquina da rede. O cliente manda texto, instrução, idioma,
seed, a identidade (o vetor de 8 KB) e, uma vez, o áudio de referência (`/reference` devolve um id
que o servidor guarda em memória); recebe o áudio pronto, o timbre e o silêncio nas pontas. O
servidor não lê nem grava arquivo nenhum por pedido, recusa pedido de navegador (com `Origin`),
pedido acima de 24 MB, texto acima de 500 caracteres e áudio acima de 60 s; escuta em 127.0.0.1, a
não ser com `--host 0.0.0.0`.

- **Cadastro:** `tools/voice_servers.local.json` (fora do git, por `tools/.gitignore`: tem caminhos
  de outra máquina; nenhum segredo). Vem com **Laptop** (padrão: o endereço sai de `ssh -G laptop`,
  o HostName do `~/.ssh/config`, então o IP pode mudar; porta 8766; e como ligá-lo: a pasta
  `C:\sp\voices\f1-gatcha`, o Python `C:\sp\voices\.venv\Scripts\python.exe`, os modelos em
  `C:\sp\voices\models`) e **Este computador** (`http://127.0.0.1:8766`). Sem o arquivo, só existe
  "Este computador".
- **No estúdio:** o selo "voz: …" no topo mostra o servidor em uso, se está no ar, a GPU, a latência
  e se está gerando; clicar nele abre "Servidores de voz": usar outro, testar, ligar, desligar,
  editar, cadastrar (host SSH ou endereço fixo) e remover. Pedir uma geração com o servidor
  desligado liga ele sozinho por SSH (o registro da tarefa avisa; leva uns 10 s, mais ~20 s para
  carregar o modelo na primeira fala). Desligar libera a GPU do laptop.
- **Na linha de comando:** `--servidor laptop`, `--servidor local` ou `--servidor http://…`;
  `python tools/build_engineer.py status` lista os cadastrados; `status --ligar` e
  `status --desligar` ligam e desligam o padrão; o passo `voz` liga sozinho o servidor desligado
  (a não ser com `--sem-ligar`).
- **Como liga por SSH:** `ssh laptop powershell -File <pasta>\tools\engineer_voice_remote.ps1
  -Acao ligar|desligar|estado …`. Esse script sobe o servidor com `Win32_Process.Create` (um processo
  aberto com `Start-Process` morre quando a sessão SSH fecha), com `--host 0.0.0.0` e o log em
  `C:\sp\voices\work\server.log`, e para só os processos do servidor de voz daquela porta.
- **Firewall do laptop** (criada em 2026-12-03, numa sessão SSH de administrador): só entrada TCP
  8766, só no perfil Privado, só da sub-rede local:

      New-NetFirewallRule -Name Speedoru-Voz-8766 -DisplayName "Speedoru - servidor de voz dos engenheiros (8766/TCP, rede local)" -Direction Inbound -Protocol TCP -LocalPort 8766 -Profile Private -RemoteAddress LocalSubnet -Action Allow

  Para desfazer (PowerShell de administrador no laptop): `Remove-NetFirewallRule -Name Speedoru-Voz-8766`.
  A rede Wi-Fi do laptop tem de estar como **Privada** (é o caso hoje); numa rede Pública a regra
  não vale e o estúdio não alcança o servidor.
- **Tempos medidos (desktop → laptop, Wi-Fi):** latência ~10–55 ms; uma fala avulsa 4–9 s (a
  primeira depois de ligar ~25 s, carregando o modelo); em lote, ~3 s por fala, com os 2 candidatos.

- **Retrato inteiro:** as expressões são redesenhadas a partir do neutro; um teste reprova o
  retrato cortado pela borda esquerda, direita ou de cima, e o `conferir` acusa.
- **Uma voz só, com emoção.** Antes, cada tom tinha o seu perfil de voz (a descrição do
  personagem dita naquele tom, por VoiceDesign) e cada fala era clonada do perfil do tom: cada
  perfil saía com um timbre diferente, e parecia uma pessoa diferente a cada fala. Agora timbre e
  emoção vêm de lugares separados:
  - **identidade** (`voice.identity` na ficha): um áudio calmo do personagem
    (`tools/data/engineers/<id>/voice_identity.wav`) vira um vetor de locutor
    (`voice_identity.npy`, extraído pelo codificador de locutor do Qwen3-TTS-Base). É o mesmo em
    todas as falas, em todos os tons e nos dois idiomas. A da Kaede e a do Genzo são as vozes
    calmas em inglês de antes. Uma identidade que já existe nunca é trocada; "Outra voz" no estúdio
    guarda a atual (`voice_identity_<data>.*`) e cria outra pela descrição (para voltar à
    anterior, renomeie os dois arquivos guardados de volta para `voice_identity.wav` e `.npy` e
    apague `id` de `voice.identity` na ficha);
  - **emoção**: o Qwen3-TTS-CustomVoice aceita uma instrução de estilo, mas só com os seus 9
    speakers prontos — cada speaker é um vetor no mesmo lugar onde o Base põe o vetor da
    referência. O servidor põe ali o vetor da identidade, e cada fala vai com a instrução do seu
    tom (`TONES` no `build_engineer.py`: firme, eufórico, bravo, tenso, debochado, sem graça; a
    ficha pode trocar a de um tom em `voice.tones.<tom>.instruct`, e uma fala pode somar a sua em
    `"instruct"`). O tom vem da expressão do retrato (ou do campo `"tone"` da fala), e as falas
    fortes ganham volume (`gain_db`). Os tons são de rádio: o firme é claro e curto, o bravo é seco e
    duro (sem berrar), o debochado é humor seco, a alegria comum (ultrapassagem, pódio) é
    "satisfeito" e o eufórico fica para vitória, liderança e volta mais rápida (campo `"tone"`). As instruções saíram de uma comparação medida (instrução
    moderada × forte × em chinês × outra amostragem): a forte subiu o bravo e o eufórico sem mexer
    no timbre;
  - **mais expressiva entre duas:** o `voz` gera as falas em lotes (`--lote 6`: várias falas numa
    geração só, umas 5× mais rápido que uma por vez) e cada fala duas vezes (`--candidatos 2`);
    entre as versões que passam no timbre, fica a mais expressiva (altura, variação e esforço
    vocal) nos tons fortes, e a de timbre mais próximo no calmo. O estúdio, que gera uma fala por
    clique, usa uma versão só.
- **Falas curtas sem silêncio sobrando:** o servidor apara o silêncio do começo e do fim, e uma fala
  com mais de 0,6 s de silêncio numa ponta conta como problema (é refeita com outra seed, e o
  `conferir` acusa).
- **Conferência do timbre.** Cada fala gerada é comparada com a identidade por um verificador de
  locutor independente (ECAPA; não o codificador que gera a voz, que dá nota alta para qualquer
  coisa: 0,93 entre Kaede e Genzo). Abaixo do limiar (`TIMBRE_MIN`: 0,45 no ECAPA) a fala é
  refeita com a seed seguinte (até 3 vezes); se ainda assim fugir, fica marcada e o `conferir`
  acusa. No idioma da referência a comparação é com a própria referência; nos outros, com a
  **âncora** do idioma (`voice_identity_<idioma>.wav`: a identidade dizendo uma frase calma
  naquele idioma), porque o verificador perde pontos só por trocar de idioma. O `conferir` mostra
  a tabela por idioma e tom (mínimo, média e as piores falas) e grava
  `tools/data/engineers/<id>/voice_timbre.json`.
- **Números de 2026-12-03** (ECAPA, similaridade com a voz de referência; pessoas diferentes ficam
  abaixo de 0,35 — falas da Kaede × identidade do Genzo: média 0,09):

  | personagem / idioma | perfis por tom (antes): mín / média | identidade, falas reescritas: mín / média | duração média, falas antigas → reescritas |
  |---|---|---|---|
  | Kaede, inglês | 0,28 / 0,51 | 0,47 / 0,69 (103) | 6,2 → 3,4 s |
  | Kaede, japonês | 0,05 / 0,48 (76 falas) | 0,53 / 0,71 (103) | 6,8 → 3,8 s |
  | Genzo, inglês | 0,15 / 0,36 | 0,51 / 0,66 (40) | 5,3 → 3,9 s |
  | Genzo, japonês | 0,27 / 0,56 | 0,48 / 0,72 (40) | 5,5 → 4,1 s |

  "Antes" compara cada fala com a voz calma antiga do mesmo idioma; agora, com a identidade (em
  inglês) ou a âncora do japonês. Entre idiomas: a voz japonesa antiga e a inglesa antiga eram
  pessoas diferentes (0,31 na Kaede, 0,30 no Genzo); hoje a âncora japonesa fica a 0,58 e 0,47 da
  referência inglesa (o verificador perde pontos só pela troca de idioma). Nenhuma fala tem mais
  de 0,06 s de silêncio nas pontas.

### Na corrida (rádio do engenheiro)

`scripts/race/race_engineer.gd` (nó `RaceEngineer`, criado pelo `RaceModeHud` do jogador principal;
a tela dividida e o servidor não têm) e `scripts/ui/engineer_radio.gd` (o painel).

- **Quando fala.** As falas têm um `event` (grid, lights_out, overtake_made, crash_heavy…); o
  engenheiro acompanha a corrida do jogador (estado da prova, avisos da direção de prova,
  batidas e peças do carro, posição, voltas, pneus, bandeira, quem vem colado) e pede a fala do
  evento. **Início** (grid, pole, largada), **fim** (bandeirada conforme a posição, abandono,
  desclassificação) e **colisão** (penalidade por colisão, toque, batida forte, peça perdida)
  falam todas as vezes (`ALWAYS`). O resto são momentos-chave (ultrapassagem, liderança, volta mais
  rápida, última volta, pneus gastos, chamada ao box, pit stop, limites de pista, safety car,
  rodada, largada boa ou ruim…): só saem com o rádio livre e depois do intervalo sorteado de
  **10 a 30 s** desde o fim da última fala (`COOLDOWN`). O engenheiro só fala do **estado do carro
  e da corrida**: o que o painel já avisa (DRS liberado, bateria cheia) não vira fala.
- **Alternância.** As falas de cada evento saem de um saco embaralhado: nenhuma se repete antes de
  todas terem sido ditas, e a rodada seguinte não começa pela que acabou de sair. Engenheiro sem
  fala para um evento usa as de um evento parecido (`FALLBACK`).
- **Fila e corte.** Fala obrigatória com o rádio ocupado entra na fila (no máximo duas); a largada
  e as falas de fim cortam a que está no ar (`INTERRUPT`). Entre duas falas de colisão há no
  mínimo 6 s (um toque contínuo gera dezenas de batidas).
- **Voz de rádio.** A voz toca no canal de áudio `Radio`, criado em código
  (`RaceEngineer.ensure_bus(características)`): passa-altas e passa-baixas sem ressonância,
  equalizador (as bandas de 320 Hz, 1 kHz e 3,2 kHz são o timbre; as de 32, 100 e 10000 Hz
  acompanham os cortes), saturação, serrilhado digital, compressor e limitador; um clique de botão
  abre e fecha a fala, com chiado de fundo, estalos e um bipe de fim de transmissão (tudo
  sintetizado). As 13 características vêm do `"radio"` do `engineer.json` de cada engenheiro
  (`RaceEngineer.radio_params` limita às faixas; sem ele, o padrão `RADIO_DEFAULT`, o "Rádio de
  equipe") e são ajustadas na aba Rádio do estúdio — ver a tabela em "Voz de rádio (aba Rádio)".
- **Painel.** Do lado direito da tela, embaixo dos avisos da corrida, numa camada própria (aparece
  também durante a apresentação do grid). À esquerda a **transcrição** da fala (`text.pt`, a
  legenda em português): cabeçalho "RÁDIO DA EQUIPE" com a luz de transmissão piscando, o texto
  em caixa alta sendo digitado no ritmo da fala, cursor, linhas de varredura e chuvisco de sinal.
  À direita dela o monitor antigo do box (`shaders/ui/crt_portrait.gdshader`: tela curva, linhas
  de varredura, tremor por linha, faixa que rola, aberração cromática, chuvisco e vinheta; 158 ×
  197 px, o efeito com menos da metade da força, `CRT_STRENGTH` 0,45) com o engenheiro **saindo
  dele**: o retrato na **expressão da fala** é desenhado com o **dobro do tamanho da tela**
  (`FIGURE_SCALE` 2: 316 × 394 px), centrado nela e por cima da moldura — a cabeça e os ombros
  passam do topo do monitor e do painel, os braços passam dos lados —, some na borda de baixo da
  tela (100 px da cintura ficam escondidos, `FIGURE_HIDDEN`) e projeta uma **sombra** no painel e
  na tela atrás (`shaders/ui/engineer_popout.gdshader`: a parte de baixo, ainda "na tela", tem as
  linhas de varredura e o tom do monitor, sumindo para cima; a sombra é a silhueta desfocada e
  deslocada, só sobre o painel). Ao entrar, a figura sobe de dentro do monitor. O monitor e o
  painel continuam do mesmo tamanho; a coluna da legenda ficou mais estreita (258 px) e o painel
  desceu 54 px, para a cabeça dele não cobrir os avisos da corrida. O painel sai quando a fala
  acaba.
- **Configurações › Engenheiro** (`engineer` no `settings.cfg`): para cada engenheiro, desligado /
  só a foto / só o áudio / foto e áudio; idioma da voz (inglês ou japonês); **volume da voz**
  (`volume`, só a fala, no canal `Radio`) e **efeitos do rádio** (`fx_volume`: clique, chiado,
  estalos e bipe, num canal próprio). Os dois controles aparecem também em Configurações › Áudio.
  Um `settings.cfg` antigo, só com `volume`, usa o mesmo valor nos dois. Com mais de um engenheiro
  ligado, cada corrida sorteia um.
- Os retratos e os sons são lidos do disco quando o editor ainda não os importou.
- A largada depois de uma classificatória usa as falas `quali_pole` (pole) ou `quali_bad` (terço
  final do grid); a entrada no box com peça quebrada, `pit_repair`.
- `tests/engineer_test.gd` (regras das falas, configurações e uma corrida de verdade) e
  `tests/capture_engineer.gd -- <pasta> [id] --offline` (o painel na corrida e a aba das
  configurações).

## Bandeira amarela, safety car e limitador

`scripts/race/race_control.gd` (direção de prova) e `scripts/race/safety_car.gd`.

- **Quadros à esquerda:** a instrução da bandeira amarela / safety car (`FlagPanel`), a faixa da
  votação e da corrida pausada (`VoteBar`) e os quadros de votar e de voltar aos boxes ficam à
  esquerda, embaixo da classificação, sem escurecer a tela (`RaceModeHud._panel(..., left)`): o
  meio da tela é a visão do piloto. O texto da instrução quebra em até duas linhas.

- **Safety car pronto desde o carregamento:** montar o modelo, os ~30 materiais e os shaders dele
  na hora em que a amarela entrava travava o jogo por um instante em quem o recebia (medido no
  laptop: um quadro de 1,37 s na primeira vez e 80 ms nas seguintes; agora 21 ms). O
  `RaceControl` monta um safety car ao criar a direção de prova (`_prepare_safety_car`, só com
  janela), o `SafetyCar.warm_up` desenha o modelo por alguns quadros, menor que um pixel, na frente
  da câmera (é o desenho que faz o motor compilar shaders e pipelines) e ele fica guardado,
  invisível (`park`); quando a amarela entra é só mostrar (`deploy`), no jogo local e no cliente
  online, e ao sair ele volta a ficar guardado para a próxima.

- **Limitador** (P / D-pad ←): corta a tração acima de 80 km/h (indicador LIM no painel). Nos
  boxes é você quem aciona e só você desliga (o pit stop não mexe nele); passar de 80 km/h na pista
  dos boxes continua dando +5 s.
- **Voltas e classificação:** depois da bandeirada as voltas param de contar (`finish_laps`; o carro
  segue andando e cruzando a linha). Ordem ao vivo e resultado final: primeiro quem completou mais
  voltas; quem levou volta e recebeu a bandeirada fica atrás de quem tem mais voltas mesmo que esse
  ainda não tenha cruzado a linha (com as mesmas voltas, quem ainda corre está na volta seguinte).
  No resultado, quem levou volta aparece com "+1 volta"; a tabela e as penalidades rolam numa área
  do tamanho da tela, com os botões sempre visíveis.
- **Bandeira amarela:** entra só quando uma batida arranca uma peça do carro (o que inclui
  quebrar uma roda); pancadas que só amassam ou danificam não chamam o safety car. Uma peça só se
  solta com a resistência zerada **e** uma pancada forte nela (`CarDamage.DETACH_MIN_HIT` = 0,45
  de severidade × proximidade): toques leves em série deixam a peça danificada no carro. Uma roda
  (peça de suspensão) que se soltaria fica no carro em 20% das vezes (`WHEEL_KEEP_CHANCE`; a próxima
  pancada forte sorteia de novo): 20% menos rodas caindo. O safety car **não aparece na hora**: a
  bandeira amarela e o aviso entram primeiro e uma **contagem grande** (3, 2, 1, 0, um número por
  segundo, com um bipe cada) aparece no alto da tela, entre o tempo e o aviso da bandeira, num painel
  de transmissão: faixas zebradas que correm em cima e embaixo, o número num anel que esvazia a cada
  segundo (no 0 fica cheio e pisca), "SAFETY CAR" com "entra na pista" / "na pista agora", um marcador
  por número e um giroflex piscando; entra descendo e sai subindo. No fim dela ele
  entra à frente do líder de então (`RaceControl.SC_COUNTDOWN` = 4 s, `sc_countdown`,
  `_send_safety_car`; o HUD é o `RaceModeHud.ScCountdown`; online o servidor manda o que falta em
  `sc_in`, e um servidor antigo só faz o safety car aparecer sem contagem). Quando o
  safety car sai, as peças caídas somem da pista (`CarDamage.clear_debris()`). Um painel no
  topo mostra a instrução da sua situação, com a tecla certa (ou botão, se estiver no controle):
  - quem bateu: "Pressione [K] para voltar aos boxes ou vá sozinho 1:40". O botão (depois do
    popup de confirmação) leva direto ao box para o conserto; dá para ir dirigindo; se não chegar em uma volta (tempo da sua melhor volta,
    ou 110 s), é levado ao box. Levado ao box (botão, tempo esgotado ou bot), a volta em que você
    estava recomeça: ao sair do box e cruzar a linha ela começa de novo, sem contar como completada
    (você perde a distância que tinha andado nela). Indo dirigindo até o box, a volta segue normal.
    Bots batidos vão ao box sozinhos em ~3,5 s;
  - os outros: "Não ultrapasse · não passe o safety car · safety car sai em 18 s" (ou "aguardando
    1 carro batido ir aos boxes").
- **Regras sob amarela** (fica a cargo dos jogadores; quem não segue é punido): não ultrapassar
  — o jogador vê **"DEVOLVA A POSIÇÃO PARA XXX!"** piscando no centro da tela com 12 s para deixar o
  carro passar; se não devolver, **+10 s** (bots: +10 s na hora). Quem é ultrapassado (bot ou outro
  jogador passando você) também vê o aviso **"ULTRAPASSAGEM SOB SAFETY CAR"** com quem passou e o
  que acontece com ele, e "POSIÇÃO DEVOLVIDA" quando ele devolve. A ordem de cada par é lembrada
  durante a amarela (por par, independente da classificação), então vale também a
  ultrapassagem lenta, lado a lado; pode passar quem está nos boxes ou envolvido na batida, e os envolvidos
  podem passar todos para chegar ao box) e não passar o **safety car** (+10 s). O limitador **não
  é obrigatório** sob amarela (só um jeito fácil de andar devagar atrás do safety car). O safety
  car entra à frente do líder com a barra de luzes âmbar piscando, anda a até 180 km/h na linha ideal (mais devagar
  nas curvas, pelo perfil de velocidade) e aparece no minimapa (SC). Quem não bateu pode aproveitar para trocar pneus; isso não muda a bandeira.
- **O safety car** (`blender/build_safety_car.py` → `assets/car/safety_car/safety_car.glb`, ~62 mil
  triângulos): cupê GT de 4,5 m modelado em cima de fotos do safety car da F1 (AMG GT R de 2018).
  - **Proporções da foto lateral:** com a escala pelo entre-eixos de 2,63 m, o nariz fica 0,78 m à
    frente do eixo dianteiro e a traseira 1,0 m atrás do traseiro. A base do para-brisa fica a
    0,91 m, o teto começa em 1,23 m e chega a 1,26 m, a cintura fica a 0,875 m e a tampa traseira a
    0,88 m. Sobreposto à foto na mesma escala, o contorno coincide do nariz à asa.
  - **Carroceria:** capô longo com duas saídas de ar com lâminas, cabine recuada em fastback e
    janela lateral em gota.
  - **Frente:** grade de lâminas verticais com a placa "SAFETY CAR", entradas de ar com lâminas,
    "cortinas" de ar e faróis com LED.
  - **Lateral e base:** saída de ar com friso cromado atrás da roda da frente, maçaneta, splitter e
    saias.
  - **Traseira:** asa baixa (10 cm acima da tampa), difusor com aletas e escape duplo no centro.
  - **Rodas:** 10 raios pretos com aba polida e pinças coloridas.
  - **Barra de luzes:** alta, sobre uma base no meio do teto (onde fica na foto). As âmbar piscam
    alternando esquerda e direita, junto com os LEDs âmbar no alto do para-brisa e do vidro
    traseiro; a verde do meio fica apagada. A placa de trás fica iluminada. À noite (e no
    entardecer) acendem os faróis, e o brilho âmbar ilumina a pista em volta.
  - **Grafismos (como os do carro real):** nas portas, emblema grande com a linha de texto embaixo e
    os blocos pretos inclinados. No capô, "SAFETY CAR / DRIVE SAFELY" com traços, emblema e linha do
    campeonato. Faixa preta com "SAFETY CAR" no para-brisa e no vidro traseiro, que tem também
    "DRIVE SAFELY" embaixo. Emblema acima da placa traseira, e placas claras "SAFETY CAR" na frente
    e atrás.
  - **Emblema:** onde o carro real leva o logo da F1 e o texto da FIA, vai o emblema do campeonato
    do jogo ("SPEEDORU" com a bandeira quadriculada) e "WORLD CHAMPIONSHIP". O jogo só usa marcas
    próprias.
  - **Movimento:** as rodas giram com a velocidade e as da frente esterçam pela curva da linha ideal.
  - **Pinturas:** duas, como a F1, que alterna dois safety cars. Prata com grafismos pretos e pinças
    laranja (a do GT R) em Monza, Suzuka e Sky Aerobase; verde com filetes e pinças limão e letreiros
    brancos em Mônaco, Las Vegas e Atlantis.
  - **Materiais:** os do `.glb` são slots (`SC_Paint`, `SC_Stripe`, `SC_BarAmberL`...) que o jogo
    troca pelos materiais toon da pintura. A carroceria usa o shader da pintura metálica dos carros,
    e o carro fica na camada dos carros (mesma luz de contorno).
  - **"Adesivos":** vidros, faróis, lanternas, grafismos e letreiros são contornos 2D triangulados e
    projetados na carroceria por raycast, alguns milímetros acima. Os letreiros saem da fonte Chakra
    Petch do jogo.
  - **Servidor:** sem janela, o modelo não é montado.
  - **Regenerar:** `blender -b --factory-startup -P blender/build_safety_car.py` (`-- --all-views`
    para mais vistas). Gera o `.glb` e as vistas em `blender/renders/safety_car/`.
- **Fim:** a amarela (com o safety car) dura **no mínimo 30 s** e só termina quando todos os
  carros batidos estão nos boxes (indo pela faixa, parados no box ou levados até ele); aí vem a
  bandeira verde e o safety car sai. **Só na última volta** (do líder) ela dura **10 s** e termina
  mesmo com carro batido ainda indo para o box (se começou antes, contam 10 s a partir da última
  volta) (`tests/last_lap_yellow_test.gd`). Os consertos seguem independentes da bandeira.
- **Resultado:** a tela final mostra o detalhe das penalidades de cada jogador (título, segundos,
  motivo e volta).
- **Pedir passagem:** X (no controle, o botão Share) pisca 4 vezes a luz âmbar nos retrovisores (LED, halo e uma luz
  pequena), como a seta dos carros de rua; aparece para todos, inclusive online (vai no
  instantâneo do carro). Junto toca o som equipado (garagem → Sons): o relé do pisca, uma buzina ou a
  Sirene.
- Bots respeitam tudo: sob amarela seguem o carro da frente mesmo em outra linha (não ultrapassam,
  a não ser quem está nos boxes ou envolvido) e ficam atrás do safety car.
- O **semáforo** tem som: um bipe a cada coluna acesa e um tom agudo quando as luzes apagam.

## Linha ideal

`scripts/race/racing_line_guide.gd`: setas em "V" sobre a trajetória ideal (a mesma dos bots) à
frente do carro do jogador, encostadas no asfalto e levemente inclinadas para a câmera. A cor
compara a sua velocidade de agora com a velocidade ideal de cada trecho (perfil do bot difícil):
**verde** = abaixo do ideal (dá para acelerar), **amarelo** = no limite, **vermelho** = acima
(freie). Modos em Configurações → Jogo ou com L na pista: desligada, só nas frenagens e curvas, ou
completa.

## Menus pelo controle

Todos os menus funcionam com o controle: D-pad/analógico navegam (o primeiro toque foca o primeiro
item, e as telas novas já abrem focadas), A confirma, B volta/fecha, Start pausa na pista (a pausa
tem o botão Garagem). O item focado ganha um contorno no acento secundário, e as listas rolam até
ele.

**Dica de seleção dos menus** (`scripts/ui/focus_hint.gd`, um só, criado pelo `GameSettings`): a
mesma do seletor de pneus, em todos os menus. Ao passar de um item para outro com o controle ou o
teclado toca o toque curto de seleção (`UiSounds.tyre_move`) e um marcador na cor de destaque
desliza do item anterior até o novo e pulsa nele (moldura com cantoneiras, véu que acende e some e a
barra embaixo). Escuta a troca de foco da janela (`Viewport.gui_focus_changed`), sem mexer em cada
tela; com o mouse o marcador some e nada toca, e a troca de foco que não é do jogador (a tela foi
refeita) não toca. **Os quatro lados só movem o foco**; nenhum edita um campo. Os controles que
usam ESQUERDA/DIREITA para si — o controle deslizante (`Slider`) e o carrossel de pistas (meta
`side_edit`) — só são editados depois de confirmados: em foco, os lados passam por eles e aparece a
dica "A editar"; A/Enter entra na edição (marcador amarelo, dica "◄ ► ajustar · B concluir"); B/Esc
ou A concluem, sem voltar a tela (nas Configurações o B em edição não fecha a janela), e CIMA/BAIXO
também concluem. Na sala online, cuja tela se refaz a cada troca de pista, o carrossel novo herda a
edição. **Telas de criação de partida** (Jogar solo, tela dividida e a sala online):
`MultiplayerPanel.link_spatial` liga os quatro lados de cada item ao vizinho daquele lado pela
posição na tela — dos que estão inteiros para aquele lado, o mais próximo, de preferência na mesma
linha (para os lados) ou na mesma coluna (para cima e para baixo). O foco anda sempre na direção
apertada: BAIXO desce pela coluna em que está (na sala, a da corrida ou a dos pilotos, até o
rodapé), ESQUERDA/DIREITA trocam de coluna, e na ponta o foco fica onde está. A busca padrão do
motor escolhia o carrossel, largo e logo acima, em vez do vizinho da mesma linha. As abas, o
conteúdo que rola e os botões fixos entram como grupos empilhados (o rodapé conta como abaixo de
tudo, mesmo com a rolagem). Nessas telas o logo e o contador de créditos saem e o painel sobe até o
topo (`MenuUI.set_tall`, `PANEL_TOP_TALL`), para caberem mais opções sem rolar
(`tests/menu_focus_test.gd`, `tests/ui_nav_test.gd`; `tests/capture_room.gd` confere a sala inteira).

**Paginação no lugar da rolagem** (`scripts/ui/paged_box.gd`): na garagem do menu, a Loja mostra uma
página por vez (o Estúdio e o Piloto viraram listas com rolagem; ver Garagem, acima; o texto a seguir
descreve como eram), com a barra "◄ PÁGINA 2 / 5 ►" embaixo. As
quebras caem entre as linhas do conteúdo (nenhum cartão cortado ao meio; um título de seção não
fica sozinho no fim da página). No controle, L2/R2 passam as páginas e o foco abre sozinho a página
do item (descer do último item abre a seguinte); no mouse, as setas ou a roda. No Estúdio e na
Galeria as abas de categoria ficam fixas à esquerda (a coluna delas tem o seu paginador compacto,
"1/2") e no Piloto os botões das seções ficam fixos em cima (`paged = true` em `StudioPanel`,
`GalleryPanel` e no painel do piloto; o painel da garagem durante a corrida continua rolando).

**Dicas de botão** (`scripts/ui/pad_hints.gd`): com o controle em uso, a interface mostra o desenho
do botão ao lado do que ele faz; com teclado e mouse as dicas somem. Os nomes seguem o controle
ligado (PlayStation: ✕ ○ □ △, L1/R1, L2/R2, Options; Xbox: A B X Y, LB/RB, LT/RT, Start; Nintendo),
inclusive em Configurações › Controles e nos avisos da corrida.

- **Abas**: L1 e R1 nas pontas da barra de abas (garagem, configurações, multiplayer) trocam de aba.
- **Pistas**: L1/R1 dentro do carrossel giram as pistas no Jogar solo e na tela dividida; na sala
  de multiplayer (onde L1/R1 são as abas) quem gira é L2/R2.
- **Botão principal**: Start no canto do botão CORRER (solo, tela dividida), LARGAR (anfitrião da
  sala) ou MARCAR PRONTO (os outros); △/Y adiciona a pista ao torneio e abre o manual na página
  inicial.
- **Rodapé**: cada tela resume os botões que valem nela ("✕ Selecionar · ○ Voltar · L1 R1 Abas ·
  Start Largar"); os painéis da corrida (pausa, resultado, votação) também.

## Manual do jogo

O botão **?** no canto da página inicial (F1 em qualquer tela do menu; △/Y no controle) abre o
manual (`scripts/menu/manual_panel.gd`): capítulos à esquerda (primeiros passos, controles, pneus,
bateria/DRS/vácuo, boxes, regras e penalidades, multiplayer e torneios, câmeras e tela) e o texto à
direita. O capítulo de controles lista cada ação com a tecla e o botão configurados agora; os
outros mostram as teclas certas no meio do texto. O capítulo dos pneus fica em
`scripts/menu/manual_tyres.gd`, para acompanhar o modelo dos pneus.

## Bateria, boost, marcas de pneu e sombra

- **Bateria** (`F1Car.battery`, barra no HUD): frear recarrega (mais em alta velocidade) até 100%;
  segurar Alt esquerdo gasta a bateria num **boost** do motor elétrico (`boost_force`, ~4,5 s de
  bateria cheia). A força é de 7350 N: os 4200 N do código nativo mais 75% (`F1Car.BATTERY_FORCE`,
  aplicada no `_ready` do carro, sem recompilar a DLL; com 4200 N o ganho era de ~45 km/h na reta). Parâmetros no grupo "Bateria e boost" do `F1Car`.
- **Efeitos** (`scripts/car/car_effects.gd`): durante o boost as rodas brilham na cor
  `CarConfig.boost_color` (escolhida na garagem), acendem luzes, deixam um rastro de luz
  (`TrailRibbon`) e partículas de pó mágico; som próprio no `CarAudio`.
- **Rodas no boost:** aro, pneu e faixa do pneu bem brilhantes na cor do boost, além da luz no chão.
- **Neon embaixo do carro** (garagem → Pintura: "Neon embaixo do carro" + cor): brilho no chão
  (`Decal` emissivo), luzes sob o assoalho e tubos de neon nas laterais; fraco de dia e forte à noite.
- **Aura** (rastro de partículas; `scripts/car/car_particles.gd`, `CarConfig.trail`; garagem → Aura):
  o carro solta **pétalas de sakura**, **estrelinhas** coloridas, **bolhas de sabão** (iridescentes, que
  estouram), **flocos de neve**, **fogo no chão** (uma faixa de fogo contínua atrás de cada roda
  traseira — fita virada para a câmera, presa ao chão —, brilho no asfalto, chamas curtas e brasas,
  com luz laranja), **raios no chão** (atrás de cada roda traseira, uma faixa deitada no asfalto em
  que fios de raio serpenteiam por onde a roda passou e ficam ali uns 2,5 s, dançando no lugar, até
  se desfazerem em pedaços — fita presa ao chão, `car_bolt_trail.gdshader` —, com faíscas pulando do
  chão e uma luz que pisca, tudo na cor escolhida (as mesmas oito opções dos Raios, em garagem → Aura,
  embaixo das auras; `CarConfig.trail_color`, guardada no perfil junto com as cores dos efeitos
  extras); parado na vitrine da garagem, uma amostra da faixa atrás de cada roda), **brasas** com fumaça escura, **chuva de moedas**
  de ouro girando, **fumaça colorida** (nas 3 cores da pintura) ou um **arco-íris** (faixa de sete
  cores saindo da traseira, `car_rainbow_trail.gdshader`, translúcida — `opacity` 0,27: a pista e os
  carros aparecem através dela — e se desfazendo no fim, com estrelinhas discretas). As formas são desenhadas no shader (`shaders/car/car_particle.gdshader`, sem textura;
  as faixas de fogo em `car_fire_trail.gdshader`). Parado, só aparece na vitrine da garagem (fraco,
  de amostra; meta `showcase` do carro do menu); na pista só sai com o carro andando, cheio a partir
  de ~140 km/h. Tamanho: `CarParticles.SIZE` (0,6). As partículas nascem no mundo e herdam parte da velocidade
  do carro, com um arrasto que cresce com a velocidade: formam o rastro logo atrás do carro, visível
  na câmera de perseguição (a velocidade vai ao `RenderingServer` no `frame_pre_draw`, porque o
  `GPUParticles3D` grava a dele a cada quadro). A turbulência (bolhas, pétalas, neve, brasas) só vale
  com o carro devagar. Somem perto da câmera. A velocidade sai do quanto o carro andou, então vale
  também nos carros dos outros jogadores online (o rastro vai no equipamento). O servidor nem cria
  (tira o `Effects` inteiro).
- **Efeitos extras** (`scripts/car/car_extra_fx.gd`, `CarConfig.extra_fx` e `extra_fx_color`; garagem →
  Efeitos extras; itens do tipo `fx`): não são rastro, aparecem em momentos da pilotagem, e cada um tem
  cores de opção (`ShopCatalog.FX_COLORS`, oito por efeito; a primeira é a padrão e o perfil guarda a
  escolhida de cada efeito em `equipped["fx_colors"]`). Um equipado por vez, junto com a aura.
  - **Fogo de escapamento** (`exhaust_fire`, Roleta Dragão, épico): duas chamas saindo dos lados da
    estrutura traseira, com fagulhas nos estouros fortes e uma luz na cor da chama. Aparecem ao **subir
    a marcha** (estouro cheio), ao **reduzir** (mais fraco), ao **pisar fundo depois de aliviar** (0,25 s
    ou mais com o pé fora), ao **aliviar em giro alto** (acima de 8.500 rpm, o mesmo momento do ronco
    do escapamento) e, enquanto o carro **acelera no limite da
    marcha**, de tempos em tempos (um estouro, um descanso de 0,25 a 0,6 s com a chama apagada, outro
    estouro). A chama nunca fica acesa direto: acende, some em menos de meio segundo e pode acender de
    novo; entre duas chamas há sempre um instante apagado (0,15 s ou mais), e um estouro pedido com a
    chama ainda acesa não sai (reduções em sequência não viram metralhadora). Cada estouro faz o
    **estalo do escapamento** (os sons de estouro do `CarAudio`, mais forte nos estouros mais fortes,
    ouvido também pelos outros); com o fogo equipado os estalos avulsos do motor ficam desligados, para
    não dobrar. A chama é uma malha em gota com o shader `car_exhaust_flame.gdshader`,
    desenhada como desenho animado: o calor cai da saída para a ponta e do meio para a borda, um ruído
    que corre para trás rói a forma em línguas (os vértices também incham e encolhem) e o calor vira
    quatro bandas de cor chapadas (borda escura, corpo na cor escolhida, dentro mais claro, miolo quase
    branco). Num estouro a chama sai comprida e, no fim, solta-se da saída; brasas na cor do fogo saem junto e a saída dá um clarão a cada estouro. O
    tamanho vai por uniforme, não pela escala do nó (com a interpolação de física a escala chegava um
    quadro atrasada).
  - **Raios** (`lightning`, Roleta Neon, lendário; eram uma aura, o id do item continua
    `trail_lightning` e quem estava com eles equipados continua): arcos elétricos finos que saltam por
    cima da carroceria em duas direções — sete de um lado do carro ao outro, da traseira à frente (os
    dos eixos de roda a roda), e seis de trás para a frente (sobre o bico, a cobertura do motor, os dois
    sidepods e, dos dois lados, de roda a roda) —, com faíscas no chão e clarões, só ao **subir a marcha** (quase todos os arcos de uma
    vez) e enquanto o carro **acelera no limite da marcha** (menos arcos ao mesmo tempo). Cada arco é
    uma fita virada para a câmera com o shader `car_lightning_arc.gdshader`: meia elipse no plano
    transversal do carro, quebrada em zigue-zague por nós sorteados de novo 18 vezes por segundo; a
    cada sorteio o arco muda de forma e de altura, anda um pouco para a frente ou para trás, inclina e
    pode ficar apagado. O risco claro tem menos de 2 cm de largura (os primeiros raios, que caíam de
    cima para baixo, tinham uns 3,5 cm).
  - "No limite da marcha" = com 60% ou mais de acelerador e o giro a menos de 600 rpm do teto: o giro
    de troca (câmbio automático) ou o corte (manual); em neutro, o teto do motor girando solto (97% do
    giro máximo); parado em 1ª (segurando no freio), o giro de largada, onde a embreagem patina. Só a
    ré fica de fora (`rev_limit` no script). Os momentos saem da marcha, do giro e do
    acelerador (`Trigger` no script), que todo carro tem, então valem também nos carros dos outros
    online (vêm no instantâneo). Na vitrine da garagem o efeito se repete sozinho, de amostra; parado na
    pista não aparece. Online o efeito e a cor vão no equipamento, como a aura; um servidor de versão
    anterior não conhece os campos novos e o jogo mantém os do aparelho (os outros jogadores só veem
    quando o servidor for atualizado).
- **Faíscas de frenagem** (todo carro, não é item): numa frenagem forte o assoalho raspa e solta
  faíscas brilhantes — só se o carro estava a 250 km/h ou mais no começo da frenagem e segura o
  freio por mais de 1 s; param ao soltar o freio ou abaixo de 120 km/h
  (`CarParticles.brake_spark_state`). Valem para o jogador, os bots e os carros dos outros (o freio
  vem no snapshot).
- **Sons** (garagem → Sons, itens do tipo `signal`, `CarConfig.pass_light`; era a categoria "Luz de
  ultrapassagem"): o som do carro ao pedir passagem (X), junto com o pisca dos retrovisores. Padrão: o
  pisca âmbar com o relé ("tic-tac"). **Buzina clássica** (`horn`, Roleta Neon, incomum): duas cornetas
  de disco, um toque curto e um comprido ("bi-biip", 0,64 s), repetida a cada segundo enquanto o pisca
  dura. **Buzina a ar** (`airhorn`, Roleta Dragão, raro): três cornetas graves que entram subindo o tom
  e saem caindo (1,74 s, uma vez por pedido). Com as buzinas o pisca continua âmbar. **Sirene**
  (`police`, exclusivo da conquista Interceptor): os dois LEDs alternam vermelho e azul, oito trocas
  por segundo, com o halo e a luz junto (`F1Car.SirenBlinker`), e toca a sirene. Os sons são gerados
  por código (`CarSignalSounds`: as buzinas por tabela de onda, na primeira vez que o carro as
  equipa) e tocam no carro (os outros ouvem). Na garagem a prévia pisca sem parar e a buzina toca só
  a cada 4 s. Online vai no equipamento, como o rastro.
- **Luz traseira de F1:** a lanterna central e os LEDs das placas da asa traseira ganham material
  próprio e piscam (~4 Hz) quando o carro freia (recuperando energia), com clarão e, à noite, luz
  vermelha no chão atrás do carro. Os LEDs do volante não são afetados.
- **Marcas de pneu:** fitas escuras no asfalto/zebra ao frear forte, travar, patinar ou derrapar;
  somem em ~45 s. Só os carros a até 150 m da câmera deixam marcas (e fumaça/pó dos pneus).
- **Sombra de contato:** uma mancha escura esfumada no chão, debaixo e em volta do carro (a planta
  dele — assoalho, asas e as quatro rodas — passando ~50 cm para fora), sempre visível: à noite, com
  o sol baixo e **na sombra dos prédios e das arquibancadas**, onde o carro não tem sombra do sol; de
  dia, ao sol, ela fica por baixo da sombra do sol. É uma caixa em volta do assoalho com o shader
  `shaders/car/car_ground_shadow.gdshader` (`CarEffects._build_shadow`): lê a profundidade da tela,
  acha o ponto do chão dentro da caixa e mistura preto por cima da imagem pronta — então escurece
  também o **reflexo e o brilho do piso** (os riscos de neon de Las Vegas, o molhado à noite), que
  um `Decal` não alcança. Só pinta a faixa de altura do chão (a carroceria fica de fora; some aos
  poucos com o carro no ar), mais forte à noite (`shadow_opacity` 0,46 de dia, `shadow_opacity_night`
  0,66), um material só para todos os carros e sem script por quadro. Antes era um `Decal` do tamanho
  exato do carro: ficava todo escondido debaixo dele, e à noite ou na sombra (a reta dos boxes de Las
  Vegas inteira) o carro parecia flutuar, sem sombra nenhuma.
  O carro fica só na camada `CarAssembly.CAR_LAYER` (o neon de baixo e a luz de contorno não pintam a
  carroceria).

## Dano e destruição

`scripts/car/car_damage.gd` (nó `Damage` em `f1_car.tscn`). Peças com resistência própria: asa
dianteira esquerda/direita, bico, asa traseira, sidepods, retrovisores, cobertura do motor, assoalho,
suspensão de cada canto e o motor. As malhas são copiadas (e as de dois lados cortadas ao meio) ao
montar o carro, para poderem ser deformadas.

- **Batida:** os contatos do corpo chegam por `F1Car._integrate_forces` (contact monitor). O impulso é
  o reportado pela física ou estimado por massa × Δv na direção da normal (o Jolt às vezes reporta 0
  no passo da batida). Acima de `impulse_threshold` tira resistência das peças perto do ponto
  (alcance ~1 m; batidas fortes propagam 30% do choque até ~2 m) × fragilidade da peça.
- **Visual:** a malha é amassada em volta do ponto; peças com < 60% ficam soltas (caídas e
  balançando com o vento); com 0% se soltam e viram `RigidBody3D` na pista (casco convexo, colidem
  com o carro). O bico leva a asa junto; a suspensão quebrada solta a roda e o canto do carro
  arrasta no chão. Faíscas (`GPUParticles3D`), lascas de fibra de carbono, fumaça do motor ferido,
  sons de raspagem e de peça quebrando.
- **Física:** sem asa dianteira o carro sai de frente (downforce dianteira cai até 40%), sem asa
  traseira sai de traseira (e tem menos arrasto); peças danificadas aumentam o arrasto; motor
  ferido perde potência; braço de suspensão torto faz a roda apontar para um lado (o carro puxa) e
  tira aderência.
- **HUD:** o carro visto de cima com cada peça colorida pela resistência (painel CARRO do
  `CarCluster`).
- Barreiras: colisão em blocos sólidos (paredes finas deixavam o carro atravessar), atrito baixo;
  o carro usa detecção contínua de colisão (CCD).

## Iluminação

`scenes/env/daylight.tscn` (`Daylight`) é instanciada nas duas cenas. Iluminação de **três pontos**:

- **Principal** (`Sun`): o sol, com sombras em 4 cascatas até 320 m (mapa 8192, filtro suave).
  Mude a hora do dia com `sun_elevation` / `sun_azimuth` (a cor esquenta perto do horizonte).
- **Preenchimento** (`Fill`): luz fria e fraca vinda do lado da câmera oposto ao sol; clareia o que
  está na sombra.
- **Contorno** (`Rim`): luz quente vinda de trás do carro, contra a câmera, desenhando a silhueta.
  Só ilumina a camada `CarAssembly.CAR_LAYER` (as malhas do carro), para não clarear o cenário.

Fill e Rim acompanham a câmera ativa durante o jogo, não projetam sombra nem aparecem no céu
(energia e ângulos no inspetor do `Daylight`). O ambiente tem céu anime, luz ambiente mista,
tonemapping ACES, SSAO leve, bloom suave e **neblina**: exponencial com perspectiva aérea para a
distância e uma névoa baixa volumétrica (`FogVolume` "GroundMist" com queda por altura) que se
acumula perto do chão e nos vales (as duas a 72% da densidade dos presets, `Daylight.FOG_SCALE`).
MSAA 4x no projeto. Na garagem o carro assenta na plataforma e fica preso nela (nivelado e
congelado; solta para assentar de novo quando a engenharia muda).

### Estilo do cenário

As regras que todo item de pista segue, em todas as pistas, para as coisas combinarem umas com as
outras (personagem em cel sobre cenário pintado):

- **Contorno anime só nos personagens.** A linha do `shaders/outline_post.gdshader` é dos **carros**
  (jogador, rivais, safety car, piloto), dos **balões de mascote** e dos **bichos do mar** de
  Atlantis. **Nada do cenário leva contorno**, em nenhuma pista: asfalto, terreno, grama, árvores e
  palmeiras, prédios, barreiras, alambrado, arquibancadas e público, boxes, vidros, anúncios e
  painéis, postes, pórticos, pontes, túneis, barcos, mobiliário de rua, marcos de Las Vegas, o metal
  da Sky Aerobase, a pedra de Atlantis, os brinquedos, as nuvens e as pelúcias da Rainbow Raceway e
  a pedra, a madeira, os panos e as estátuas do Circuito Vale Real.
  Antes havia mistura (em Mônaco os iates e os guarda-sóis tinham linha preta grossa ao lado de
  prédios sem linha nenhuma; em Las Vegas, as palmeiras e as passarelas).
- **Como se marca:** o contorno lê a rugosidade gravada pelo material. **`ROUGHNESS` 0 ou 1 = sem
  contorno** (até 0,02 de distância de 0 ou de 1: 1 para o que é fosco e não tem reflexo, 0 a 0,015
  para o que tem brilho, como plástico, vidro e metal); qualquer valor no meio desenha a linha. Os
  materiais do cenário (`TrackMaterials`, `building*`, `candy*`, `metal_plate*`, `glass`,
  `vegas_icon`, `city_ground`, `boat`, `balloon`…) gravam sempre um dos dois extremos e não têm mais
  a opção `no_outline`. (O limite antigo deixava passar o 0,015 — que o canal de 7 bits arredonda
  para 2/127 —, e o plástico da Rainbow, o metal da Sky Aerobase e três marcos de Las Vegas saíam
  com linha mesmo marcados como "sem contorno".) Exceção: o asfalto com reflexo (todas as
  pistas: veja "Asfalto com reflexo" abaixo) precisa da rugosidade de verdade para refletir; como é
  chão, só aparece linha na borda de um trecho elevado.
- **O carro nunca perde a linha.** `car_paint.gdshader` e `car_rim.gdshader` prendem a rugosidade
  entre 0,04 e 0,96: a pintura **Fosca** (rugosidade 1) deixava a carroceria sem contorno, só com as
  outras peças contornadas.
- **Luz toon no que é sólido.** Construções, objetos, árvores e chão usam `diffuse_toon` (dois
  degraus de luz, com `RIM` claro na borda; no estilo realista viram Burley, e nas pistas com
  desgaste a borda some: veja "Desgaste do tempo" abaixo). Fogem disso de propósito, por material: a **pelúcia**,
  a **lã** e o **leito/rocha de Atlantis** (`diffuse_lambert_wrap`, luz envolvente, sem degrau), o
  **metal da Sky Aerobase** (`diffuse_burley` + reflexo), a **água** e o **vidro transparente**
  (reflexo de verdade). Neon, LED, telões, feixes e hologramas são `unshaded` (só acendem).
- **Vegetação com o shader das árvores.** Tudo o que é planta usa `tree*.gdshader` /
  `pine_fill` / `leaf` / `grass` (vento, paleta do ambiente, sem contorno) — inclusive as palmeiras
  de Mônaco e de Las Vegas, que usavam o material das construções e pareciam recortes de papel.
- **Como conferir:** `tests/style_inventory.gd` lista os materiais de uma pista com o modo de luz e
  marca os que levam contorno; `tests/style_shots.gd` tira as mesmas vistas em qualquer pista, cada
  uma também com a máscara do contorno (magenta = sem linha).

Postes e pilares continuam em `MeshBuilder.posts()` / `TrackMaterials.plain()` (material liso, sem
juntas de painel).

### Desgaste do tempo (pistas reais e Vale Real)

Nas pistas reais (**Monza, Suzuka, Mônaco, Las Vegas**) e no **Circuito Vale Real** o cenário deixa
a cara de pintado à mão: os shaders misturam ruídos (em espaço de mundo, então nada se repete de
uma peça para outra) para simular sujeira, limo e defeitos do tempo, cada material com o seu tipo.
As outras pistas de fantasia (Rainbow Raceway, Atlantis Abyss, Sky Aerobase) continuam com o desenho
limpo.

- **Como liga:** o uniform global `weathering` (declarado no `project.godot`, 0 a 1) é posto pelo
  `RaceTrack` ao gerar cada pista: 1, menos no céu, no fundo do mar e nas nuvens. As funções ficam
  em `shaders/track/weathering.gdshaderinc` (prefixo `wx_`) e com 0 devolvem a cor sem mexer.
- **O que cada material recebe:**
  - **Concreto, reboco, pintura** (`building_common`: barreiras, boxes, arquibancadas, objetos,
    casas): menos saturação, os brancos de papel escurecem para tom de concreto, variação de tom
    larga, poros, manchas de umidade, **escorridos de chuva** nas faces de pé, terra acumulada no
    que olha para cima e respingo de terra no pé das paredes (`wx_aged`).
  - **Pedra da Vale Real** (`castle_stone`): o mesmo, mais **limo e musgo** nas juntas, no alto dos
    blocos e em manchas, e pintas de líquen (`wx_moss`); a **madeira** acinzenta e mancha nas pontas
    (`wx_wood`); os **telhados** ganham musgo entre as telhas.
  - **Ferro, aço e ouro da Vale Real** (`royal_iron.gdshader`, no lugar do StandardMaterial3D de
    `RoyalLook.metal()`): o ferro escuro enferruja em pintas e escorridos (`wx_rust`); o aço claro e
    o ouro só embaçam.
  - **Prédios da cidade** (`city_building`): o desgaste do concreto fora do vidro, mais um
    escorrido escuro debaixo de cada janela.
  - **Chão da cidade** (`city_ground`): pisos mais escuros, manchados, com chiclete, óleo, juntas
    sujas e faixas mais pisadas; jardins com grama de verdade e terra aparecendo; muros de arrimo
    com limo nas juntas.
  - **Terreno** (`terrain`): grama menos saturada, com variação de tom e **manchas de grama seca**
    (`wx_grass`), **terra exposta e lama** em manchas (`wx_soil`, mais nas encostas suaves), faixas
    de corte mais discretas, rocha com escorridos e musgo no alto dos penhascos. A **grama 3D**
    usa as mesmas contas (some onde o chão é terra) e ganha pontas secas e lâminas mortas.
  - **Árvores e pinheiros** (`tree`, `tree_leafy`, `pine_fill`): sem a borda dura dos tufos de cel,
    tufos em duas escalas, a parte de baixo da copa mais escura, **folhas e agulhas secas** em
    manchas; casca irregular com musgo no pé do tronco. **Folhas no chão** (`leaf`) ficam secas.
  - **Piso da pista** (`track_surface_common`, pelo `wear_kind` que o `TrackMaterials.surface()`
    põe): **asfalto** com tons de remendo e de piso gasto, brita aparecendo, **manchas de óleo**
    (mais lisas, brilham um pouco) e **rachaduras** — uma rede de trincas tirada das bordas de
    células de Voronoi (`crack_cells`: trechos retos que mudam de direção nas quinas, serrilhados
    por um ruído fino), da qual só uma parte aparece, com falhas, largura que varia (medida em
    metros), borda lascada mais clara, ramos finos e, em parte delas, a faixa fosca do piche velho;
    em manchas pequenas, o "couro de jacaré" (placas de ~40 cm). A primeira versão era o contorno
    de um ruído suave e parecia risco desenhado no chão; **zebras** com a tinta lascada,
    borracha preta e terra; **cascalho** com poeira; **faixas pintadas** falhando; **cimento dos
    boxes** com óleo e marcas de pneu.
  - **Anúncios e panos de brasão** (`ad_board.gdshader`, no lugar do StandardMaterial3D de
    `TrackMaterials.ads()`): impressão desbotada, encardida e com escorridos.
  - **Vidro** sem as faixas diagonais de desenho, com película de poeira e marcas de chuva;
    **alambrado** com manchas e pontos de ferrugem; **bandeiras** e **estandartes** desbotados, a
    barra de baixo dos panos encardida; **barcos** de Mônaco com limo na linha d'água.
- **No estilo realista**, nessas pistas, a borda de luz (`RIM`, coisa de desenho) some e o relevo
  do normal map fica também à noite (no toon ele vira manchas). No estilo anime o desgaste aparece
  igual, com a luz toon.
- **Custo:** medido no laptop (RTX 3050), mesmas câmeras alternando `weathering` 0 e 1: Monza 13,9
  → 14,3 ms de GPU, Mônaco 7,4 → 7,3, Vale Real 14,1 → 14,0 (dentro da variação da máquina).
- **Como conferir:** `tests/style_shots.gd` (as mesmas vistas em qualquer pista) e, para a Vale Real,
  `tests/vale_real_shots.gd`.

### Asfalto com reflexo

O chão espelhado é da **chuva**; no seco o asfalto é fosco de dia e, à noite, guarda metade do
reflexo que tinha até a 0.18.0:

- **Seco, de dia:** asfalto fosco (`day_roughness` 0,9, `day_specular` 0,2 em todos os presets),
  sem o brilho acetinado de antes. O cimento polido dos boxes continua acetinado.
- **Seco, à noite:** o asfalto escurece e as luzes da pista (refletores, postes, lanternas dos
  carros) deixam o clarão no chão, com as luzes distantes em **riscos de cor** que vêm do horizonte
  até a câmera, tudo com **metade da força** de antes (`NIGHT_DRY_SHINE` 0,5).
- **Chuva (dia ou noite):** o uniform global `rain_wet` (posto pelo `Daylight.rain`) leva o
  asfalto ao molhado inteiro: mais escuro, liso e espelhado, com poças mais lisas e os **anéis das
  gotas** se abrindo no chão; à noite os riscos de cor voltam com a força toda.
- **As luzes de cada lugar** (`TrackMaterials.SHINE`, escolhido pelo `RaceTrack`): **autódromos**
  (Monza e Suzuka: branco frio e quente dos refletores e algumas cores das placas), **Mônaco** (o
  âmbar das ruas, janelas, o turquesa dos iates), **Las Vegas** (o neon dos cassinos, o mais forte
  e com o asfalto quase preto), **Sky Aerobase** (ciano, azul e roxo dos LEDs) e **Vale Real** (o
  laranja do fogo das tochas e dos braseiros e o âmbar das lanternas e das janelas). Cada preset tem o
  brilho de dia (`day_roughness`, `day_specular`), quanto escurece à noite (`neon_dark`), o molhado
  (`neon_roughness`, `neon_specular`), a força dos riscos (`neon_reflect`) e as 8 cores sorteadas
  (`neon_tones`).
- **Onde:** `SURFACE_NEON` no `track_surface_common.gdshaderinc`, nos shaders
  `track_surface_neon.gdshader` (toon) e `track_surface_neon_smooth.gdshader` (Sky Aerobase, sem o
  degrau do toon). Vale para o asfalto da pista, dos boxes, das áreas de escape e das ruas da
  cidade; zebras, brita e pintura continuam foscas. A **Rainbow Raceway** (verniz,
  `track_surface_gloss.gdshader`) e a **Atlantis Abyss** (placas de vidro,
  `track_surface_hex.gdshader`) já tinham o reflexo delas e não mudaram.
- A sombra de contato do carro escurece também esse reflexo (veja "Bateria, boost, marcas de pneu e
  sombra").

**Texturas das construções:** `shaders/track/building*.gdshader` misturam a cor de vértice com três
texturas projetadas no espaço do objeto (`assets/track/textures/`, geradas por
`python tools/generate_textures.py` — pode trocar por imagens próprias com o mesmo nome):
`material_detail.png` (grão do concreto/pintura, em duas escalas), `grime.png` (manchas e escorridos)
e `deform_normal.png` (normal map de amassados e ondulações). Também juntas de painéis, sujeira perto
do chão e atenuação do relevo onde o toon cintilaria (usa o global `sun_dir_world`, atualizado pelo
`Daylight`). Vidro anime (`glass.gdshader`: reflexo, faixas diagonais, fresnel) nos boxes, nas janelas
dos vilarejos e nos camarotes no alto das arquibancadas cobertas.

## Horários e ambientes

`Daylight` tem `time_of_day` (dia, entardecer, noite) e `biome` (verão, outono, sakura, fantasia);
os presets ficam em `scripts/world/daylight_presets.gd`. Trocar é instantâneo, sem reconstruir a pista:

- **Horário:** sol (ou lua), céu (degradê, nuvens, estrelas e lua à noite), luz ambiente, neblina e
  luzes de três pontos. À noite (e fraco no entardecer) os postes acendem com `SpotLight3D` reais de
  luz branca apontados para a pista (em todas as pistas os postes ficam a 60% do intervalo do
  layout, `TrackProps.LIGHT_DENSITY`, e a área iluminada é 1,3× maior, `LIGHT_REACH`), as garagens
  acendem e as janelas de vidro brilham. A noite tem luz ambiente e exposição um pouco mais altas.
- **Ambiente:** as cores da grama, das copas e das folhas vêm de uniforms globais de shader
  (`grass_*`, `leaf_*`, `leaf_mix`, `conifer_mix`, `petals`), usados pelo terreno, grama 3D, árvores
  e folhas. Outono: grama e árvores laranja/vermelho/amarelo, pinheiros verdes, algumas folhas na
  pista. Sakura: árvores rosa/branco/verde, pétalas caindo, algumas na pista e muitas no chão.
  Fantasia: grama rosa, árvores roxas e céu verde-água.
- Nós que reagem ao ambiente entram no grupo `mood_aware` e recebem `apply_mood(horário, ambiente)`.
- **Noite mais visível:** o preset da noite tem mais luar (0,27 em vez de 0,16), mais luz ambiente
  (0,43 em vez de 0,3), preenchimento e contorno um pouco mais fortes e o céu um tom acima; a
  exposição quase não mudou (1,18), para neons e refletores não estourarem. As pistas com luz
  própria (Atlantis, por exemplo) subiram junto.
- **Clima (chuva):** `Daylight.rain_amount` (0 a 1: quanto chove) mistura o preset do horário com
  o `DaylightPresets.rainy(horário, quanto)` (céu encoberto e cinza, sol fraco e difuso, mais
  neblina), e `Daylight.set_wet` põe o uniform global `rain_wet` (asfalto molhado, veja "Asfalto
  com reflexo") em quanto a pista está molhada; `Daylight.rain = true/false` liga ou desliga os
  dois de uma vez. A chuva pode começar e parar durante a corrida (veja "Clima e chuva"). O efeito da chuva é o `scripts/world/rain_fx.gd`,
  feito para custar pouco: **uma malha só** (um cilindro em volta da câmera, desenhado em espaço de
  câmera pelo `shaders/track/rain_streaks.gdshader`, com três camadas de riscos calculadas no
  shader: nenhuma partícula de gota), os anéis das gotas no próprio shader do asfalto, um **spray**
  de poucas partículas atrás de cada carro acima de 9 m/s (reusa a malha da fumaça dos pneus) e um
  laço de 2 s de ruído de chuva sintetizado, baixo. Funciona na tela dividida (a malha segue a
  câmera de cada tela). Numa corrida sem chuva no plano nada disso existe na cena; numa com chuva
  o efeito nasce no carregamento, invisível e calado até ela chegar.

## Sons do carro

Todos os sons são sintetizados por `tools/generate_car_sounds.py` (Python + numpy) em
`assets/audio/car/` — não há gravações. Para mudar o timbre, edite o script e rode
`python tools/generate_car_sounds.py`.

- **Motor:** V6 de 4 tempos por síntese aditiva: harmônicos da frequência de disparo (3 por volta),
  ordens do virabrequim e meias-ordens (cilindros desiguais), envelope de ressonâncias do escapamento
  (mais brilhante com carga), flutuações lentas e ruído de combustão pulsando; sem distorção dura
  nem aliasing. Loops de 2 s em 7 giros (4000–13000 rpm), com e sem carga. O nó `Audio`
  (`CarAudio`, em `f1_car.tscn`) mistura os dois loops vizinhos do giro atual (equal power), ajusta
  o pitch pelo rpm e troca carga/sem carga pelo acelerador; corte de ignição no limitador.
- **Camadas:** turbo, assobio das engrenagens (forte ao aliviar), vento, pneu cantando (no limite
  de aderência: o guincho agudo do pneu derrapando — uma voz perto de 1,9 kHz cujo tom anda devagar e
  treme rápido, como a borracha agarrando e soltando no asfalto, harmônicos abafados, uma segunda voz
  em ~2,7 kHz que entra e sai, rajadas curtas e chiado de 2 a 7 kHz), pneu arrastando (travado/patinando:
  atrito áspero de 400 Hz a 3,2 kHz), brita, grama e zebra (as batidas seguem a velocidade).
- **Sons curtos:** trocas de marcha (subida com estalo, redução com "blip"), **ronco do escapamento**
  ao tirar o pé em giro alto (um "brap-brap" por alívio: 3 a 6 pulsos de 90–130 Hz com sopro
  filtrado, um estalo curto no começo de cada um, ressonância do cano em 300–700 Hz e quase nada acima
  de 4 kHz, para não virar pipoca; os mesmos sons são o estalo do Fogo de escapamento), DRS e batidas
  (detectadas por desaceleração brusca).
- **Mixagem:** `default_bus_layout.tres` — bus `Car` (o seu carro) com compressor e um passa-baixa
  ligado só na câmera do piloto (som abafado pelo capacete); limitador no `Master`. Os sons são 3D
  com efeito Doppler. Volumes na garagem (Tab → Som) e no inspetor do nó `Audio`.
- **Plateia** (`scripts/track/crowd_audio.gd`, sons de `tools/generate_crowd_sounds.py` em
  `assets/audio/crowd/`): murmúrio baixo em loop em alto-falantes ao longo de cada arquibancada
  (só tocam perto da câmera), palmas e torcida de vez em quando, quando o seu carro passa rápido
  perto, na largada e na sua chegada. Bus `Crowd`. Volume medido contra o motor na reta dos boxes:
  ~4 dB abaixo dos carros, com presença na faixa da voz (1–4 kHz) para não sumir sob o motor. Tudo
  sintetizado: o murmúrio são ~260 vozes falando (cada sílaba uma vogal com formantes F1/F2/F3 reais,
  excitada por ruído e pulsos glotais com entonação), a torcida um "uuuh/aaah" subindo de tom com
  gritos e assobios, palmas aleatórias, **buzinas de ar** (a corneta de arquibancada; espontâneas,
  na passagem do carro, largada e chegada) e eco de estádio.
- **Marcha lenta:** cada carro tem a marcha lenta um pouco diferente (giro com leve oscilação e
  combustão irregular nos loops de giro baixo) e os rivais parados ficam mais baixos — antes os 10
  carros no grid no mesmo giro somavam um zumbido de tom puro de 200 Hz
  (`tests/audio_hum_probe.gd` grava a saída silenciando um bus de cada vez).
- **Carros em volta** (bots e outros jogadores, `CarAudio.make_rival`): bus próprio `Rivals` (o
  compressor do seu motor não os abafa; o volume "Carro" vale para os dois), som que chega de mais
  longe, estéreo mais marcado (dá para saber de que lado vem) e até +7 dB quando o carro está perto
  da câmera — ao lado ou colado atrás.

## Música

Seis faixas em `assets/audio/music/` (MP3, ~1 min cada, importadas em loop — `loop=true` no
`.import`): Pista Neon (`pista_neon.mp3`), Turbo Disco, Retro Racer, Sakura Drift, Dragon Rush e
Samba Turbo.

O menu principal tem o próprio tema (Pista Neon, em loop); ao trocar de cena a música corta para
a da pista e vice-versa. Na pista, o autoload `Music` (`scripts/audio/music_player.gd`) toca no bus "Music": em **playlist** (padrão,
cada faixa toca duas vezes e passa para a próxima com crossfade de 3 s) ou uma faixa fixa em loop
(Configurações → Áudio). Ao importar uma música nova, marque o loop na importação.

## Configurações

F10 (em qualquer momento), ou o botão **Configurações** no menu inicial, na pausa e na garagem.
Autoload `Settings` (`scripts/settings/game_settings.gd`); menu em `scripts/settings/settings_menu.gd`.
Tudo é aplicado na hora e salvo em `user://settings.cfg`
(`%APPDATA%/Godot/app_userdata/Speedoru/` no Windows).

- **Controles:** todas as ações remapeáveis, uma tecla de teclado e um botão/eixo de controle por
  ação (clique, aperte a nova; Esc cancela, Backspace apaga). Conflitos aparecem em amarelo. As
  teclas que eram fixas no código (pausa, ajuda, páginas da classificação, pneu do pit, F10) viraram
  ações também.
- **Tela:** janela / tela cheia / tela cheia exclusiva, resolução da janela, VSync (desligada,
  ligada, adaptativa, mailbox), limite de FPS, escala da interface (automática pela janela, ou
  75–150%), campo de visão da câmera, estilo da interface (Speedoru ou Retrô) e paleta (Retrô).
- **Estilo visual** (Gráficos › Estilo visual, `scripts/world/render_style.gd`): **Realista**
  (o padrão) ou **Anime** (sombra chapada, borda de luz e o traço de contorno). O realista troca os
  shaders da cena na hora, sem arquivos novos: todo `ShaderMaterial` cujo shader usa
  `diffuse_toon`/`specular_toon` ganha uma variante do mesmo shader com `diffuse_burley` e
  `specular_schlick_ggx` (compilada uma vez por shader), os `StandardMaterial3D` toon passam para
  Burley + GGX sem borda de luz e o que era "quase metal" (metallic ≥ 0,5) vira metal de verdade;
  a pintura lisa ganha verniz, as rodas trocam o reflexo desenhado por metal de verdade (a base
  clareia para prata conforme o acabamento e leva um verniz espelhado por cima, para refletir o
  céu e a cena em qualquer cor de roda; a fosca continua fosca), o capacete fica envernizado (`uniform bool realistic` em `car_paint`, `car_rim` e `driver_skin`). O contorno some
  (a linha do `outline_post` fica com alfa 0) e o ambiente liga reflexos em espaço de tela e o
  tonemap ACES. Cada material guarda como era (meta "anime") e voltar ao anime devolve tudo; o que
  entra na cena depois (carros, peças) é trocado ao entrar. Não entra nas predefinições.
  `tests/capture_style.gd` fotografa a mesma cena nos dois estilos e confere a troca e a volta.
- **Gráficos:** predefinições Baixo/Médio/Alto/Ultra (mudar qualquer item vira "Personalizado"),
  escala de renderização 3D com upscaler (bilinear, AMD FSR 1.0, FSR 2.2), MSAA, FXAA/SMAA, TAA,
  sombras (atlas de 2048 a 16384 e filtro suave; o sol usa no máximo 8192 — com 16384 a imagem era a
  mesma e a GPU gastava 1–4 ms a mais por quadro, `tests/shadow_atlas_probe.gd`), SSAO, SSIL, glow, neblina volumétrica e nível de
  detalhe dos modelos (LOD).
- **Desempenho:** monitor na tela (desligado, só FPS, ou detalhado: FPS médio e mínimo, gráfico do
  tempo de quadro, CPU = tempo da lógica e da física por quadro, GPU medida, RAM do jogo, VRAM,
  draw calls, objetos, processador e placa de vídeo) e o canto onde aparece. O Godot não expõe o
  uso total de CPU do sistema, por isso o monitor mostra o tempo que o jogo gasta no processador.
  Conectado ao servidor, mostra também a **latência** (ida e volta até o servidor, em ms, do ENet).
  "Em corridas online" (padrão: FPS e latência) liga o monitor sozinho nas corridas no servidor.
- **Áudio:** volume geral, do carro, da música e do som ambiente (torcida e palmas, bus `Crowd`); música liga/desliga; faixa ou playlist; silenciar
  com a janela em segundo plano.

## Circuitos (Monza)

`scenes/tracks/monza.tscn` tem um nó `Track` (`RaceTrack`) que gera o circuito inteiro em tempo de
execução (~1 s) e também no editor (botão **Reconstruir pista** no inspetor). Nada gerado é salvo na
cena: fica no filho `Generated`.

- **Traçado real:** `assets/track/monza/monza_centerline.csv` — linha central e larguras do
  [TUMFTM racetrack-database](https://github.com/TUMFTM/racetrack-database) (LGPL-3.0, derivado do
  OpenStreetMap/ODbL). 5,79 km, sentido horário. `TrackPath` reamostra a cada 2 m; `s` = metros a
  partir da linha de largada (negativo = antes dela). Outro circuito do mesmo banco de dados é só
  trocar o CSV.
- **Layout editável:** `resources/tracks/monza_layout.tres` (`TrackLayout`) — boxes, grid e a lista
  de `TrackFeature` (tipo, trecho `s_start`..`s_end`, lado, afastamento, fileiras, cobertura...):
  arquibancadas, público em pé, brita, muros, anúncios na barreira, painéis, postes, pórticos de
  anúncio, pórtico de largada e placas de frenagem. Zebras e brita nas curvas são automáticas
  (raio da curva).
- **O que é gerado:** asfalto com faixas, zebras vermelhas/brancas elevadas, caixas de brita,
  guard-rail/muro com alambrado e blocos de proteção nas áreas de escape, boxes (20 garagens com cor
  e número das equipes, cabines no muro, marquise, paddock e motorhomes), linha de chegada, grid de
  20 posições, luzes de largada (`StartLights.run_sequence()`), anúncios de marcas fictícias,
  postes de iluminação e setas nas curvas fechadas.
- **Terreno e horizonte** (`track_terrain.gd`, ideia das pistas de Mario Kart): a área ocupada
  (pista, barreiras, arquibancadas, boxes, paddock) é plana; fora dela o terreno sobe em colinas
  arredondadas, terraços e mesas com paredões de rocha em camadas, formando uma "tigela" verde em
  volta do circuito. Mais longe, um anel de montanhas com neve fecha o horizonte. A altura é uma
  função de ruídos + distância até a área ocupada (campo de distância), amostrada a cada 8 m:
  vira textura (os blocos `PlaneMesh` são deslocados no shader `terrain.gdshader`),
  `HeightMapShape3D` (colisão) e `height_at()` para posicionar árvores e objetos. Mude o relevo
  com `terrain_seed` no nó `Track`.
- **Grama:** o chão tem manchas de cor, zonas grandes de verde mais escuro alternando com as claras
  (as árvores nessas zonas também escurecem), faixas de corte perto da pista, florzinhas, normal map
  procedural (irregularidades do chão; mais forte nos penhascos) e rocha/neve conforme a inclinação
  e a altura. Em volta da câmera (`grass_radius`, ~62 m) há grama
  3D (`GrassField`: tufos de lâminas com flores, balançando com o vento); uma máscara renderizada de
  cima impede que ela nasça no asfalto, zebras, brita e boxes. O contorno anime ignora a grama
  distante (`ROUGHNESS = 0` marca a grama para `outline_post.gdshader`).
- **Árvores** (`track_trees.gd`): carvalho, cipreste italiano, pinheiro, pinheiro-manso, bétula e
  arbusto, cada um com malha detalhada (perto) e simples (longe), em bosques e clareiras,
  sobre o relevo (~24 mil). O shader dá tufos de folhas claros/escuros, tons por árvore e vento.
- **Pinheiros de preenchimento** (`track_pines.gd`): o modelo `Tree_Pine_Light` (agulhas, de
  `edit-assets-workspace/tree/tree_pine`, copiado para `assets/track/trees/`) em quatro fileiras
  logo atrás das cercas e arquibancadas, fechando o horizonte. Cor do ambiente
  (`shaders/track/pine_fill.gdshader`); além de 400 m vira uma versão estilizada leve com a mesma
  silhueta. A **sombra** dos pinheiros de perto é desenhada com essa versão leve (só sombra, mesma
  silhueta): o modelo de agulhas (~46 mil triângulos) desenhado de novo nas cascatas de sombra
  custava ~7 ms de GPU por quadro — em Suzuka o pior trecho foi de 61 para ~99 fps, sem mudar o
  visual (`tests/perf_probe.gd`). `pines` no nó `Track` liga/desliga.
  **Níveis de detalhe** (`TrackPines.LODS`, por bloco de 64 m, pela distância da câmera ao meio do
  bloco): o modelo inteiro (17 mil agulhas de 1,4 cm de largura) só até 45 m; depois, três versões
  do mesmo modelo com **menos agulhas, mais largas e compridas** (metade com 1,8× a largura até
  85 m, um quarto com 3× até 150 m, 8% com 7× até 400 m; `_thin_leaves`, sorteio igual em todos os
  níveis) e o tronco simplificado (os níveis do LOD automático da importação) — ~46 mil, ~23 mil,
  ~10 mil e ~3,6 mil triângulos, com a copa igualmente cheia e a mesma silhueta (a agulha fina já
  era menor que um pixel nessas distâncias). A versão distante e a sombra ficam em blocos de 192 m,
  e os níveis de perto só aparecem com a distante escondida (`visibility_parent`). Antes o modelo
  inteiro valia até 400 m (o LOD automático do Godot num MultiMesh vale para o bloco todo e, no
  Ultra, quase nunca trocava): eram centenas de pinheiros de 46 mil triângulos por quadro, **mais
  da metade do tempo de GPU** em Monza e Suzuka. Medido alternando a versão anterior e a nova (Ultra, corrida de 10 carros, RTX 5070): Monza de ~128 para ~205 fps na média da volta (GPU de 7,6 para 4,7 ms; pior trecho de 94 para 143 fps) e Suzuka de ~120 para ~181 fps (GPU de 8,4 para 5,4 ms; pior trecho de 85 para 128 fps). `tests/perf_probe.gd -- … pinheiros` mostra
  o custo de cada nível e quantos pinheiros ele está desenhando.
- **Árvores folhosas** (`track_leaves.gd`): logo atrás das barreiras, com copas de centenas de
  folhas individuais (dupla face, tremulando), soltando folhas que caem girando com o vento
  (`GPUParticles3D`, `shaders/track/leaf.gdshader`; pétalas no sakura). Folhas no chão e na pista em
  quantidade definida pelo ambiente.
- **Cenário** (`track_scenery.gd`): rochas nas encostas, vilarejos italianos com campanário nas
  colinas, turbinas eólicas girando na serra, balões, três dirigíveis de anúncios (um pairando
  sobre a reta, como o da TV; seis no total, alguns baixos sobre a Parabolica e Lesmo) e ~56 nuvens 3D fofas levadas pelo vento (`SceneryAnimator`).
- **Vida** (`track_life.gd`): ~1200 pedestres andando nos corredores atrás das barreiras e
  arquibancadas e no paddock (cada caminho é conferido ponto a ponto para nunca cruzar a pista,
  os boxes ou as barreiras), (os mecânicos em figuras planas das garagens saíram: a equipe de box agora é a de `pit_crew.gd`) em todas as
  garagens, e grupinhos parados conversando (`shaders/track/walker.gdshader`:
  billboard com pernas e braços animados, tudo na GPU); 10 bandos de pássaros (alguns em V, alguns
  de gaivotas) dando voltas sobre o parque, baixos e altos (`bird.gdshader`). Os dirigíveis agora são
  13: órbitas altas, quatro órbitas baixas (50–70 m) sobre trechos da pista e três passando em linha
  reta por cima do circuito; todos (e os pássaros) sobem para não entrar nas colinas.
- **Bandeirolas** (`track_flags.gd` + `shaders/track/flag.gdshader`): cordões de bandeirinhas no
  topo das arquibancadas, entre os postes da reta e da Parabolica e sob a marquise dos boxes;
  mastros com a bandeira da Itália e das equipes. O elemento de layout `BUNTING` estende cordões
  sobre o alambrado e, a cada `spacing`, mastros dos dois lados com bandeirolas cruzando por cima
  da pista. Tudo tremula no shader (UV.x = distância da corda).
- **Céu:** `shaders/sky_anime.gdshader` (em `daylight.tscn`) — degradê, sol com halo e nuvens em duas
  tonalidades (lado iluminado/sombra), calculadas em meia resolução.
- **Brita:** normal map de pedrinhas (ruído celular) além da cor; os normal maps são `NoiseTexture2D`
  gerados em `TrackMaterials.normal_texture()` (sem arquivos de imagem).
- **Público:** quads de um MultiMesh por arquibancada (~48 mil pessoas). A silhueta, as cores e a
  animação (sentado, acenando, pulando, com bandeira) são todas feitas no shader
  `shaders/track/crowd.gdshader`, sem custo de CPU. Some além de `crowd_visibility`.
- **Pisos:** cada superfície é um `StaticBody3D` com metadado `surface` (`TrackSurface`). O modelo
  de pneu lê o corpo sob cada roda: zebra (−10% de aderência, vibra), grama e brita. Fora da pista
  o carro **escorrega bastante de lado** (grama ~40% e brita ~33% da aderência lateral do asfalto,
  `TrackSurface.GRIP × SIDE_GRIP`) mas **não atola**: a resistência extra é moderada (a 200 km/h, em
  2 s acelerando, a grama ainda ganha ~44 km/h e a brita ~14 km/h; `tests/offtrack_probe.gd`). A
  brita levanta poeira e vibra. Corpos sem metadado contam como asfalto.
- **Anúncios:** `assets/track/ads/ad_atlas.png`, gerado por `tools/bake_ad_atlas.gd` a partir de
  `TrackAds.BRANDS` (edite os nomes/cores e rode `godot --path . -s res://tools/bake_ad_atlas.gd`).
- Código: `scripts/track/` (`race_track.gd` orquestra; `track_road.gd`, `track_barriers.gd`,
  `pit_complex.gd`, `grandstands.gd`, `track_props.gd`, `track_terrain.gd`, `track_trees.gd`,
  `track_scenery.gd`, `grass_field.gd` geram cada parte).
- **Piso sem vincos:** cada faixa do piso (asfalto, linhas, escape, boxes) é um quadrilátero por
  amostra (2 m); numa curva fechada com subida/descida ele torce e os dois triângulos formavam um
  vinco a cada 2 m que tirava o contato do pneu de fora (Curva do Portal da Sky Aerobase: ~2 cm,
  roda esquerda dos bots sem contato em 60 de 367 passos). Onde torce mais de 0,7 mm,
  `TrackRoad._strip` divide a faixa na largura (até 12 pedaços): 0 passos sem contato.

## Mônaco (circuito de rua)

`scenes/tracks/monaco.tscn` + `resources/tracks/monaco_layout.tres`. A pista é escolhida no menu
solo e nas salas do multiplayer (`RaceSettings.TRACKS`; a sala manda `track` para o servidor, que
monta a cena certa, e para os clientes no `race_start`).

- **Traçado e relevo reais:** linha central da relação 148194 "Circuit de Monaco" do
  OpenStreetMap (3,30 km, no sentido da corrida, começando na linha de chegada), suavizada. A 5ª
  coluna do CSV é a **elevação**: `TrackPath` interpola a altura e o referencial da pista (`frame_at`)
  acompanha a rampa. Perfil ajustado nos pontos conhecidos: reta dos boxes ~6 m, Sainte Dévote ~9 m,
  subida do Beau Rivage (até ~8%), Massenet/Casino ~44 m, descida pelo Mirabeau e pelo grampo do
  Grand Hotel (raio ~9 m), Portier ~12 m, túnel caindo até ~6 m, Nouvelle Chicane, Tabac, Piscine
  ~2,6 m junto ao mar, Rascasse e Antony Noghès.
- **Gerador offline:** `python tools/build_monaco.py [--debug pasta]` lê os dados do OSM salvos em
  `tools/data/monaco/` (prédios, costa, píeres, piscinas, parques, ruas) e grava em
  `assets/track/monaco/`: o CSV da pista, `monaco_city.json` (grade de alturas de 4 m resolvida por
  relaxação — encosta subindo para o interior, chão no nível da pista perto dela e por cima do
  túnel —, muros do cais pelo contorno do mar, 1.333 prédios com altura pelas etiquetas do OSM ou
  pelo tamanho, recortados onde invadiriam a pista, ruas, árvores, pontões e ~230 barcos) e
  `monaco_shore.png` (distância até a terra e máscara do porto, para o shader do mar). As áreas
  planas da pista (boxes, arquibancadas, escapes) ficam em `FLAT_ZONES`/`BARRIER_ZONES` no script e
  precisam bater com o `.tres`.
- **Cidade** (`track_city.gd`): terreno em blocos com cor e **tipo de piso** por uso
  (`shaders/track/city_ground.gdshader`: praças de lajes de pedra desencontradas com faixas
  decorativas e manchas de calcário/granito, calçadas de ladrilho, jardins com a grama do ambiente
  e flores, rocha nas encostas, asfalto sob a pista), colisão só perto da pista; cais de pedra; ruas
  de asfalto com **faixa central tracejada** e ruas de pedestres em **paralelepípedo**; piscinas;
  prédios com fachadas coloridas e janelas procedurais (`shaders/track/city_building.gdshader`:
  venezianas verdes, varandas modernas com guarda-corpo, vitrines no térreo com **toldos
  listrados**, embasamento de pedra, cornija no topo, peitoris, vergas, **pedras de cunhal** nas
  quinas, **floreiras** em parte das janelas, venezianas de uma cor por prédio — verde,
  azul-acinzentado, vinho, creme, sálvia —; telhas em fiadas e lajes de cascalho), **varandas em
  3D** nos prédios a até 110 m da pista (sacadas de pedra com gradil nos clássicos, varandas
  corridas com guarda-corpo de vidro nos modernos), mansardas de zinco, telhados de telha (também
  em boa parte dos prédios baixos), **mureta, caixas-d'água, antenas e terraços com jardineiras**
  nas lajes, casas de máquinas; prédios **sem contorno anime** (rugosidade 0 no shader) e com
  **sombra de contato**: a base das paredes escurece, as paredes descem 4 m abaixo da base (nunca
  flutuam em encosta) e o chão em volta ganha uma faixa de calçada de ladrilho e escurece junto à
  parede (`bdist`, distância de cada vértice ao prédio); o **Casino** com as torres e cúpulas de cobre; encostas da
  cidade sem rampa lisa à vista: as íngremes viram **muro de arrimo** de pedra calcária em fiadas
  com hera (`FLOOR_WALL` no shader) e as outras **jardins em terraços** (muretas de pedra nas curvas
  de nível); na entrada do túnel, um **hotel sobre o túnel** (como o Fairmont) acompanhando a pista,
  a fachada do portal subindo até o terreno de trás, **muros de ala** de pedra dos dois lados da
  rampa e o terreno em frente aos portais rebaixado (sem cunhas de morro junto à boca do túnel);
  morros dos Alpes Marítimos com
  cristas e penhascos (ruído "ridged"), **mato mediterrâneo**, rocha nas encostas íngremes e
  milhares de **árvores** (pinheiros, pinheiros-mansos, carvalhos, ciprestes) e o casario de
  Beausoleil além da área dos dados (`build_backdrop`).
- **Árvores:** as mesmas espécies de Monza (`TrackTrees`), mas de perto com **copas de folhas
  soltas** (`TrackLeaves.city_tree_mesh`, shader `tree_leafy` com vento e as cores do ambiente):
  tufos com miolo escuro e folhas em losango deitadas na superfície; **cipreste** em coluna
  contínua verde-escura afinando em chama, **pinheiro-manso** com tronco inclinado, três galhos e
  copa em guarda-chuva, carvalho e bétula de copa redonda, arbustos; de longe (além de 190 m), as
  bolhas simples sem sombra. **Palmeiras** com 12 folhas de nervura em arco caindo para fora e
  folíolos dos dois lados (versão simples além de 220 m). Nos morros só nos anéis mais perto da cidade; perto da pista (`city_props.gd`),
  ~200 árvores nos jardins e como árvores de rua a 7–55 m da borda. Nada (árvore ou objeto) fica
  sobre a pista, o pit lane, os escapes ou o piso dos boxes: `CityProps.clear_of_track` testa a
  distância à borda + escape e um raio para baixo confere que o chão é o da cidade
  (`monaco_test` confere todos os pontos).
- **Junto à pista** (`city_props.gd`, só em lugares livres — chão de calçada/praça, fora dos
  prédios, das ruas, das arquibancadas e do mar, além das barreiras): ~500 objetos de mobiliário
  urbano (bancos, floreiras com flores, frades, lixeiras e, na orla do porto, mesas de café com
  guarda-sóis de três cores). A faixa que a grade marca "sob a pista" além da borda vira calçada;
  ruas da cidade com **meio-fio de pedra**; calçadas e praças com **tampas de bueiro e grelhas**
  (shader, perto); gramados de cidade menos saturados.
- **Desempenho:** árvores, palmeiras e objetos da cidade em **blocos de 128 m**
  (`CityProps.add_chunked`), um MultiMesh por bloco e LOD — o Godot mede o alcance de visibilidade
  até o centro do MultiMesh e recorta (câmera e cascatas de sombra) pela caixa inteira, então um
  MultiMesh da cidade toda nunca trocava de LOD e ia inteiro para cada cascata (eram ~12 milhões de
  primitivas por quadro; agora ~2,7 milhões); objetos pequenos sem sombra (só guarda-sóis e
  floreiras). Na corrida (vale para as duas pistas): loops de som em silêncio **parados** (não
  pausados — um AudioStreamPlayer3D pausado continua recalculando posição e doppler a cada passo de
  física), rivais a mais de 260 m da câmera mudos (e só os 2 rivais mais perto com som: ver abaixo); marcas de pneu/rastros montados de uma vez num
  ArrayMesh (sem pontos, nada); efeitos do boost só mexidos quando ligados; tráfego dos bots a
  60 Hz, intercalado; fantasmas dos boxes só para pares com alguém nos boxes; display do volante a
  30 Hz e só nas câmeras de bordo; retrovisores fora das câmeras de bordo de vez em quando (um de
  cada vez) e, abaixo de 90 FPS, revezando; guia de traçado com a altura do asfalto em cache. No
  máximo **6 passos de física por quadro** (`max_physics_steps_per_frame`): com o processador no
  limite o jogo desacelera um pouco em vez de afundar em quadros cada vez mais longos (com 20
  carros caía a ~3 FPS). Corrida de 10 carros em Mônaco: de ~37 para ~66 FPS (RTX 5070).
  Interface da corrida: a classificação só é redesenhada quando o que ela mostra muda (posições,
  intervalos, pneus, box, página) e o minimapa desenha o traçado uma vez (só os pontos dos carros por
  quadro); avisos, bandeira e votação vazios não redesenham — a interface caiu de 2,5–3,4 ms para
  ~0,5 ms por quadro (`tests/perf_probe.gd -- … hud`). Por carro e por quadro: as partículas só
  mexem no emissor quando o valor muda e só passam a velocidade herdada aos emissores ligados; a pose
  final das mãos do piloto só é guardada nos testes (`DriverRig.capture_poses`); o composto dos pneus
  fica em cache no código nativo (era uma chamada ao GDScript por carro a cada passo). Online, o
  estado dos carros dos outros que só muda com o instantâneo (marcha, bandeiras, dano, pneus) é
  escrito só quando chega um novo, não a cada passo.
  **Processador na corrida** (`tests/cpu_probe.gd`: 14 carros correndo, imagem a 50% para a placa
  não ser o limite; ~90% do tempo era código nativo e do motor, não GDScript):
  - Passo de física do carro (`car.rs`): estado do corpo lido uma vez por passo; constantes das
    rodas, massa e marchas em cache (o dano avisa com `_core_wheels_changed`); pneus e aerodinâmica
    somados numa força e num torque em torno do centro de massa (2 chamadas em vez de 7, a mesma
    conta do `apply_force`); arrays dos pneus lidos e escritos uma vez por passo (cópias no Rust para
    efeitos e som); piso de cada roda só relido quando o corpo tocado muda; contato com outro carro
    vira sinal só uma vez por carro e por passo, e só acima do que as penalidades consideram.
  - Bots: bandeira, RaceControl e "envolvido na batida" lidos uma vez por passo para todos (sob
    amarela eram chamadas ao GDScript por bot × carro); `RaceManagerCore` lê o tempo e o estado da
    prova uma vez por passo, guarda a pista e confere os fantasmas dos boxes a 30 Hz.
  - Marcas de pneu e rastros: não refazem a fita só porque pontos já apagados saíram (refaziam a cada
    quadro por 45 s depois de cada derrapada) e montam os arrays no Rust (antes, um array por segmento).
  - Efeitos, som e dano: câmera do quadro lida uma vez para todos; cores do CarConfig relidas a 4 Hz;
    luzes, materiais e players só alterados quando o valor muda; dano sai cedo sem contatos; nuvens e
    guia de traçado mandam o MultiMesh inteiro numa chamada; vácuo escrito só quando a origem muda;
    relevo sob dirigíveis e pássaros relido a cada 8 quadros.
  - **Som só dos 2 rivais mais perto da câmera** (`audio.rs`, `AUDIBLE_RIVALS`; quem já toca leva 5 m
    de vantagem na escolha, entrada e saída em 0,25 s); os outros ficam mudos, batidas inclusive.
  - Marcas de pneu, fumaça, pó e rastro do boost só até 150 m da câmera (e não muito atrás dela);
    fumaça e pó dos pneus são `GPUParticles3D` (convertidas das CPUParticles3D pelo conversor do Godot).
  - **Modelo de longe** (`CarFarModel`): a partir de 85 m as ~40 peças do carro viram uma malha só (uma
    superfície por material, com LODs gerados), pela faixa de visibilidade do Godot (vale para sombras
    e retrovisores); montada numa thread e refeita quando as peças mudam ou o carro sofre dano. Com o
    grid a ~110 m da câmera: 3.718 → 2.461 objetos e 2.906 → 1.649 desenhos por quadro, imagem igual
    (`tests/capture_far_model.gd`).
  - godot-rust com `safeguards-release-disengaged` (`native/Cargo.toml`): sem conferir, a cada chamada
    ao motor, se o objeto ainda existe.
  Medido em Monza / Mônaco / Las Vegas: de ~70 / 76 / 74 FPS para ~94 / 97 / 89 FPS (+20–34%); passo
  de física de ~2,1 para ~1,6 ms. Nas configurações Ultra (perf_probe, junto com o atlas da sombra e a
  interface): Monza 104 → 127, Suzuka 94 → 117, Mônaco 194 → 262, Las Vegas 140 → 212, Sky Aerobase
  252 → 301 FPS. Alternativas testadas e descartadas: física Jolt (−15% de física, ganho de FPS dentro
  do ruído, muda a dirigibilidade), física e desenho em thread própria (travam: o código lê a física
  no meio do passo e atualiza buffers da GPU na thread principal).
- **Navios e balões** (`track_offshore.gd`): navio de cruzeiro, porta-contêineres (pilhas
  coloridas), petroleiro e balsa cruzando ao largo em rotas paralelas à costa (longe da costa de
  verdade dentro da área dos dados), com rastro de espuma; 14 balões de ar quente grandes (o modelo
  de Monza, `TrackScenery.balloon_mesh`) passando com o vento sobre o porto e a orla, perto do
  circuito, a 130–260 m (visíveis da pista); e dirigíveis com anúncios (`TrackScenery.blimp_mesh`):
  seis nos **pontos de vista** do piloto (reta, Beau Rivage, Massenet/Casino, saída do túnel,
  Tabac/Piscine, Rascasse), pairando sobre a própria pista ~200 m à frente — na faixa de céu que
  aparece por cima da rua entre os prédios —, acima dos prédios vizinhos e indo e voltando ao
  longo da pista (sem sombra); e dois altos em órbitas ao longo da costa.
- **Túnel** (`track_tunnel.gd`): 371 m sob o Fairmont, paredes de azulejo, teto com duas fileiras
  de luminárias, luzes de sódio, portais nas bocas e sondas de reflexo com ambiente escuro (dentro
  fica na penumbra). Sem alambrado lá dentro.
- **Mar e porto** (`track_harbour.gd`, `shaders/track/water.gdshader`): ondas no vértice (calmas no
  porto), dois normal maps rolando, turquesa junto ao cais e azul profundo ao largo, fresnel com o
  céu, brilho do sol e espuma nos cais e nas cristas; um anel liso até o horizonte. Pontões
  flutuantes, iates enormes de popa no cais, lanchas e veleiros nos pontões, superiates fundeados
  (MultiMesh com balanço e cor do casco no shader `boat.gdshader`) e lanchas navegando ao largo com
  rastro de espuma.
- **Noite:** postes de rua (`LIGHTS` com `variant = 1`: coluna fina atrás da barreira, braço
  curvo sobre a pista e luz branca) nos pontos-chave da volta, e parte das janelas dos prédios
  acende (`city_building.gdshader`, `TrackCity.set_night`).
- **Ambiente:** as copas das árvores e a grama dos jardins seguem o tema (outono laranja, sakura
  rosa, fantasia roxa) pelos globais do shader; as palmeiras puxam só um pouco para ele (o verde
  delas entra na paleta dos pinheiros do mesmo shader).
- **Área de escape:** a faixa asfaltada entre a pista e a barreira é o piso `RUNOFF` — anda como
  asfalto, mas conta como fora da pista para os limites (cortar a chicane por ela é infração).
- Nenhum prédio cobre a pista fora do túnel (o gerador descarta plantas que, mesmo recortadas,
  ainda atravessam a rua; o teste confere).
- **Boxes apertados** entre a reta e a Piscine (20 garagens de 7 m, sem paddock); barreiras a
  1,6 m da pista, com escapes em Sainte Dévote, grampo, chicane e Rascasse.
- Recordes: Mônaco guarda o recorde em `best_lap_monaco` nos contadores (o de Monza fica em
  `best_lap` da conta); cada pista tem a sua lista no ranking e a sua linha no perfil
  (`Ranking.records`). Volta mínima plausível por pista (`NetProtocol.MIN_LAP_BY_TRACK`).
- Dados: © colaboradores do OpenStreetMap, licença ODbL (https://www.openstreetmap.org/copyright).

## Suzuka (o "8" com viaduto)

`scenes/tracks/suzuka.tscn` + `resources/tracks/suzuka_layout.tres`, gerados com
`tools/build_suzuka.py` a partir do [TUMFTM racetrack-database](https://github.com/TUMFTM/racetrack-database)
(linha central, larguras e linha de corrida; LGPL-3.0, derivado do OpenStreetMap/ODbL).

- **Traçado:** 5,80 km, curvas 1 e 2, os S, Dunlop, Degner 1 e 2, a passagem sob a ponte, o
  grampo, 200R, Spoon, a reta oposta sobre a ponte, 130R, chicane Casio e a última curva. A
  **elevação** (5ª coluna do CSV) é aproximada da real: a reta principal desce para a curva 2 (ponto
  mais baixo), os S e a Dunlop sobem até a Degner 1 (~34 m acima), e a reta oposta passa **10,7 m
  acima** do trecho entre a Degner 2 e o grampo (o script confere a folga).
- **Cruzamento:** `TrackPath` acha os pontos em que a pista passa por cima dela mesma
  (`crossings`: s de baixo, s de cima e ângulo) e, perto deles, `project()` também olha a altura
  — o carro embaixo da ponte fica no trecho de baixo (posição na corrida, limites de pista,
  bandeiras, bots, câmera do espectador). A linha de corrida tem a altura na 3ª coluna pelo mesmo
  motivo.
- **Relevo em volta:** circuito de campo com subidas. `TrackTerrain` soma os morros a um **relevo
  de base**: junto da pista ele é a altura dela (plana na lateral, 6 cm abaixo do asfalto) e, mais
  longe, a superfície suave de `suzuka_relief.json` (Laplace preso à altura da pista, gerado pelo
  script; `TrackLayout.relief`). O ponto da pista mais próximo de cada nó da grade sai de uma
  varredura ao longo das normais (bem mais rápido que projetar nó a nó). A textura de altura leva o
  relevo de base no canal G, e o shader do terreno acha a parte plana (faixas de corte) pela
  diferença. Sem relevo (Monza) tudo continua em 0.
- **Ponte e corte** (`track_bridge.gd`): em volta do cruzamento o chão fica no nível de cima, menos
  no corredor da pista de baixo, que passa num **corte com muros de arrimo** de concreto logo atrás
  da barreira (o topo, gramado com o shader do terreno, cobre a rampa da grade entre os níveis). A
  reta de cima atravessa numa **laje** com acostamento asfaltado, parapeito de concreto e faixas de
  anúncio nas laterais; os muros param embaixo dela. Nada de árvores no corte nem na ponte
  (`track.footprints`).
- **Roda-gigante** (`TrackFeature` `FERRIS_WHEEL`, `ferris_wheel.gd`): a do parque de diversões,
  atrás da arquibancada principal perto da curva 1 — 56 m, pernas em A, dois aros com raios e
  lâmpadas (mais fortes à noite), 24 gôndolas coloridas que ficam sempre em pé enquanto a roda gira
  (uma volta a cada ~2 min). A área dela fica plana e sem árvores.
- **Bandeiras:** os mastros das arquibancadas usam a bandeira do país do circuito
  (`TrackLayout.flag_colors`/`flag_style`; Japão = disco vermelho que tremula junto com o pano).
- **Bots:** `bot_pace = 0.92` (as lombadas e descidas tiram aderência) e margem de 1,5 m da borda.
  Volta do bot no difícil: ~1:46. Volta mínima plausível no servidor: 85 s.
- Recorde por pista em `best_lap_suzuka` nos contadores (como Mônaco).

## Las Vegas (Las Vegas Strip Circuit)

`scenes/tracks/las_vegas.tscn` + `resources/tracks/las_vegas_layout.tres`, gerados com
`python tools/build_las_vegas.py [--debug pasta]` a partir dos dados do OpenStreetMap (ODbL) salvos
em `tools/data/las_vegas/` (relação 16696508 do circuito, prédios e partes de prédio, ruas, água,
parques, árvores e a roda-gigante). Saída em `assets/track/las_vegas/` no mesmo formato da cidade de
Mônaco (`TrackCity`). Os CSVs precisam do importador "keep" (`.csv.import`), como os das outras
pistas: com o padrão (tradução) o Godot não os leva para o jogo exportado.

- **Traçado:** 6,16 km (o oficial tem 6,201 km), no sentido da corrida, começando na largada. O OSM
  tem esquinas de 90° em canto vivo: só elas são arredondadas até 17 m de raio no eixo
  (`round_corners`), o resto não muda. A Strip (Las Vegas Blvd.) tem ~1,9 km de reta; meia-largura
  6,6 m (7,4 m nas curvas fechadas). Plano: o deserto não tem desnível.
- **Asfalto** (`TrackMaterials.neon`, ligado nas cidades "modern"): novo e quase preto
  (`TrackRoad.NEON_ASPHALT`) e, à noite, com brilho de molhado em poças e **refletindo as luzes da
  cidade** em riscos de cor que vêm do horizonte até a câmera (`track_surface_neon.gdshader`,
  `SURFACE_NEON` no `track_surface_common.gdshaderinc`: colunas de cor pela direção do raio refletido,
  mais fortes em ângulo rasante; preset `"neon"` de `TrackMaterials.SHINE`). De dia, o brilho
  acetinado de todas as pistas (veja "Asfalto com reflexo").
- **Boxes:** à esquerda; a faixa real sai depois da curva 1, mas a do jogo acompanha a reta e
  termina antes dela (s = −230 a +150). O Grand Prix Plaza (o prédio real dos boxes) dá lugar ao
  complexo do jogo.
- **Cidade:** ~670 prédios do OSM (as torres dos cassinos com a altura do OSM: Palazzo 196 m, Wynn e
  Encore ~190 m, Cosmopolitan 184 m…; plantas com partes viram as partes), fachadas modernas
  (`"style": "modern"`: torres de vidro e pódios lisos, sem venezianas nem telhas), ruas, ~130
  piscinas, o campo de golfe do Wynn e ~3.200 palmeiras (as mapeadas, as dos parques e uma fileira na
  calçada de toda a pista). Sem mar, cais, túnel nem navios (`TrackCity.has_sea/has_tunnel`): essas
  etapas nem rodam. O horizonte vira deserto: vale plano com a cidade baixa e serras recortadas
  (rocha avermelhada, como Red Rock) a partir de ~2 km.
- **Preenchimento** (`City.infill` no gerador): os terrenos vazios do OSM (estacionamentos abertos e
  lotes de areia, que deixavam a cidade "chapada") ganham ~780 prédios inventados no estilo da Strip,
  alinhados à rua mais próxima e com calçada, folga da pista (10 m além da área dela), das ruas, das
  piscinas, dos parques e dos marcos: resorts (pódio de cassino com torre em lâmina, em Y ou duas
  torres, de 75 a 170 m; mais altas perto da pista), hotéis médios, cassinos baixos, garagens,
  escritórios e, nos lotes estreitos, lojas e motéis. Lotes achados por erosão da máscara de lugares
  livres (2 m) e crescidos lado a lado; marcados com `"f": 1` no JSON. Fachadas próprias (vidro
  dourado, bronze, branco de hotel, vidro azul, salmão) depois das 14 do OSM.
- **Fachadas de cassino** (`vegas` = 1 no `city_building.gdshader`, só aqui; Mônaco não muda): as
  torres ganham **vidro colorido** (dourado, bronze, azul, verde-água) e, à noite, cada prédio tem a
  sua luz — janelas num tom próprio (quente, branco-frio, rosa, ciano, lilás) e em quantidade própria,
  a fachada **lavada de cor** de baixo para cima e no alto (magenta, ciano, dourado, roxo, vermelho,
  verde ou azul), **filetes de LED** nas quinas e na borda da laje. Algumas paredes grandes das torres
  viram **telões de LED** (pixels de 1,1 m) com três shows que se alternam: ondas em diagonal, anéis
  abrindo e barras de equalizador; de dia aparecem mais fracos.
- **Luzes da cidade** (`scripts/track/city_neon.gd`, etapa "neon", só nas cidades "modern"): cada
  prédio traz o tipo de letreiro (`"v"`), o ponto da pista mais perto (`"tp"`) e a distância (`"td"`);
  o letreiro vai na parede virada para a pista.
  - **Torres de hotel** (e parte das torres altas do OSM): nome no alto da fachada, coroa de neon na
    laje (às vezes descendo pelas quinas) e, em ~1/3, um desenho grande em pé no telhado.
  - **Cassinos:** marquise (painel escuro, moldura de neon, lâmpadas correndo e a palavra) e, embaixo,
    um telão de LED que troca de anúncio, um desenho de neon ou faixas verticais; a até 120 m da
    pista, um ponto na calçada (para o lado, sem tapar a marquise) para luminoso.
  - **Lojas e motéis:** lâmina vertical na quina, com letras empilhadas (MOTEL, BAR, PAWN…) ou só um
    desenho.
  - **Placas famosas** (nos luminosos, espalhadas pela volta; recriação ou homenagem sem o nome de
    verdade): "Welcome to Fabulous Las Vegas" — frente e verso ("Drive Carefully / Come Back Soon"),
    losango branco com os "dólares de prata" do WELCOME e a estrela de oito pontas; o desenho de Betty
    Willis nunca teve copyright —, o caubói acenando (Vegas Vic, 2 quadros), a vaqueira chutando
    (Vegas Vickie), a guitarra gigante (Hard Rock), o sapatinho girando no alto do poste (Silver
    Slipper), o pilar atômico (Stardust), o flamingo com plumas (Flamingo), a ferradura (Binion's) e a
    lâmpada do gênio (Aladdin). Os outros luminosos: painel com nome, telão de LED e estrela.
  - **Cobertura de LED** à moda da Fremont Street sobre a rua larga e reta mais perto da pista (sem
    cruzar com ela): abóbada em colunas com shows procedurais (`shaders/track/vegas_led.gdshader`:
    ondas de cor, céu com cometas, bandeira quadriculada, arco-íris).
  - **Dirigíveis:** três, a 150–200 m, dando a volta no circuito (`scripts/track/vegas_motion.gd`),
    com telão de LED curvo dos dois lados e luzes de navegação.
  - **Arte** (`scripts/track/neon_art.gd`): atlas `assets/track/las_vegas/neon_atlas.png` (4096×3328,
    94 células) com os nomes de hotel, cada um num estilo — cursiva com sublinhado e estrela,
    marquise de letras coloridas, faroeste, "Googie" com explosão atômica, tubos múltiplos, dólares
    de prata, duas linhas em duas fontes, texto em seta —, as palavras de cassino, as lâminas, 24
    desenhos de neon (naipes, dados, cerejas, 777, martíni, coroa, diamante, ferradura, fichas,
    roleta, palmeira, foguete, gato da sorte, carpa, dragão, planeta…), as placas famosas e 6 rolos de
    LED de 4 quadros. Fontes livres (OFL, licenças junto) em `assets/fonts/neon/`: Monoton, Pacifico,
    Lobster, Bungee, Rye e Righteous. Nomes inventados. O atlas é gerado fora do jogo —
    `godot --path . -s res://tools/build_neon_atlas.gd` (com janela) — e importado comprimido (S3TC),
    com mipmaps e sem `fix_alpha_border` (o alfa é pré-multiplicado): desenhar no jogo custaria ~1 s e
    deixaria centenas de MB de memória de vídeo presos. Mudou um desenho ou o tamanho de uma célula,
    gere de novo.
  - **Brilho:** neon e lâmpadas em `shaders/track/vegas_neon.gdshader` (alfa da cor de vértice = fase
    das lâmpadas em sequência); a arte em `vegas_sign.gdshader` (halo do próprio desenho, quadros
    animados por `instance uniform`; a placa Welcome, painel pintado, clareia menos). De dia acesos e
    contidos, à noite fortes, com glow (`CityNeon.set_night`).
  - **Postes** com braço sobre a rua dos dois lados das ruas largas (≥ 9 m), alternados a cada 17 m.
- **Marcos** (`scripts/track/city_landmarks.gd`, chave `landmarks` do JSON):
  - **Sphere**: tela de LED esférica (`shaders/track/vegas_sphere.gdshader`) com cinco shows que se
    alternam — o olho gigante (olhando para o circuito), a **carinha amarela** sorrindo (olha para os
    lados e pisca), um planeta, a **bandeira quadriculada** ondulando e ondas de néon —; a grade de
    LEDs só aparece de perto; à noite brilha sem estourar no branco;
  - **Torre Eiffel** do Paris Las Vegas (165 m): treliça de bronze, **dourada pelos refletores** à
    noite, com lâmpadas ao longo das pernas e na borda dos andares **cintilando** cada uma no seu
    ritmo e um **farol** de dois feixes girando no topo;
  - **High Roller** (158 m de diâmetro): a roda-gigante de Suzuka em escala real, no plano mapeado,
    com o **aro de LED** (gomos acesos nos dois aros, a luz correndo e a cor girando devagar);
  - **Fontes do Bellagio**: jatos no lago (`vegas_fountain.gdshader`), coreografia de ~36 s (ondas
    correndo pela fileira, todos juntos e o estouro final) com pausa entre os shows.
- **Marcos montados em código** (`scripts/track/vegas_icons.gd` + `shaders/track/vegas_icon.gdshader`;
  homenagens, sem nomes de verdade). Os que têm prédio no mapa entram no lugar dele pelo nome
  (`CityLandmarks.NAMED`); o templo e o arco ficam num lote de preenchimento colado na pista
  (`CityLandmarks.CLAIMS`: o do mapa fica escondido atrás de outros prédios). `CityLandmarks.prepare`
  marca esses prédios (`"icon"`) antes de a cidade ser desenhada: o `TrackCity` não faz a caixa e o
  `CityNeon` não põe letreiro.
  - **Campanário** (Venetian, 96 m, a ~50 m da pista): torre de tijolo com lesenas, campanário de
    pedra branca com os vãos em arco acesos por dentro, ático com o leão dourado, agulha verde e o anjo
    dourado no topo;
  - **Torre-guitarra** (Hard Rock, 170 m): corpo e braço de vidro azul, o contorno aceso mudando de
    cor, captadores, ponte e tarraxas, **seis cordas de luz** com a luz correndo da ponte até a mão e,
    à noite, seis feixes coloridos saindo da mão para o céu;
  - **Arco do Triunfo** e o **balão de ar quente** do Paris (gomos dourados, anel de lâmpadas correndo,
    cesta e mastro), ao lado da Torre Eiffel;
  - **Templo romano** (Caesars Palace): frontão dourado, colunas, estátua alada no topo, colunatas com
    estátuas douradas dos lados, fonte acesa e dois leões na frente;
  - **Torre-agulha** (Stratosphere, 350 m) ao norte e **pirâmide de vidro preto** (Luxor) com a
    esfinge, as quinas piscando e o **feixe de luz** do topo ao sul: fora do mapa, na direção real e
    mais perto do que de verdade (`NEEDLE_AT`, `PYRAMID_AT`);
  - **Passarelas de pedestres** sobre a Strip (`CityLandmarks.BRIDGES`, três; cada uma procura o
    ponto mais perto em que as torres e as escadas não encostam em prédio): tabuleiro coberto a 7,6 m,
    **faixa de LED** correndo dos dois lados, torres de elevador de vidro e escadas rolantes. Sem
    colisão.
  O shader lê a cor do vértice como sRGB; alfa 1 = superfície comum, que à noite recebe a luz dos
  refletores (mais forte no pé); alfa < 1 = parte acesa, e o alfa é a fase das lâmpadas em sequência
  (ou cintilando); `hue_cycle` gira a cor; `courses` risca fiadas de tijolo, pedra ou andares.
- **Céu à noite** (`scripts/track/vegas_sky.gd`, nó `VegasSky`): **holofotes de estreia** no alto de
  nove torres de cassino perto da pista — pares de feixes brancos e coloridos cruzando e varrendo o
  céu (`searchlight.gdshader`) — e **fogos de artifício** em oito pontos em volta do circuito
  (`shaders/track/vegas_firework.gdshader`: um quadrado de frente para a câmera; o rojão sobe e estoura
  em dois anéis de fagulhas que caem, cintilam e somem, cada estouro numa cor). De dia tudo apagado.
- **Elementos:** arquibancadas na reta (em frente aos boxes, coberta), na curva 1, na Koval, na
  chicane da Sphere e na curva da Harmon; áreas de escape nas frenagens fortes; anúncios e postes em
  toda a volta; pórticos e placas de frenagem; bandeira dos EUA nos mastros.
- Recorde por pista em `best_lap_las_vegas` (volta mínima plausível de 80 s).
- Teste: `tests/las_vegas_test.gd` (comprimento, pista plana, pisos, grid e boxes no asfalto, cidade
  sem mar/túnel, os quatro marcos, os marcos montados em código fora da pista, os prédios que dão
  lugar a eles, o farol, o aro de LED e os feixes, as passarelas com vão livre, holofotes e fogos, o
  asfalto de neon e as fachadas de cassino, prédios de preenchimento, letreiros e postes, nada sobre
  a pista); capturas em `tests/las_vegas_shots.gd` (com janela, `--offline`; horário 2 = noite; inclui
  os marcos novos vistos da pista, uma passarela, os fogos, as placas famosas, um dirigível e a
  cobertura de LED; o 5º argumento captura só os nomes dados).
- Dados: © colaboradores do OpenStreetMap, licença ODbL (https://www.openstreetmap.org/copyright).

## Sky Aerobase (pista fantasia no céu)

Primeira pista da categoria **Fantasia** (`"category": "fantasy"` em `RaceSettings.TRACKS`):
`scenes/tracks/sky_aerobase.tscn` + `resources/tracks/sky_aerobase_layout.tres` (`sky = true`).

- **Traçado** (`python tools/build_sky_aerobase.py [--debug pasta]`): sem dados reais, montado por
  trechos (retas e arcos, cada um com a altura no fim); o fechamento é resolvido sozinho (ângulo da
  última curva e comprimento de duas retas), e o script confere rampa, curvatura vertical e que
  trechos não vizinhos fiquem a mais de 40 m. Saída em `assets/track/sky_aerobase/` (linha central
  com elevação e linha de corrida de curvatura mínima). 3,81 km: Reta dos Hangares (boxes e grid, a
  40 m), Curva da Torre, Esses do Vento, Grampo do Hangar (48 m), **Descida dos Jatos** até 9 m
  (como a de Mônaco, rampa máx. ~9%), **Curva do Portal** (70° fechada à direita no pé da descida),
  **Túnel do Reator** (quase reto), **Chicane do Abismo** (esquerda, 77 m de reta em diagonal,
  direita: ~96 m entre os ápices), Reta Oposta subindo, Curva do Céu e a Última Curva. O fechamento
  usa a Reta Oposta e a Reta da Plataforma, então tudo até a descida mantém o s. Os bots fazem
  ~69–82 s (volta mínima plausível online: 50 s).
- **Sem barreira** (`TrackFeature` BARRIER `variant = 2` → `Barrier.NONE`): por fora da Curva da
  Torre (sem barreira nem arquibancada), por fora dos esses, por fora do Grampo do Hangar (a curva
  mais fechada; a arquibancada dele foi para a reta que chega nele), por fora da Curva do Portal
  (sem barreira nem arquibancada), nos dois lados da chicane e por
  fora da Curva do Céu. Ali a pista não acaba no kerb: vem uma **área de escape** de placas metálicas (6 m na
  chicane, 8–9 m nas outras, piso RUNOFF) com uma faixa de aviso amarela e preta antes do vazio
  (`RaceTrack.open_edge` / `deck_edge`). Os bots contam com menos aderência nas curvas com borda
  aberta por fora (`RacingLine.CAUTION`). Embaixo dos pisos há uma laje de colisão de 1 m
  (`TrackRoad._deck_floor`, até a borda da plataforma): sem ela, um carro empurrado por outro
  atravessaria o asfalto (os pisos não têm espessura e não há chão).
- **Queda** (`scripts/race/fall_watch.gd`, só servidor/offline): quem passa da borda da plataforma
  (ou fica abaixo da pista) sem roda no chão cai; depois de **2 s** de queda volta pelo box da equipe
  (ou a vaga livre mais perto, se o companheiro estiver nele) e faz um **pit stop completo** (pneus,
  conserto se precisar, conta como parada; a volta em andamento recomeça, como no "voltar aos
  boxes"; na classificação a volta é anulada). Vale para bots e para o treino livre. Apertar R no ar
  não segura o carro. A câmera de corrida detecta a queda sozinha (também online): fica parada na
  borda olhando o carro cair e o HUD mostra "VOCÊ CAIU!". Na rede, o salto do teletransporte não é
  interpolado nos carros dos outros. Os boxes ficam todos antes da linha de chegada.
- **Visual** (ramo `layout.sky` do `RaceTrack.rebuild`: sem terreno nem cidade):
  - **Placas de metal com parafusos** (`metal_plate*.gdshader`): com `TrackMaterials.metal` ligado
    (o RaceTrack liga na pista no céu), todas as construções (barreiras, boxes, arquibancadas, objetos,
    plataforma, nave e base) trocam o concreto por placas de 3 × 2 m em metal escuro, com juntas,
    parafusos nos cantos e no meio dos lados maiores e relevo feito da forma das placas (chanfro nas
    bordas e cabeça abaulada dos parafusos), com iluminação realista (sem o degrau do toon) e pouco
    reflexiva; a faixa entre a pista e a barreira também é de placas. Asfalto bem mais escuro, também
    sem o toon e com reflexo (`track_surface_neon_smooth.gdshader`, as luzes dos LEDs da base à
    noite; zebras e pintura em `track_surface_smooth.gdshader`).
  - **Barreiras**: metal com o topo arredondado, friso de LED e a faixa de anúncios em **holograma
    correndo** (`holo_ads.gdshader`, `TrackAds.holo_material`): fundo transparente, letras
    flutuando e faixas em cima e embaixo na cor da marca. Todos os anúncios da pista (pórticos, boxes,
    arquibancadas) usam o mesmo estilo, parados.
  - **LEDs** (`SkyLights`): os frisos da plataforma e das barreiras e os aros mudam de cor **a cada
    volta** de quem lidera (no treino, do jogador), entre azul, verde e roxo; à noite, luzes a cada
    18 m ao longo das barreiras, na mesma cor, iluminam onde a luz dos postes não chega.
  - `SkyDeck`: laje sob a pista e **propulsores nas beiradas**, alternando os lados a cada 46 m: a
    ponta arredondada e um pouco cônica, em metal escuro e de normais suaves (`MeshBuilder.lathe`),
    com 1,6× o raio dos outros motores, aparece acima da
    plataforma, com uma faixa acesa de
    cor fixa em cada um (vermelho, amarelo, azul e verde, de um propulsor para o outro), e o jato azul
    (`jet_plume.gdshader`) sai por baixo; MultiMesh com LOD.
  - `SkyShip`: o túnel é uma **nave** de placas de metal: casco arredondado, parede cheia (com janelas
    acesas) do lado de dentro do circuito e o lado de fora **vazado, com pilares**; espinha com luz,
    núcleos do reator em cima, proa na saída e dois propulsores com o bocal aceso na entrada; à noite,
    refletores brancos no forro a cada 10 m.
  - Postes próprios: coluna de metal, anel de luz e um pescoço curvo até uma barra de LED sobre a pista.
  - `SkyWorld`: o **mar** 1,4 km abaixo (`water.gdshader` em modo mar aberto), um **tapete de nuvens**
    com buracos (`cloud_deck.gdshader`), nuvens 3D abaixo, no nível da pista (paradas, longe do
    traçado) e altas, gaivotas, mecânicos nos boxes e menos névoa; de dia o céu é azul até o
    horizonte e abaixo dele.
  - `SkyBase`: torres de controle em plataformas flutuantes com motores, um **porta-aviões voador**
    com caças estacionados e "SKY AEROBASE" no casco, **aros gigantes girando** sobre as retas (centro
    no nível da pista, raio de 1,7× a meia-largura da plataforma; LEDs por dentro, uma faixa em cada
    face com placas e pinos em volta, pontos por fora), o letreiro "SKY AEROBASE / HIGHER · FASTER ·
    FURTHER" sobre os boxes, esquadrilhas de caças com rastro passando no alto e 12 **dirigíveis-nave** dando voltas
    sobre trechos diferentes da pista, de 55 a ~260 m acima dela, mais um rente à pista (órbita de
    60 m logo além da borda de uma reta, ~26 m acima) e um abaixo dela (20 m abaixo, do lado de uma
    borda aberta, onde nenhuma barreira o esconde; `SkyBase._orbit_beside`): mais largos que altos (casco
    achatado, convés, ponte de comando, flutuadores laterais com asas, cauda dupla), janelas acesas,
    anúncio em holograma, seis propulsores (quatro para baixo, de jato curto, dois para trás), farol vermelho
    piscando embaixo (`SkyBlink`) e, à noite, luzes nos propulsores e nas janelas iluminando o casco;
  - `SkyBeams`: **holofotes** saindo de baixo da plataforma (`searchlight.gdshader`, cone de normais
    suaves que some pelas bordas e onde atravessa alguma coisa), só ao entardecer e à noite (de dia
    ficam desligados): dez varrendo o céu, mais transparentes, e os principais, dois em cada balão
    de personagem, saindo de logo abaixo dele e subindo até passar do balão, que à noite também
    recebe a luz deles.
  Nada disso tem colisão; o servidor só gera pista, laje, barreiras e boxes.
- **Arquibancadas**: na reta dos boxes, na reta do grampo, na reta oposta e na última curva (coberta).
- Teste: `tests/sky_aerobase_test.gd` (traçado, pisos, bordas abertas com escape e nada embaixo, nada
  sobre a pista, cenário, carro parado, e quedas do jogador e de um bot na corrida e no treino);
  capturas em `tests/sky_aerobase_shots.gd`.

## Atlantis Abyss (pista fantasia no fundo do mar)

Segunda pista da categoria **Fantasia**: Atlântida submersa. `scenes/tracks/atlantis_abyss.tscn` +
`resources/tracks/atlantis_abyss_layout.tres` (grupo "Mar" do `TrackLayout`: `undersea = true`,
`water_level = 28`, `seabed_depth`, `trenches`, `canyons`; o túnel em `tunnel`).

- **Traçado** (`python tools/build_atlantis_abyss.py [--debug pasta]`, o mesmo método por trechos da
  Sky Aerobase: `solve`, `trace`, `elevation` e `check` de `tools/build_sky_aerobase.py`, que recebem
  o sentido e a meia-largura). 4,76 km, anti-horário: **Reta do Anfiteatro** (boxes, grid e
  arquibancadas, ~970 m somando o fim da volta), Curva do Templo, Avenida das Colunas, Curva do Polvo,
  **Túnel de Cristal** (366 m, quase reto), **Grampo da Âncora**, **Subida do Aqueduto** (até 34 m,
  6,9% no máximo) que **sai da água**, o trecho emerso (**Portão de Poseidon** e Ponte das
  Cachoeiras, ~640 m acima da linha d'água), o **Mergulho** (−7,6%) de volta para baixo, Curva da
  Tartaruga, Chicane dos Corais, Reta e Esses do Abismo (sobre a fossa), a **Chicane do Tridente**
  (direita-esquerda de raio 22 m com 15 m de miolo, no fim dos ~510 m de pé embaixo do abismo: os bots
  freiam de ~280 para ~110 km/h; escape de 4,5 m dos dois lados e placas de frenagem), a Ponte do
  Abismo, Curva da Baleia, Reta dos Tritões e a Última Curva. Sem cruzamentos (trechos não vizinhos a
  94 m ou mais). O desenho de `--debug` marca em amarelo o que fica fora d'água. Os bots fazem ~78 s
  (volta mínima plausível online: 55 s).
- **Barreiras em toda a volta** (ninguém cai; não há `FallWatch`): mureta de pedra arredondada com
  um **painel de vidro** em cima (`sea_glass.gdshader`: transparente, fresnel ciano, faixas de
  reflexo, montantes a cada 8 m) e **friso de LED ciano** no alto; a colisão é a mesma das outras
  pistas. Escape maior por fora das curvas lentas; laje de colisão sob os pisos (`DeckFloor`, como
  na Sky: não há chão de colisão). 14 boxes (todo o grid online).
- **Pista**: piso de **placas hexagonais de vidro azul-escuro** com as juntas acesas em ciano e
  brilho de piso molhado (`track_surface_hex.gdshader`: a grade em coordenadas de mundo, cada placa
  num tom, algumas acendendo devagar; some de longe), zebras ciano e brancas, faixa de lajes de pedra
  até a barreira e um friso de LED ciano largo dentro de cada linha branca, com o pulso correndo
  (`TrackRoad`). Nas retas, a cada ~170 m, **setas de luz** no piso (`_paint_chevrons`: moldura e três
  setas em "V" acesas, com o mesmo pulso) e, por cima de uma em cada três, um **painel "BOOST"**
  pendurado dentro do tubo ou do túnel (`SeaTube._boost_signs`: caixa escura com a moldura acesa e o
  texto dos dois lados) — só enfeite, não dão impulso. Postes são colunas de pedra com braço de bronze
  e lanterna de luz fria.
- **Pedra de Atlântida** (`TrackMaterials.marble`, ligado pelo RaceTrack nesta pista): tudo o que
  passa por `TrackMaterials.building()` (barreiras, boxes, arquibancadas, objetos, ruínas) usa
  `sea_stone.gdshader` — o `building_common` com o cinza puxado para mármore, **sem o contorno anime**
  (como todo o cenário), juntas de cantaria (blocos em fiadas desencontradas, cada um num tom),
  musgo em duas escalas (manchas grandes e tufos finos) nas faces de cima, fios finos de alga
  escorrendo nas paredes, colônias de coral pequenas (rosa, laranja e roxo) com borda e pólipos —
  algas e coral só debaixo d'água; no trecho emerso a pedra fica com o musgo —, a pedra
  **envelhecida** (`aged`: manchas grandes escurecidas e escorridos descendo as paredes, mais debaixo
  d'água que fora: as ruínas brancas pareciam novas), as faces de baixo mais escuras, **sem reflexo do céu** (`SPECULAR = 0`: sem contorno a rugosidade é 0 e a pedra, o
  leito, a rocha do cânion, os corais, o bronze e os estandartes viravam um espelho da água) e a
  **cáustica** da água (`caustics.gdshaderinc`: dois Voronoi animados, só abaixo
  da linha d'água, voltada para cima, some de longe). `TrackMaterials.set_sea` troca os parâmetros
  da água em todos os materiais de uma vez.
- **Geração** (ramo `layout.undersea` do `RaceTrack.rebuild`; o servidor pula tudo menos pista,
  barreiras, boxes e objetos):
  - `SeaFloor` ("leito"): grade de alturas em blocos de 250 m — logo abaixo da laje na reta do
    anfiteatro, `seabed_depth` abaixo da pista no resto, cânion de 80 m nas `trenches` (o abismo),
    dunas e **cadeias de montanhas** (ruído em cristas, mais um anel de serras em volta da área da
    pista, e montanhas avulsas pontudas à vista da pista, picos até 3 m abaixo da superfície) e, nos
    trechos em cânion, o chão entre o tubo e a parede e a **serra atrás de cada parede** (crista e a
    descida até longe, da grade de `SeaCanyon`), que passa do mar em volta do trecho emerso;
    `seabed.gdshader` (areia bege-acinzentada — a clara, na luz azulada da água, virava verde-menta —
    com manchas, ondinhas de crista clara e vale escuro, cascalho, conchas e pedrinhas de perto, rocha
    nas encostas íngremes — o limiar no fragment, com ruído —, algas, cáustica fina, sem contorno
    anime; acima do mar, rocha seca e vegetação). Os shaders do mar que desenham pela posição no mundo
    (leito, pedra, cáustica, bronze, rocha do cânion) usam **hashes sem seno**: longe da origem o
    `fract(sin(...))` perdia a precisão na placa de vídeo e a areia saía em polígonos de faixas retas.
  - `SeaCauseway` ("aqueduto"): laje de pedra sob a pista (até `RaceTrack.deck_edge`, alargada até a
    base do tubo) com cornija e friso de LED; onde o leito está perto, parede cheia; no resto,
    **arcos de aqueduto** a cada 24 m, em andares de até 24 m (dois ou três na subida e no abismo),
    com pilastras salientes nos pilares, aduelas de pedra e tijolo alternados em volta dos arcos,
    pedra de fecho (no andar de cima, com um medalhão dourado do tridente), cornijas entre os andares,
    lanternas e estandartes do tridente nos pilares;
    algas penduradas na cornija e nos arcos, corais no pé dos pilares e musgo.
  - `SeaTube` ("tubo"): o **tubo de vidro grande em volta de toda a pista submersa** (os carros
    correm no seco): seção em superelipse da largura da laje, 13 a 22 m de altura, **nervuras de
    bronze com pátina** a cada 12 m (`sea_bronze.gdshader`: a cor de vértice é o metal, manchas de
    pátina verde-azulada, frisos gravados, brilho de borda e cáustica; perfil em I com aba por fora e
    por dentro, pilastras na base com capitel dourado e, a cada três nervuras, um **medalhão dourado
    com o tridente** pendurado no alto, virado para quem chega), espinha no topo com friso de LED,
    portais de pedra onde a pista sai da água e um anel ligando ao Túnel de Cristal. `SeaTube.clearance`/`covers`/`inside`/`blocked` são usados por
    ruínas, bichos, recifes e vulcões para ficar do lado de fora. **Por dentro é seco**: onde o tubo
    atravessa a linha d'água (subida para o Portão e mergulho) a superfície do mar é recortada
    (`SeaTube.surface_carve`, máscara vista de cima em `sea_carve.gdshaderinc`, usada pelo
    `sea_surface.gdshader` — o `water.gdshader` com `CARVE` — e pelo teto), e a neve marinha e as
    bolhas somem dentro do trecho do tubo perto da câmera (`SeaTube.corridor`, passado a cada quadro
    pela `SeaAtmosphere`), chegando bem perto do vidro por fora.
  - Estandartes do tridente pendurados numa nervura a cada três do tubo de vidro (lados
    alternados, por cima da faixa entre a barreira e o vidro).
  - `GlassTunnel` ("túnel"): o **Túnel de Cristal**, o tubo menor dentro do grande, sobre a pista,
    com nervuras de bronze a cada 8 m (o mesmo material do tubo grande; luzes amarelas e friso ciano),
    viga no topo, estandartes e portais de pedra; luz ciano dentro e refletores à noite.
  - `SeaCanyon` ("cânion"): na maior parte da pista submersa (`layout.canyons`: trechos e a folga
    de cada lado entre o tubo e o pé da parede — 5 a 8 m, mais só no polvo e no portal —, ~60% da
    volta debaixo d'água) o tubo corre num **cânion de montanhas submarinas** bem junto dele:
    paredes de rocha do leito até perto da superfície (acima do tubo), com três patamares ondulando,
    cornija no alto e ruído de rocha — uma malha própria, fina (o leito passa escondido atrás dela),
    que não invade o tubo de outro trecho. A **inclinação das paredes varia** ao longo do cânion
    (`SLOPE_RANGE`: penhascos quase retos com patamares estreitos e encostas mais deitadas em
    terraços largos). Onde a pista chega na superfície as paredes **sobem acima
    do mar e viram a cadeia de montanhas** do trecho emerso (a 24 m da pista, picos de 34 a 112 m,
    rocha mais saliente e quase sem patamares). Material `canyon_rock.gdshader`, com muita **variação
    de cor**: estratos em faixas (debaixo d'água ardósia azulada, ocre, ferrugem, roxo acinzentado e
    verde mineral; acima do mar calcário em tons de cinza, com musgo e trepadeiras descendo em manchas), a sequência mudando por
    região, do tom da faixa até bem escuro pela **textura de ruído** (três eixos: manchas, médias,
    grão), escorridos de ferrugem, veios claros de quartzo, rachaduras (textura de células), colônias
    de líquen e esponjas em pontinhos de cores vivas, relevo (normal map do ruído), musgo e areia nos
    patamares, incrustações de coral, cáustica e mais escuro com a profundidade; acima do mar
    vegetação, líquen alaranjado e a faixa molhada. Nas paredes crescem (via `SeaReef.place`) corais,
    leques colados na rocha, esponjas e anêmonas saindo dela, kelp e capim no pé, **pedras** no pé e
    nos patamares, algas penduradas da cornija e musgo na borda, **jardins de corais elaborados** a
    cada 17 m nos patamares (`SeaReef.garden`), prateleiras de coral de placa e chicotes-do-mar na
    face, corais moles de cabeça para baixo na cornija e **cavernas** na face (`cave_mouth.gdshader`:
    a boca escura com pedras em volta, a sobrancelha de pedra por cima com estalactites e o cascalho na
    soleira, pontinhos de bioluminescência e, às vezes, os olhos de uma
    moreia); nas montanhas, arbustos e **árvores**
    (pinheiros-mansos, ciprestes e pinheiros de `CityProps.add_trees`) na crista e na serra. **Luzes coloridas
    submarinas** (~130): cristais acesos nos patamares (e no leito dos trechos abertos), um facho
    aditivo (`sea_beam.gdshader`) e uma `OmniLight3D` de verdade, mais fortes no entardecer e à
    noite. `SeaCanyon.open_spans` dá os trechos abertos (anfiteatro, templo e abismo).
  - `CanyonRuins` (na etapa "cânion"): ruínas de Atlântida junto da pista para dar variedade —
    **pontes de pedra atravessando o cânion por cima do tubo** (6: um arco grande que acompanha a
    seção do tubo ou do túnel de cristal 2,5 m por fora, com os pés no fundo dos dois lados, aduelas
    alternando pedra escura e tijolo e o fecho com o medalhão dourado do tridente, cornija, tabuleiro com mureta abaixo da superfície, estandartes e lanternas;
    algumas com o tabuleiro desabado no meio), **fachadas de templo** esculpidas no pé das paredes
    (colunas, entablamento e frontão entrando na rocha, porta escura, estátua ou estandartes),
    colunas quebradas e tambores caídos nos patamares e, nos trechos abertos, **aquedutos de dois
    andares** ao lado do tubo; tudo com corais, algas e musgo, e nada dentro do tubo.
  - `AtlantisRuins` ("ruínas"): Templo de Poseidon por fora da Curva do Templo (escadaria, colunas,
    friso de tríglifos, frontão com a moldura saliente, o tímpano recuado, o **tridente dourado** em
    relevo e os acrotérios, e a estátua), colunatas na avenida, o **Portal de Atlântida** (arco sobre a pista, 15 m
    livres), o **Tridente do abismo** (um tridente gigante de bronze com pátina e pontas de ouro,
    `sea_bronze.gdshader`, fincado no fundo da fossa por fora da Chicane do Tridente, com as pontas a
    3 m da superfície: de quem freia para a chicane ele aparece bem à frente; o Portal com pilastras e
    capitel nos pilares, aduelas alternando pedra e tijolo, a pedra de fecho saliente com o tridente
    dourado em relevo e a cornija), a muralha em arcos de dois andares atrás das arquibancadas do anfiteatro e, ao longe,
    prédios em ruínas (com pedaços do telhado caídos dentro, blocos soltos em volta e, às vezes, a
    escadaria e meio frontão), torres (cornijas a cada andar, janelas em arco, ameias faltando e
    blocos caídos no pé), aquedutos em ruínas (`AtlantisRuins.aqueduct`: dois andares,
    contrafortes, o canal no alto com as lajes, pontas e vãos desabados; os arcos com plinto,
    imposta, aduelas de tijolo, fecho e cornija) e colunas (cada uma no chão do seu lugar) com
    lanternas (globo aceso com o anel e a tampa de bronze em cúpula), estandartes azuis com o tridente
    dourado (`banner_trident.gdshader`, desenhado no shader) e estátuas, tudo fora do tubo; corais
    no pé das colunas, musgo no alto e algas penduradas nas arcadas. As **colunas** (`column`, usadas
    pelo templo, pela avenida, pelas praças, pelas fachadas do cânion e pelas ruínas) são jônicas: base
    moldurada, fuste com êntase e doze caneluras em facetas (o toon mostra as listras), equino, as duas
    volutas enroladas e o ábaco; as quebradas têm o topo irregular. A muralha do anfiteatro tem
    estátuas (Poseidon e a deusa, alternando) em pedestais no alto.
    Os **colossos** (`_colossi`): Poseidon em pé com o tridente, Poseidon no trono e o busto da deusa,
    gigantes (até ~35 m), em pedestais saindo do leito a poucos metros do vidro nos trechos abertos, com
    a cabeça a 3 m da superfície (da pista se vê o colosso da coxa para cima), cobertos de coral e musgo
    (material próprio da pedra), com algas penduradas, jardins de corais no pé e lanternas nos cantos.
    Cada lanterna (as das ruínas, das pontes, dos aquedutos e das praças) e cada lâmpada âmbar das
    nervuras do tubo e do túnel ganha um **halo dourado** (`build_halos`: billboards aditivos do
    `vent_glow.gdshader` num MultiMesh por célula): as ruínas ficam pontilhadas de luz quente na água azul.
  - `SeaVents` ("vulcões"): **10 vulcões de bolhas** logo ao lado do tubo nos trechos abertos (3 a 22 m
    da borda dele, sem encostar no tubo, na laje nem nos arcos) — montes de rocha vulcânica irregular
    (anéis com ruído, sulcos de lava escorrida), crostas minerais coloridas perto da boca (enxofre,
    ferrugem, esteiras de bactérias), almofadas de lava, a cratera acesa, rachaduras de lava, halo
    laranja (`vent_glow.gdshader`) e uma luz de verdade; **chaminés** em volta da boca (fumarolas
    negras: troncos tortos e encaroçados, largos no pé e finos no alto, com crostas de enxofre e
    ferrugem em manchas perto da boca e a esteira branca no pé) soltando fumaça escura e bolhas, as
    rachaduras de lava finas e em zigue-zague, com falhas, **vermes tubulares** no pé (tubos brancos
    com a pluma vermelha), a água
    tremendo de calor sobre a boca (`vent_shimmer.gdshader`), a coluna de bolhas até a superfície
    (`vent_bubbles.gdshader`, sem emissor; o modo `puff` faz a fumaça) e a espuma onde ela chega.
  - `SeaRelics` ("relíquias"): o que enche o leito nos trechos abertos, dos dois lados do tubo (perto
    na maioria): **naufrágios de galés** (casco de tábuas tombado e meio enterrado — 26 seções com o
    bojo arredondado de nove pontos e as fiadas de tábuas finas —, o rombo com as costelas à mostra e
    tábuas quebradas saindo tortas, aríete de bronze, popa enrolada, remos, mastro com a vela do
    tridente ou quebrado, ânforas), **praças afundadas** (lajes com a areia nas bordas, templo redondo de cúpula
    meio desabada, fonte com estátua ou estátua no pedestal, muretas de casas, escadaria, lanternas,
    o piso em mosaico com a estrela de oito pontas em azul-marinho e dourado e as faixas azul e
    terracota),
    **arcos de pedra** naturais e **pináculos** (malhas de rocha varridas, com ruído e camadas, na
    rocha estratificada do cânion) com corais no topo, campos de **ânforas** (com as faixas pintadas de
    preto) com âncora e baú de moedas (tábuas, cintas e cantos de bronze, fechadura dourada e a tampa
    abobadada aberta), **estátuas gigantes** caídas (Poseidon tombado de costas, com as costas na areia, e o
    rosto, o busto e o sentado meio enterrados, cada um na sua profundidade) e, junto do vidro, **poças de vida**
    (marisco gigante com o manto colorido, estrelas-do-mar, ouriços, anêmonas). As peças saem de um
    saco embaralhado na proporção dos pesos (quem não coube tenta no próximo lugar e, depois de três
    vezes, vai para o fundo do saco), então nenhuma falta quando o traçado muda. Cada peça ocupa o seu
    lugar do leito (`SeaFloor.claim`): os recifes não nascem dentro e os bichos grandes passam por
    cima.
  - `PoseidonGate` ("portão"): no trecho emerso, a **cadeia de montanhas** do cânion em volta da
    pista com **três cachoeiras grandes e largas** (`WIDE_FALLS`: cortinas de 76 a 96 m saltando do
    alto da montanha em arco por cima da encosta, a velocidade de cada coluna calculada para passar
    na frente da rocha; `waterfall.gdshader` modo 3, com espuma ao longo do pé e névoa subindo, modo
    4), **dois aquedutos de pedra por cima da pista** (`AQUEDUCTS`: de montanha a montanha, o arco
    grande sobre a ponte com os pilares na água, arcos menores até as montanhas, um andar de arcos
    pequenos em cima com o canal de água despejando no mar dos dois lados, estandartes,
    **trepadeiras** penduradas — nunca a menos de 14 m do asfalto —, tufos de plantas debruçados nas
    bordas, arbustos e árvores em cima), **cipós** trançados pendendo de uma montanha à outra por
    cima da pista, **árvores gigantes** saindo da face das montanhas e se debruçando sobre a pista
    (em três trechos, `CANOPY_ZONES`, as copas dos dois lados se juntam e **fecham o céu**; tudo a
    14 m ou mais do asfalto), mastros com estandartes a cada 24 m dos dois lados da ponte e
    bandeiras grandes nas cristas, **dois rostos gigantes de Poseidon** esculpidos na face com
    cachoeiras saindo da boca, Poseidon com o tridente no pico mais alto, ruínas nas cristas, o
    **arco-íris** à frente da ponte (só de dia), peixes-voadores saltando e gaivotas.
  - `SeaReef` ("recifes"): recifes em manchas sobre **pedras com musgo** (coral ramificado, de
    mesa, cérebro com sulcos, esponjas em tubo, leques em rede e anêmonas; os de cima crescem sobre
    as pedras; mais as peças elaboradas: prateleiras de coral de placa, coral-pilar, esponja-barril,
    coral mole com cachos de pólipos, chicote-do-mar, marisco gigante, estrela-do-mar, ouriço e
    vermes tubulares), florestas de kelp e capim do mar (mais nos trechos abertos, nada dentro da rocha do
    cânion), mais o que as construções e as paredes do cânion registram (`hang`/`cluster`/`moss`/
    `place`). Tudo em MultiMesh por blocos com `coral.gdshader` (cor por instância — cores cheias, não
    claras demais: as claras viravam pastel de brinquedo na luz azulada —, escura na base e clareando
    para um tom mais quente nas pontas, um pouco de luz própria para os vermelhos e laranjas não
    apagarem, balanço da corrente, pólipos que brilham à noite, desenho na superfície e a cavidade
    escura no miolo dos tubos). O coral ramificado é um chifre-de-veado (galhos que se curvam e abrem em
    volta até o terceiro nível, com galhos curtos no meio), o coral-cérebro é caroçudo, o de mesa tem
    dois andares com a borda em lóbulos, o leque (gorgônia) é curvo como uma concha aberta, a anêmona
    tem a coluna, o disco oral com a boca escura e três voltas de tentáculos curvos com as pontas em
    bolinha, a estrela-do-mar tem o disco abaulado e cinco braços roliços com as pontas erguidas, o
    capim do mar tem onze folhas em fita curvando e torcendo, o kelp tem lâminas compridas que sobem
    e caem, mais cheias no alto, as prateleiras de coral de placa têm anéis de crescimento e a borda
    subindo, o coral-pilar tem os caroços das colônias, a esponja-barril tem os gomos, a borda ondulada
    e o miolo escuro, o coral mole se divide em galhos com cachos de pólipos (uma couve-flor), os
    chicotes-do-mar têm a ponta arredondada e os pólipos, o marisco tem mais gomos na concha, o ouriço
    tem mais espinhos e de tamanhos variados, os vermes tubulares têm anéis de crescimento e a pluma
    com oito filamentos, as algas penduradas têm folhas alternadas, o musgo tem os tufos fofos na borda
    e as pedras do recife têm camadas de estrato e o topo achatado. A âncora das relíquias tem a coroa,
    os braços de seção redonda com as patas em pá e o bico, e o cepo com as pontas arredondadas.
  - `SeaWorld` ("oceano"): a superfície em `water_level` — vista de cima o mar (`water.gdshader`),
    vista de baixo o **espelho d'água** (`sea_ceiling.gdshader`): pela **janela de Snell** o que
    está acima do mar — o céu de verdade do período com as nuvens e o sol, as montanhas, as
    cachoeiras e os barcos — refratado (água → ar) e distorcido pelas ondas, procurado na imagem da
    **janela do céu** (`SkyWindow`: `SubViewport` com uma câmera na superfície olhando para cima,
    só a camada `SeaWorld.WINDOW_LAYER`, com uma cópia do ambiente de fora d'água, desenhada só com a
    câmera debaixo d'água); fora dela (reflexão total) a superfície reflete a água funda: prateada
    perto da borda da janela (`mirror_tint` do período) e escurecendo até a cor da água no horizonte,
    com as linhas de luz das ondas — sem copiar a tela (o reflexo da cena virava riscos coloridos e o
    céu dobrado punha nuvens no teto todo), então o teto é opaco; o Fresnel e a borda clara entre os
    dois;
    **barcos e navios** perto da pista (`SeaBoats`: lanchas e veleiros bem por cima dela, ao longo,
    e navios ao lado, a 110–230 m, nos trechos abertos e fundos, indo e voltando, com esteira; o fundo
    dos navios debaixo d'água é de verdade — seções em V com a pintura vermelha antiincrustante, o
    bulbo da proa, a hélice e o leme —; as rotas não passam sobre rocha, o tubo perto da superfície
    nem a ponte);
    raios de sol descendo pela água (`sea_rays.gdshader`: inclinados pela luz já refratada — no máximo
    ~48,6° da vertical —, abrindo um pouco para baixo e com filetes por dentro), neve marinha e bolhas
    em volta da câmera
    (`sea_specks.gdshader`: posições numa caixa que o shader repete em volta da câmera, sem emissor;
    fora do tubo) e a cáustica sobre os pisos (`sea_caustic_overlay.gdshader`).
  - `SeaLife` ("vida marinha"): nos **trechos abertos** (sem cânion), muitos bichos — até 24 cardumes de
    peixinhos (MultiMesh: corpo fusiforme em anéis, cauda em forquilha, dorsal e peitorais;
    `fish.gdshader` com quatro espécies desenhadas no shader — cirurgião-amarelo, cirurgião-azul,
    sardinha e palhaço), raias-manta, **baleias grandes** (34 a 39 m,
    indo e voltando junto do tubo, do lado sem arquibancadas nem boxes: um grupo com filhote ao lado
    do abismo e mais quatro nos trechos abertos), tubarões,
    tartarugas e dois grupos de golfinhos (rotas fora do tubo, acima do leito; as órbitas sobem o que
    precisarem para passar por cima das ruínas, naufrágios e vulcões, e os bandos contam a altura e a
    largura em separado: um cardume é bem mais largo que alto), o polvo gigante numa
    coluna por fora da Curva do
    Polvo e grupos de **águas-vivas brilhantes**, **tubarões-baleia** pintados passando devagar junto do tubo, bichos
    **passando logo acima do vidro** na volta toda debaixo d'água, também nos cânions (`_over_tube`:
    raias, tartarugas, tubarões, golfinhos e tubarões-baleia grandes indo e voltando ao longo da pista,
    1,5 a 4 m acima do tubo, levados pela `_Patrol` — um nó só para todos, porque o vaivém do
    `SceneryAnimator` sobe e desce 4 m e ali não há essa folga), cardumes pequenos bem perto do vidro e
    **cardumes em redemoinho** (`_vortices`: ~560 peixinhos num funil de 18 m em três camadas que giram
    em velocidades diferentes) (as águas-vivas: sino em domo com a borda em lóbulos, quatro braços
    orais franzidos e dezesseis tentáculos finos; `jellyfish.gdshader`, aditivas, mais fortes à
    noite); todos andam pelo `SceneryAnimator` (Rust) e nadam no shader (`sea_creature.gdshader`: um
    material só, cor e nado por *instance uniform*, peso da animação na cor de vértice).
- **Saindo da água** (`SeaSplash`): quando a câmera passa da água para o ar (andando, depois de um
  tempo debaixo d'água; cortes de câmera não contam), gotas na lente com a imagem refratada atrás
  delas — pequenas quase paradas e grandes escorrendo com rastro — e a película d'água descendo
  pela tela no começo (`water_lens.gdshader`, numa `CanvasLayer` embaixo do HUD, ~2,8 s), mais o som
  da água escorrendo (`water_exit.wav`: o estouro na superfície, um tum grave, a água escorrendo e
  pingos; bus Crowd).
- **Linha d'água** (`SeaAtmosphere`): a altura da câmera contra `water_level` mistura (faixa de
  ±0,8 m) o ambiente do período com o de **debaixo d'água** (`SeaWorld.UNDER`: névoa densa azul-turquesa — de dia mais
  clara e com os raios de sol mais fortes, para a água ficar luminosa —,
  céu e reflexos de água, luz do sol mais fraca e fria, sem névoa rasteira nem espalhamento da luz na
  névoa; a perspectiva aérea zerada, então a névoa é só a cor da água — com o céu misturado o fundo
  ficava azul-claro e lavado —, e a névoa de altura escurecendo a água abaixo de `deep_start` m de
  profundidade: as fossas somem no escuro); reaplica só quando muda. Só mexe no que o `Daylight`
  define de novo, mais `fog_sky_affect`, `fog_sun_scatter`, a perspectiva aérea e a névoa de altura,
  devolvidos ao sair da pista. **Noite**: água azul-marinho, LEDs, vidro e águas-vivas brilhando, sem
  raios de sol; **entardecer**: água azul-arroxeada, luz e cáustica douradas.
- **Iluminação noturna** (`scripts/track/sea_glow.gd`, `SeaGlow`, chamado no fim da etapa
  "recifes"): a pista no fundo do mar não tem postes, então à noite quem a ilumina é o cenário. A
  cada 30 m (lados alternados) há uma fonte de luz de verdade, escolhida pelo que existe ali:
  - **corais atrás do vidro** (42): onde o recife ou as colônias das construções ficam a até 9 m do
    vidro do tubo, na altura da pista, o grupo acende — um halo na cor dos corais
    (`sea_glow_halo.gdshader`, cor por instância, só à noite) e um facho dessa cor sobre a pista
    (os verdes viram verde-água, para a pedra não ficar com cara de radioativa);
  - **águas-vivas-lanterna** (76): no tubo sem coral por perto (os cânions), um trio de águas-vivas
    grandes (a malha das da `SeaLife`) flutuando a 2,6 m do vidro, rosa, ciano ou violeta, com o
    facho na cor delas;
  - **lâmpadas das nervuras** (10): onde nem a água-viva cabe (rocha encostada no vidro ou a pista
    chegando à linha d'água), a lâmpada de bronze da nervura do tubo passa a iluminar de verdade;
  - **postes de lanterna** (19): no trecho emerso (Portão de Poseidon), postes de pedra de 3,6 m
    atrás da barreira com a lanterna de Atlântida, de luz branco-quente.
  O túnel de cristal fica com os refletores que já tinha. As luzes acendem com o período
  (`SeaGlow.apply_mood`, pela `SeaWorld`: apagadas de dia, fracas no entardecer; ficam fora do
  grupo `night_lights`, porque a dosagem da reta dos boxes as apagava quase todas ali), sem sombra
  e sem brilho especular (no piso de vidro ele
  virava um clarão oval), somem a partir de 170 m e têm queda fraca com a distância (expoente 0,4:
  a fonte fica atrás do vidro, a ~10 m do meio da pista). As de fora do tubo são `SpotLight3D`
  largos apontados para a pista (não acendem a parede do cânion atrás delas). Os pólipos dos corais
  brilham mais à noite (`coral.gdshader`). O servidor não cria nada disso. Custo medido à noite, em
  A/B intercalado ligando e desligando o nó (147 luzes, 1600×900, RTX 3050 de notebook): ~0,5 ms de
  GPU por quadro (2–3%).
  `tests/atlantis_night_shots.gd -- <pasta> [prefixo] [pontos] [horário] --offline` captura a volta
  inteira à noite (perseguição e piloto), uma fonte de cada tipo de perto, e imprime o brilho médio
  do piso em cada ponto, para comparar antes e depois.
- **Modelos** (`blender/build_atlantis.py`, `blender -b --factory-startup -P blender/build_atlantis.py
  [-- --render <pasta>] [--only=nomes] [--out <pasta>]`, em `assets/track/atlantis_abyss/models/`;
  frente para −Y no Blender, +Z no jogo). O `build_atlantis.py` só junta, escala, reduz até o limite
  de triângulos de cada peça, pinta a cor de vértice e exporta; as peças ficam em
  `blender/atlantis_statues.py` e `blender/atlantis_creatures.py`.
  - **Bichos** (`atlantis_creatures.py`): modelados por seções já na resolução final (o corpo é um
    tubo de anéis em superelipse com costuras onde a cor muda, as nadadeiras são perfis de asa, olhos,
    tubérculos, cracas e fendas são peças encaixadas). **Jubarte** (~9 mil triângulos: cabeça achatada
    com tubérculos, mandíbula, pregas da garganta, peitorais de 1/3 do corpo com o bordo ondulado,
    corcova, cauda com o entalhe e a borda serrilhada, cracas), **raia-manta** (asa em aerofólio,
    lobos cefálicos enrolados, fendas das guelras, as manchas brancas dos ombros), **tubarão**
    (galha-preta: cinco fendas, duas dorsais, cauda heterocerca, contra-sombreamento nítido e as
    pontas pretas), **golfinho** (bico, melão, dorsal falcada, o capote escuro), **tartaruga-verde**
    (carapaça com as placas de verdade em relevo, plastrão claro, nadadeiras da frente longas como
    asas) e o **polvo** (manto rugoso, olhos com a pupila em barra, sifão, membrana e oito braços
    com as ventosas: três descem enrolados na coluna, cinco ficam soltos com as pontas enroladas) e
    o **tubarão-baleia** (11 m: cabeça larga e achatada com a boca enorme na frente, olhos pequenos nos
    cantos, cinco fendas compridas, a primeira dorsal bem atrás, peitorais grandes em foice e a cauda
    em meia-lua; as pintas brancas em fileiras do dorso são desenhadas no shader, `spots = 2`).
    A cor de vértice vai para o `sea_creature.gdshader`: R = peso do nado, G = ventre, B =
    escurecimento (olhos, guelras, sulcos, bordas das placas, oclusão) e A = a cor de destaque; a cor
    final é `mix(mix(dorso, ventre, G), destaque, A) × (1 − 0,85·B)`, com dorso, ventre e destaque de
    cada bicho por *instance uniform* (`SeaLife.LOOK`).
  - **Estátuas** (`atlantis_statues.py`): esculpidas como um campo de distância em numpy e viradas
    em malha pelo OpenVDB do Blender (mechas, dobras e musculatura em relevo sobre o volume, os cachos
    como botões com o sulco em espiral, as peças duras — trono, plinto, base do busto — com arestas
    vivas; na redução o rosto e as mãos ficam com a maior parte dos triângulos). O **rosto das
    cachoeiras** (28 m: testa franzida, olhos fundos, nariz grego, a boca aberta e funda com o lábio de
    baixo de bica — `PoseidonGate.FACE_MOUTH` = 10,8 m de altura e 8,7 m à frente, a água com a
    largura da boca —, bigode, barba longa em mechas e cachos, juba de ondas do mar e coroa de nove
    pontas), **Poseidon em pé** (15 m: contrapposto, o punho fechado no tridente farpado, himátio com
    o rolo na cintura e as dobras, sandálias e plinto), **Poseidon sentado** (11 m: trono com o encosto
    em leque de concha, golfinhos nos braços e ondas nos painéis, himátio no colo, o tridente em pé) e
    o **busto da deusa** (7,8 m: rosto sereno, cabelo repartido com o coque torcido e as mechas
    onduladas, o diadema em crescente baixo com a concha, quíton com dobras e a base moldurada). A cor de vértice é a pedra
    escurecida pela oclusão medida no campo (os sulcos e o fundo da boca escuros), mais o dourado das
    coroas, dos tridentes e do diadema; a pedra de Atlântida (`sea_stone`) clareia os cinzas para o
    mármore e mantém o dourado.
- **Som** (`SeaAudio`, sons de `python tools/generate_sea_sounds.py` em `assets/audio/ambient/`, bus
  Crowd; `water_exit.wav` é da saída da água): debaixo d'água o zumbido grave e as bolhas (entram e
  saem com a linha d'água) e cantos de
  baleia de vez em quando; no Portão, o rugido de cada cachoeira, e o borbulhar de cada vulcão (3D,
  só perto da câmera).
- Teste: `tests/atlantis_abyss_test.gd` (traçado abaixo e acima da água, a Chicane do Tridente
  (direita-esquerda, escape largo) e o tridente gigante fora do tubo, pisos, grid e 14 boxes,
  boxes antes da linha, barreira em toda a volta, nada sobre a pista, cenário gerado, pista submersa
  toda dentro do tubo ou do túnel, corais e águas-vivas fora do tubo, vulcões, barcos e baleias
  grandes perto do tubo, cânion na maior parte da pista submersa com as paredes fora do tubo e a
  inclinação variando, pontes, fachadas e aquedutos do cânion fora do tubo, montanhas no trecho
  emerso com as cachoeiras largas fora da laje e os aquedutos por cima da pista, paredes perto do
  tubo, árvores nas montanhas, luzes coloridas, bichos grandes nos trechos abertos, vulcões perto do
  tubo com chaminés, relíquias dos trechos abertos fora do tubo, corais elaborados, cavernas,
  estandartes no tubo e no aqueduto, cipós e árvores sobre a pista com a folga dos carros, bandeiras
  nas cristas, barcos perto da pista, a janela do céu, troca de névoa na linha d'água e o
  Environment de volta ao sair, gotas na tela e som saindo da água, o piso hexagonal com as setas de
  luz e os painéis BOOST dentro do tubo, os halos das lanternas, os colossos fora do tubo e abaixo da
  superfície, os bichos por cima do tubo, os tubarões-baleia e os redemoinhos, carro parado nas curvas e
  rampas); a galeria dos modelos em `tests/atlantis_models_gallery.gd` (com janela, `--offline`: esconde
  o cenário e monta cada peça do fundo do mar sozinha, de perto, num lugar plano do leito longe da
  pista, com os materiais e a luz do jogo — uma captura por peça); capturas em
  `tests/atlantis_abyss_shots.gd` (com janela: rode com `--offline`), inclusive
  a Chicane do Tridente (chegando, por dentro e do alto), o tridente gigante, um cardume, as
  águas-vivas, o kelp, um recife do leito e as relíquias de perto, os colossos (da pista e de fora), um
  bicho passando por cima do tubo, o tubarão-baleia, um redemoinho, as setas de luz e um painel BOOST.

## Rainbow Raceway (pista fantasia fofa nas nuvens)

Terceira pista da categoria **Fantasia**: uma pista cor-de-rosa flutuando sobre nuvens de algodão-doce,
entre ilhas voadoras, arco-íris e ursinhos de pelúcia. `scenes/tracks/rainbow_raceway.tscn` +
`resources/tracks/rainbow_raceway_layout.tres` (grupo "Nuvens" do `TrackLayout`: `clouds = true` e
`cloud_floor`, a altura do mar de nuvens lá embaixo; o túnel em `tunnel`).

- **Traçado** (`python tools/build_rainbow_raceway.py [--debug pasta]`, o método por trechos da Sky
  Aerobase). 4,23 km, anti-horário, de 8 a 41 m de altura: **Reta do Arco-Íris** (boxes, grid e
  arquibancadas, ~820 m somando o fim da volta), Curva do Ursinho, Subida do Algodão, Esses das Nuvens,
  Reta do Castelo, **Grampo do Castelo** (165°, raio 34 m), Ponte Levadiça, Curva da Torre, o **Túnel do
  Arco-Íris** (265 m), Esse das Bolhas, a **Reta do Mirante** e a **Espiral do Algodão-Doce** (300° de
  raio 66 m descendo 18 m em volta da Torre de Algodão-Doce), que sai **por baixo da Reta do Mirante**
  (o único cruzamento da pista: 19 m de folga, a 60°; o rumo soma 720° — `DIRECTION = 2` no gerador),
  a Passagem do Arco-Íris, a Curva do Pirulito, Reta das Cachoeiras, a **Chicane da Estrela**
  (esquerda-direita de raio 22 m), Reta dos Balões, Curva do Coração, Reta dos Ursinhos e a Última
  Curva. O gerador confere que há exatamente um cruzamento com folga e que os outros trechos não
  vizinhos ficam a 60 m ou mais. A linha de corrida (`rainbow_raceway_raceline.csv`) leva a elevação, como
  a de Suzuka: o `RacingLine` projeta cada ponto com a altura e não mistura os dois níveis no cruzamento.
  Os bots fazem ~76 s (volta mínima plausível online: 55 s).
- **Barreiras em toda a volta** (ninguém cai; não há `FallWatch`): muro acolchoado de plástico
  **cor-de-rosa forte e brilhante** em gomos de 8 m (costura escura entre eles, rodapé magenta, friso
  claro), com o topo arredondado, um **rolo de almofada** rosa-claro por cima com um filete branco, um
  **coração aceso** com moldura no meio de cada gomo (grande e pequeno alternando) e brilhinhos de
  quatro pontas (`TrackBarriers._cloud_wall`; colisão igual à das outras pistas). Escape maior por fora
  das curvas lentas; laje de colisão sob os pisos (`DeckFloor`); 14 boxes (todo o grid online).
- **Pista** (`TrackRoad`, com `clouds`): **piso cor-de-rosa envernizado em placas**
  (`track_surface_gloss.gdshader`: o piso de sempre com brilho e reflexo do céu; as juntas das placas,
  um tom mais escuro, são pintadas: uma atravessada a cada 6 m e duas ao longo da pista), **zebras de
  arco-íris** (as seis cores em sequência), faixa creme até a barreira com as **seis listras do
  arco-íris** no pé dela, **corações brancos pintados** no meio da pista (vazados a cada ~55 m nas
  retas, com um par de pequenos cheios nas faixas) e, na saída de cada curva lenta, uma **estrela de
  arrancada** acesa (grande, com moldura cor-de-rosa e contorno branco, o **rastro das seis cores do
  arco-íris** chegando nela por trás e duas estrelas menores à frente; só enfeite). Os postes são
  **bengalas de doce** listradas com o gancho sobre a pista e uma estrela pendurada (luz de verdade à
  noite).
- **Cores**: nesta pista a cor de vértice é lida como **sRGB** (no `candy.gdshader`, no piso
  envernizado e no `fleece.gdshader`): a cor escrita no código é a que aparece na tela. Lidas como
  lineares, como nas outras pistas, as cores saíam lavadas (um rosa `(1; 0,38; 0,5)` virava quase
  branco). O contorno anime desta pista — que, como nas outras, só aparece nos carros e nos balões de
  mascote; o cenário é macio e sem linha, como na arte de referência — é **cor de amora** e mais
  fino (`line_color` e `line_width` do `outline_post.gdshader` na cena), não preto.
- **Plástico pastel** (`TrackMaterials.candy`, ligado pelo RaceTrack nesta pista): tudo o que passa
  por `TrackMaterials.building()` (barreiras, boxes, arquibancadas, pórticos, castelo, enfeites) usa
  `candy.gdshader` — cinzas e brancos da cor de vértice viram lilás, rosa e creme pela claridade,
  cores fortes ficam, com brilho macio de brinquedo e pontinhos de **açúcar cintilando** de perto.
- **Geração** (ramo `layout.clouds` do `RaceTrack.rebuild`; o servidor pula tudo menos pista,
  barreiras, boxes e objetos, que é o que tem colisão):
  - `CloudDeck` ("almofadas"): laje de glacê sob a pista, de uma borda à outra da plataforma, com a
    beirada branca, as seis listras do arco-íris na lateral e o fundo lilás, apoiada em **nuvens
    fofas** (de pé nas beiradas, aparecendo um pouco acima da laje, e de cabeça para baixo no fundo,
    com umas pendentes maiores); perto do cruzamento as da pista de cima não descem sobre a de baixo.
    Pedaços de ~300 m com a nuvem detalhada até 420 m e uma simples longe.
  - `RainbowTunnel` ("túnel"): abóbada com as seis faixas **acesas em cores vivas** subindo dos dois
    lados até o teto roxo estrelado, **anéis de luz** a cada ~12 m com um pulso correndo no sentido da
    pista, portais de arco-íris translúcido e animado (como os arcos da pista) com estrela nas duas
    bocas e, por fora, a casca rosa coberta de nuvens.
  - `CloudIslands` ("ilhas"): ~60 **ilhas voadoras** (rocha de bala afinando para baixo, em degradê
    pastel e com normais suaves, topo de grama menta ou rosa, contorno de nuvens) longe da plataforma, com **árvores de pirulito e
    de algodão-doce**, arbustos, canteiros de flores, cogumelos, balas de goma, bengalas e **casinhas
    de cupcake** (porta em arco, janelas acesas, granulado, cereja e chaminé de bengala), agrupados por
    célula do mapa num MultiMesh por tipo (`CandyDecor`). **Cachoeiras** pastel caindo das beiradas
    (`candy_fall.gdshader`: filetes, arco-íris no meio da queda, somem em névoa) com riacho até a
    borda, nuvens de névoa e arco-íris pequenos. Marcos (`CloudIslands.LANDMARKS`): a ilha do
    castelo, a **Ilha do Coração** (moldura de coração gigante), a **Ilha das Cachoeiras** (alta, três
    quedas), a **Ilha dos Ursinhos**, a do Ursinho da curva 1, a **Ilha dos Doces** (cupcakes,
    rosquinhas e pirulitos gigantes) e a ilha da torre no meio da espiral (`spiral_center`). E os
    **jardins** (`_gardens`, ~23): ilhas coladas na plataforma da pista (um a cada ~120 m, lados
    alternados, onde couber: fora do túnel, dos boxes, das arquibancadas, do cruzamento e de trechos
    inclinados), com o topo de grama na altura do asfalto — a pista passa pela beirada deles, como na
    vista de cima da arte de referência —, árvores de pirulito e de algodão-doce grandes, canteiros,
    casinhas, **mastros com bandeira de coração** junto da pista e a cachoeira caindo do lado de fora.
  - `CandyCastle` ("castelo"): o **Castelo de Algodão-Doce** no campo interno, de frente para a
    largada: base em degraus, muralha de oito lados com ameias e glacê escorrendo, oito torres com
    telhado de bruxa, aba dourada e bandeira, a torre principal com varanda e **janela de coração**,
    quatro torres altas e duas agulhas, portão com ponte levadiça e janelas acesas à noite, com um
    **arco-íris translúcido** por trás; e a **Torre de Algodão-Doce** (forminha listrada e uma espiral de
    sorvete subindo até ~66 m, com cereja e coração) que a pista contorna na espiral.
  - `HeartArches` ("arcos"): o **Arco do Coração** na largada — um **tubo grosso de pelúcia**
    cor-de-rosa com manchas pastel (3,3 m de raio; `fleece.gdshader`: caroços de lã na cor e no relevo,
    luz envolvente, borda clara, sem contorno) sobre a pista e a pista dos boxes, as seis faixas largas
    do arco-íris por dentro, no topo a **almofada branca felpuda em forma de coração** com o coração
    cor-de-rosa brilhante e o miolo aceso, estrelas amarelas estufadas nos ombros, montes de nuvem nos
    pés e a **faixa xadrez** lilás e branca que segura as luzes de largada (o `TrackProps` só põe as
    luzes na altura `START_BEAM`) —, **arcos de arco-íris translúcidos e animados** atravessando a
    pista, **portais de pirulitos gigantes** com bandeirolas pastel e o arco-íris sob a ponte do
    cruzamento.
  - **Arcos de arco-íris** (`CandyDecor.add_rainbow` + `shaders/track/rainbow_glass.gdshader`): os seis
    que cruzam a pista, o da ponte, o do letreiro, o do castelo e os dois portais do túnel são de
    "vidro colorido": dá para ver o céu e as nuvens através deles (mais opacos de lado e nas bordas,
    sumindo um pouco nos pés) e são animados — um clarão corre de um pé ao outro, as faixas respiram uma
    depois da outra, a divisa entre elas ondula devagar e pontinhos cintilam na superfície. Sem luz
    (cor própria): à noite acendem. Um nó por arco (`Rainbow<n>`, `BridgeRainbow0`, `TitleRainbow`,
    `CastleRainbow`, `PortalRainbow<n>`; a ordem de desenho dos translúcidos é por nó), com a fase da
    animação e o comprimento do arco por instância. Só o arco-íris de dentro do Arco do Coração
    continua maciço (forra a pelúcia).
  - `PlushFriends` ("pelúcias"): **ursinhos e coelhinhos de pelúcia** em cinco modelos
    (`blender/cloud_plush.py`: metabolas fundidas num corpo gorducho — cabeça grande, bochechas,
    focinho, orelhas, topete, braços roliços e pés grandes —, olhos com dois brilhos, **nariz de
    coração**, boquinha, bochechas coradas e **coração na sola de cada pé**, presos na superfície por
    raycast): acenando, **comemorando** com os dois braços, **abraçando um coração**, **dormindo** de
    bruços e o coelhinho acenando; `blender -b --factory-startup -P blender/build_clouds.py` gera os
    `.glb` em `assets/track/rainbow_raceway/models/`. O `plush.gdshader` dá o pelo felpudo (caroços de
    lã, borda clara, sem contorno), o braço que acena girando em volta do ombro e, na barriga clara, um
    **emblema** desenhado no shader (arco-íris, coração, estrela, flor, sol ou lua, um por bicho; o UV
    da malha é a posição no emblema); a cor do pelo, do laço e o emblema vêm de cada instância. Ficam em
    **montes de nuvem logo atrás das barreiras**, grandes (3,6 a 5,2 m; um de 7 a 9 m a cada quatro
    grupos), virados para quem vem; os **dois ursões do Arco do Coração** (10 m: o cor-de-rosa do
    arco-íris acenando e o lilás do coração comemorando, com um amarelinho numa nuvem), o **Ursinho
    gigante** da Curva do Ursinho (22 m), o piquenique na Ilha dos Ursinhos e alguns nas ilhotas e nos
    jardins.
  - `CloudProps` ("doces"): **placas** com coração e tábuas em seta com recados (Label3D na fonte
    Bungee), o letreiro **RAINBOW RACEWAY** em **letras 3D estufadas** cor-de-rosa com o contorno branco
    e um coração de cada lado (`blender/cloud_title.py`, a fonte Bungee extrudada com a borda
    arredondada) numa nuvem depois da largada, com um arco-íris translúcido atrás, nomes nas ilhas grandes, o
    **Mirante das Nuvens** (varanda com binóculos de moeda, bancos e vasos, virada para a torre),
    **caixas de presente** de vidro com coração dentro girando sobre a pista (`gift_box.gdshader`),
    cachos de **balões de coração** balançando nas barreiras (`balloon.gdshader`) e estrelas grandes
    acesas girando no ar.
  - `CloudWorld` ("céu"): mar de nuvens pastel lá embaixo (`cloud_deck.gdshader` mais fechado, fundo
    lilás), nuvens 3D em tons de rosa, lilás e branco em quatro camadas, **arco-íris gigantes** saindo
    do mar de nuvens, **brilhinhos** piscando no ar (`sparkle.gdshader`), **balões de ar quente** (gomos
    pastel ou coração estufado, passeando com o `SceneryAnimator`), pombinhas e as equipes nos boxes. `apply_mood` deixa o céu pastel em todos os períodos (**azul-claro com nuvens brancas de sombra rosada** de dia, pêssego e violeta
    no entardecer, índigo estrelado à noite), as nuvens lilases de luar à noite, menos perspectiva
    aérea, um pouco mais de saturação e menos exposição (menos ainda à noite: com as luzes dos postes o
    piso envernizado estourava no branco); o `_EnvKeeper` devolve o Environment do Daylight ao sair.
- **Teste**: `tests/rainbow_raceway_test.gd` (traçado e desnível, o cruzamento com folga e projeção no
  nível certo, asfalto em cima e embaixo da ponte, pisos, grid e 14 boxes, barreira em toda a volta,
  vão livre e nada acima do asfalto, o mundo gerado, arcos e enfeites a mais de 5,5 m sobre a pista,
  as caixas no alto, as nuvens da ponte acima da pista de baixo, ilhas longe da plataforma,
  os jardins colados na plataforma (fora da barreira e abaixo do asfalto), cachoeiras, enfeites e casinhas,
  a torre no meio da espiral, pelúcias atrás das barreiras, os cinco modelos de pelúcia, o arco de
  pelúcia com um ursão de cada lado, o letreiro em letras 3D, placas e textos, luzes à noite, o ambiente
  de volta ao sair e o carro parado no grampo, na espiral, em cima e embaixo da ponte e na chicane);
  capturas em `tests/rainbow_raceway_shots.gd` (com janela, `--offline`) e a galeria das peças em
  `tests/rainbow_models_gallery.gd` (com janela, `--offline`: cada modelo de pelúcia de perto, em três
  cores e emblemas, sem gerar a pista).

## Circuito Vale Real (pista fantasia medieval)

Quarta pista da categoria **Fantasia**, feita a partir de um desenho de conceito (sete setores: Largada
/ Arquibancada Real, Floresta do Vale, Ponte da Cascata, Portão do Castelo, Túnel da Mina, Vila do
Mercado e Reta Final / Castelo; paleta roxo, vermelho, ouro, pedra e verde; brasão do leão dourado).
É um **circuito de campo** como Monza e Suzuka (terreno com morros, floresta, grama 3D, pinheiros,
público) com o tema por cima. `scenes/tracks/vale_real.tscn` + `resources/tracks/vale_real_layout.tres`
(grupo "Reino" do `TrackLayout`: `medieval = true` e `world`, os dados do mundo; o túnel em `tunnel`;
o relevo em `relief`).

- **Traçado** (`python tools/build_vale_real.py [--debug pasta]`, o método por trechos da Sky Aerobase;
  o gerador também escreve o relevo, os dados do mundo e o próprio layout `.tres`, com os `s` de cada
  lugar). 5,15 km, horário, de 14 a 33 m de altura, comprido no sentido norte-sul (no mapa a reta
  principal sobe pelo lado esquerdo, como no conceito): **Reta Real** (boxes, grid, Arquibancada
  Real; ~750 m somando a **Reta dos Cavaleiros** do fim da volta, e ela **aponta para o castelo**),
  os cinco **Esses da Floresta** (direita-esquerda-direita-esquerda-direita, raios de 115 a 190 m,
  subindo), Descida do Vale, Curva do Lenhador, a **Ponte da Cascata** (reta de 180 m, o ponto mais
  baixo desse lado), Curva da Muralha, a subida do **Portão do Castelo**, o **Grampo do Castelo** (110°,
  raio 48 m, o ponto mais alto), a Descida da Mina, o **Túnel da Mina** (351 m numa curva longa de raio
  520 m), a **Chicane do Mercado** (esquerda-direita de raio 32 m), a **Rua do Mercado** (420 m), os
  Esses do Vale, a Reta da Colheita, Curva do Ferreiro, Subida do Moinho, o **Grampo do Moinho** (140°,
  raio 55 m), a Reta das Bandeiras e a **Curva da Coroa** (90°, raio 110 m). As duas retas livres do
  fechamento são perpendiculares (a Reta Real e a Reta das Bandeiras): ida e volta correm paralelas,
  a ~400 m uma da outra. O gerador confere que só a ponte passa sobre a água e que os trechos não
  vizinhos ficam a 90 m ou mais. Os bots fazem ~78 s no difícil (volta mínima plausível online: 60 s).
- **O mundo** (`assets/track/vale_real/vale_real_world.json`, lido por `RoyalWorld`): o **rio** (uma
  polilinha com 8 m de meia-largura) que sai do **poço da cachoeira** (do lado de fora do circuito),
  passa sob a ponte e deságua no **lago** (uma elipse de borda ondulada no miolo do circuito), a 16,5 m
  de altura — a ponte passa 6 m acima; o **morro do castelo** (topo plano 52 m acima do grampo, 215 m
  além dele, bem no eixo da Reta Real) e o **platô da cachoeira**; e o `s` de cada lugar (ponte, portão,
  túnel, vila, relógio, estátuas, moinho) e de cada trecho pelo nome.
- **Terreno** (`TrackTerrain` chama `RoyalWorld.shape_terrain` em cada nó da grade): os morros sobem
  até a altura pedida (nunca sobre a pista: somem junto da área ocupada) e a água **cava** a calha —
  fundo 0,7 a 2,6 m abaixo do nível, margem subindo 0,75 m por metro —, inclusive debaixo da ponte
  (ali o chão normalmente ficaria na altura da pista). Atrás do poço o terreno sobe livre: quem faz o
  paredão é uma malha. O relevo de base (`vale_real_relief.json`, Laplace) já desce para a água. As
  árvores, os pinheiros e a grama 3D não nascem na água nem nas construções: áreas reservadas em
  `track.footprints` (junto da pista) e `track.add_wide_footprint` (longe dela: lago, rio, castelo,
  moinho — `TrackTrees` só conferia as primeiras a menos de 30 m da pista) e malhas em
  `track.grass_blockers` (água, chão da mina, calçamento da vila). O terreno fica plano até o fundo
  das construções (`RoyalWorld.extent`, somado em `RaceTrack.structure_extent`).
- **Tema** (`TrackMaterials.stone`, ligado pelo `RaceTrack` com `layout.medieval`): o material das
  construções vira **pedra de castelo e madeira** (`shaders/track/castle_stone*.gdshader`,
  `ROYAL_STONE` no `building_common.gdshaderinc`): cor de vértice cinza vira cantaria (blocos em fiadas
  desencontradas, cada um num tom), marrom vira tábuas com veio, e cores fortes em faces inclinadas
  ganham fiadas de telha; o que vai em `MeshBuilder.posts()` fica liso (reboco, troncos). A cor de
  vértice é lida como sRGB nesses shaders (ela chega linear: sem isso a pedra fica quase branca e o
  vermelho, cor-de-rosa). Com isso arquibancadas, boxes, muros e objetos mudam sem código próprio. O
  resto:
  - **Barreiras** (`TrackBarriers._royal_wall` / `_royal_fence`): o muro (`BARRIER` variant 1) é de
    pedra com **ameias** (um dente de 1 m por amostra); a barreira comum é uma **cerca de troncos** com
    mourões a cada 4 m. Nenhuma leva alambrado. Colisão igual à das outras pistas.
  - **Panos de brasão** no lugar dos anúncios: `TrackMaterials.ads()` usa
    `assets/track/vale_real/heraldry_atlas.png` — o atlas de anúncios com um pano (vermelho ou roxo,
    com leões, flores-de-lis, losangos ou asnas) em cada célula de marca e as placas de frenagem, setas
    e boxes como estão. `python tools/generate_heraldry.py` desenha o **leão rampante** (`lion.png`,
    por polígonos) e monta o atlas.
  - **Zebras** roxas e douradas; asfalto com o reflexo `"royal"` (veja "Asfalto com reflexo").
  - **Lanternas** (`LIGHTS` variant 1 → `TrackProps._royal_lamp`): poste de madeira com braço de ferro
    e lanterna pendurada, luz quente à noite (`TrackProps.ROYAL_LIGHT`); na linha de chegada, mastros de
    madeira com lanternões.
  - **Arquibancadas** de madeira com mureta de pedra, toldo vermelho e camarote de panos roxos e
    vermelhos no lugar dos vidros (`Grandstands`, bancos `ROYAL_SEATS`).
  - **Cenário**: sem turbinas eólicas nem dirigíveis de anúncio (`TrackScenery`); pedestres na vila
    andam na rua entre as barracas e as casas (`RoyalWorld.walk_lane`).
- **Peças comuns** (`scripts/track/royal_look.gd`): a paleta, os materiais (pano com o leão —
  `royal_banner.gdshader`, que balança mais longe do alto; ferro; luzes — `royal_glow.gdshader`, com
  força de dia e de noite, tremida e pulso; fogo — `royal_fire.gdshader`; água — `royal_water.gdshader`)
  e as peças: estandarte em mastro, pano pendurado, escudo, braseiro em pedestal, tocha de parede,
  torre redonda com cornija, ameias, seteiras acesas e telhado em cone, ameias avulsas, flâmula.
  `RoyalLook.Kit` junta as malhas de uma construção (pedra, telhado, ferro, panos, luzes, brasas,
  chamas) e as luzes de fogo da noite (grupo `night_lights`).
- **Rio, Cascata e Ponte da Cascata** (`royal_river.gd`): a água é **uma malha só** (grade de 4 m no
  nível da água, só nas células com água; cor de vértice = fundura e corrente; riscos de luz correndo
  no rio, parada no lago, espuma na margem, reflexo do céu). A **Cascata**: paredão de rocha em
  ferradura atrás do poço (a altura de cada coluna é a do terreno logo atrás; topo de grama com o
  shader do terreno), três lâminas d'água caindo em arco (`waterfall.gdshader` modo 3), névoa e
  espuma. A **ponte**: três arcos de pedra (intradorso em meia-elipse, `RoyalRiver.soffit`), pilares
  com quebra-mares, torreões nos quatro cantos, estandartes pendurados e tochas; o parapeito é a
  barreira (muro com ameias a 2 m da pista) e o **tabuleiro** entre o asfalto e o parapeito tem
  colisão (piso de escape) — embaixo dele o terreno está cavado.
- **Castelo e Portão** (`royal_castle.gd`): no morro, muralha de 10 lados com torres redondas (todas
  com flâmula), **contrafortes** e, pano sim pano não, um **grande pano de brasão**; no pano virado
  para o Grampo do Castelo fica a **casa do portão** (corpo saliente com ameias entre duas torres de
  ardósia, arco com a grade meio descida, o escudo do leão entre panos roxos, tochas) e dela sai uma
  **calçada** entre muretas, estandartes e braseiros. Dentro: a torre de menagem com torreões, cordões
  de pedra e dois panos de 11 m na face virada para a pista, a grande torre (o conjunto passa de 80 m
  sobre o morro), torres finas de **ardósia** (`SLATE`), o salão com rosácea acesa nos oitões e um
  campanário, janelas acesas. Fora da muralha, no alto do morro, os oito casebres do **burgo**
  (`_burgh`). Do castelo desce uma muralha com torres de vigia (uma a cada três panos) até o **Portão
  do Castelo** sobre a pista: duas torres quadradas de **dois corpos** (embasamento, cordão a meia
  altura, **mata-cães** sob a cornija, o segundo corpo recuado com ameias e o telhado, **guaritas**
  redondas de ardósia nos cantos de fora), o arco (vão de 8,4 m no meio) com mísulas sob as ameias, a
  grade de ferro descida até 5,6 m, o escudo do leão entre dois panos roxos, estandartes, tochas e
  braseiros; o muro do lado de dentro leva panos de brasão. Na chegada (`_gate_guard`), dos dois
  lados, atrás do muro: uma **estátua de cavaleiro** de guarda (a 30 m do portão), um braseiro e um
  estandarte roxo alto. Sem colisão sobre a pista (as torres ficam atrás do muro).
- **Túnel da Mina** (`mine_tunnel.gd`): galeria escavada num **morro de rocha que é uma malha** (o
  terreno embaixo é plano; grama no alto e rocha nas encostas, o shader do terreno): paredes e teto de
  rocha irregular, pórticos de madeira a cada 8 m, lanternas penduradas com luz quente, chão de terra
  batida e, na galeria atrás da cerca, **cristais azuis** acesos (alguns com luz), barris e trilhos
  com vagonetes de minério. Em cada ponta a boca da mina: frente de rocha, pórtico reforçado com as
  picaretas cruzadas, tochas, pedras e o corte de rocha na chegada. Sondas de reflexo com ambiente
  escuro deixam o interior na penumbra de dia.
- **Vila do Mercado** (`market_village.gd`): dos dois lados da Rua do Mercado e da chicane, atrás do
  muro. O **calçamento** vai em três faixas que acompanham o terreno (antes era um plano só na
  inclinação da pista: de um lado afundava no chão e não aparecia). **Feira**: barracas de toldo
  listrado com a saia em bicos, fundo de pano, balcão e uma de quatro mercadorias sorteadas (frutas
  e legumes, pães, rolos de pano, potes), réstias e panos pendurados na trave, lanterna, sacos, cestos
  e barril; entre elas, carroças, pilhas de barris e caixotes. **Casas** de quatro tipos sorteados,
  com recuos, larguras, alturas e cores de reboco diferentes: a de enxaimel (andar de cima saliente
  sobre mísulas), a **casa-torre** (estreita, quatro andares, oitão para a rua), a **de pedra** (oitão
  em degraus, telhado de ardósia) e a **estalagem** (larga, com balcão, tabuleta com emblema dourado,
  lanterna, banco e barris). Todas com janelas de caixilho (`_window`: moldura, travessas, venezianas
  coloridas, floreira em parte delas), porta com verga, ombreiras e degrau (`_door`), cumeeira,
  **águas-furtadas** (telhado ao longo da rua) ou oitão com tabeiras, pendural e janelinha de sótão
  (telhado de frente), chaminé com capelo; algumas com um pano de brasão na fachada, tabuleta e vasos
  na porta. Atrás delas, nos trechos retos, uma **segunda fila** esparsa (`_back_lot`): casebres,
  celeiros de palha, telheiros de pedra, hortas e cercas. A **Torre do Relógio** (quatro mostradores
  acesos com as marcas das horas, cordões, contrafortes, o escudo, panos e tochas) na saída da
  chicane, com a **pracinha do chafariz** ao lado (tanque octogonal, coluna com duas bacias, o leão
  dourado, bancos); mais adiante, do outro lado da rua, o **poço coberto** e a **capela** (nave de
  pedra com o oitão para a rua, porta em arco, rosácea acesa, cruz, janelas altas e contrafortes,
  torre do sino com flecha de ardósia, cemitério murado). O lado de dentro das curvas fechadas fica
  sem casas; a rua dos pedestres (entre as barracas e as casas) fica livre.
- **Objetos do reino** (`royal_props.gd`): o **Arco da Largada** de pedra (torre do lado da
  arquibancada, pilar sobre o muro dos boxes, viga com ameias e o escudo; segura as luzes de largada
  do `TrackProps`), estandartes com o leão a cada ~46 m, as **estátuas dos cavaleiros** na Reta dos
  Cavaleiros (armadura, elmo com penacho, capa, lança com flâmula e o escudo do leão, sobre pedestais,
  com braseiros e estandartes entre elas), braseiros na chegada das curvas fechadas, o **moinho de
  vento** ao lado da Subida do Moinho (as pás giram) e medas e fardos de feno na Reta da Colheita.
- **Detalhes do tema ao longo da volta** (`royal_details.gd`, sem `class_name`: o `RoyalProps`
  carrega com `preload` e a vila e o castelo com `load`; nó `Royal/Details`): cada trecho tem um
  lugar com a cara do nome dele, atrás da barreira, só cenário (sem colisão). A lista é
  `RoyalDetails.SITES` — `[nome, s, lado, afastamento além do que já está construído]` —, na ordem da
  volta: nos **Esses da Floresta**, pilhas de toras com carroça, tocos com machado e cavalete de
  serrar; a **cabana do lenhador** com telheiro de lenha; uma **capelinha** de beira de estrada; uma
  **torre de vigia** de madeira (há outras na Descida do Vale e no Grampo do Moinho). Na **Descida do
  Vale**, o **círculo de pedras** erguidas (dois trílitos, a pedra do altar). Na **Curva do
  Lenhador**, o acampamento (toras, barracas, fogueira, tronco derrubado). Na **Curva da Muralha**, os
  restos da **muralha velha** acompanhando a curva (panos quebrados, torre em ruína, blocos caídos,
  hera) e as barracas de uma guarda. No **Grampo do Castelo**, o **acampamento do cerco**: trabuco
  (~21 m com o braço), munição empilhada, tenda e barracas da guarda, fogueira, cavaletes de lanças e
  de escudos, estacas. Na **Descida da Mina**, o **garimpo**: trilhos com vagonetes de minério e
  cristais azuis acesos, guincho sobre o poço, monte de minério, escoras, o cavalete das picaretas
  cruzadas. Nos **Esses do Vale**, o **cercado das ovelhas** com o abrigo do pastor, a **ruína de uma
  torre** e outra capelinha. Na **Reta da Colheita** (do lado sem público), a **fazenda** (celeiro de
  palha, carroça de feno, medas, galinheiro, cercas) e dois **trigais** de 76 m (leiras douradas em
  cunha) com espantalhos e fardos. Na **Curva do Ferreiro** (por fora, no fim da reta), a **forja**:
  telheiro, fornalha com chaminé e brasa acesa (uma luz à noite), fole, bigorna com martelo, tina,
  rebolo, espadas, escudos e ferraduras, a tabuleta da bigorna e a casa do ferreiro. Na **Subida do
  Moinho**, a **casa do moleiro**, sacos de farinha, a carroça e a mó. Na **Reta das Bandeiras**, o
  **campo do torneio**: uma fileira de mastros de 11,5 a 13 m com bandeiras compridas a reta inteira,
  a **liça** de 68 m com pano vermelho e dourado, o estafermo, cavaletes de lanças e escudos, o
  **camarote** (tablado, toldo listrado, dois tronos), oito **pavilhões** redondos listrados e
  barracas, fogueiras, carroças. Na **Curva da Coroa**, no fim da reta, a **Coroa do Reino**: coroa
  dourada de quatro arcos com pedras e forro vermelho sobre um pedestal octogonal com os escudos do
  leão (~18 m ao todo, `CROWN_SCALE`), numa praça calçada com braseiros e estandartes.
  As peças são funções estáticas reaproveitadas (toras, toco, cerca, casebre, carroça, tendas,
  mastro, fogueira, torre de vigia, anel, cavaletes, ovelha, espantalho, trigal, trabuco, vagonete,
  cristal); as grandes saem ampliadas pelo referencial (`_at(..., escala)`) para serem lidas de
  dentro do carro. Cada lugar **abre uma clareira** (`_clear`: a faixa da pista de 30 a 40 m antes
  dele até o fundo dele, da barreira para fora, com `track.add_wide_footprint`), senão a linha de
  árvores junto da cerca o esconde. Tudo vai num `RoyalLook.Kit` só (poucos nós) e são sete luzes de
  fogo novas na pista inteira (lenhador, cerco, forja, torneio, Coroa e duas no portão do castelo).
  Custo medido (laptop, câmeras fixas, antes/depois alternados duas vezes): as construções do reino
  (vila, castelo, objetos) foram de 128.688 para 275.748 triângulos e de 44 para 57 nós, num quadro
  que já desenha de 6,5 a 9,6 milhões de primitivas; o tempo de quadro ficou igual na vila (7,2 →
  7,4 ms e 7,8 → 7,8 ms) e na largada (10,1 → 10,0 ms) e caiu onde as clareiras tiraram árvores
  (floresta 13,5 → 9,5 ms, portão 13,0 → 8,1 ms, Reta das Bandeiras 11,4 → 9,1 ms, Coroa 12,2 → 9,2
  ms).
- **Noite**: asfalto molhado refletindo o fogo; janelas do castelo, das casas e das torres todas
  acesas (de dia, só algumas: alfa da cor de vértice no `royal_glow`); braseiros, tochas e lanternas com
  luz (251 luzes no grupo `night_lights`, dosadas pelo `NightLightBalance`).
- **Online**: `NetProtocol.VERSION` = 11 (um cliente antigo não conhece a pista): o servidor precisa
  de deploy junto com a release que a levar. No servidor, o rio e a ponte são gerados (o tabuleiro tem
  colisão e o terreno é cavado); castelo, vila, mina e objetos não (`SERVER_SKIP`).
- **Desempenho** (Ultra, corrida de 10 carros, RTX 5070, uma medição): ~203 fps de média (GPU 5,1 ms),
  ao lado de ~213 fps de Monza na mesma rodada.
- **Teste**: `tests/vale_real_test.gd` (traçado e desnível, o tema, os dados do mundo, o terreno
  cavado e abaixo do asfalto, a ponte com o tabuleiro, vão livre e nada acima do asfalto na volta toda,
  grid e boxes, as construções, as áreas sem árvores, o chão plano sob a vila e o portão, e um carro
  parado na ponte, no túnel e na subida do portão); capturas em `tests/vale_real_shots.gd` (com
  janela, `--offline`).
- Capturas (`tests/vale_real_shots.gd`): além das de antes, há as da vila de perto (`vila_feira`, `vila_casas`, `vila_chafariz`, `vila_poco`, `vila_capela`, `vila_capela_alto`, `vila_fundos`), do castelo (`castelo_portao`, `castelo_burgo`), da guarda do portão (`portao_guarda`) e duas de cada lugar de `RoyalDetails.SITES` (`d_<nome>` de quem chega pela pista e `d_<nome>_alto`), mais `d_torneio_reta`, `d_torneio_lica`, `d_torneio_tendas`, `d_coroa_reta`, `d_trigal_reta` e `d_forja_reta`. O 4º argumento aceita `d_*` (todos os que começam assim). O HUD e o rádio do engenheiro ficam escondidos nas capturas. `tests/vale_real_test.gd` confere também o nó `Royal/Details`.

## Vitrine: balões de personagem, outdoors e murais

`scripts/track/track_showcase.gd` (etapa "vitrine" da geração, nas duas pistas; o servidor pula):

- **Balões de personagem — Psyduck e Hamtaro** (`assets/track/balloons/*.glb`): balões de formato
  especial com ~40 m (modelo de ~27 m em escala 1,5), cesto de vime, maçarico e cabos. Ficam presos
  e bem à vista: em Monza, nas duas retas mais longas (`TrackShowcase.straights`), ~300 m à frente
  de quem entra nela e pouco para o lado de fora, com a base a 34 m (acima das árvores); em Mônaco,
  procurados ao longo da volta onde há céu aberto, por cima dos telhados e de preferência sobre o
  porto. Nos dois casos a visada da pista até o balão não pode passar por prédios nem por
  arquibancadas/boxes (`TrackShowcase.blocked`, filtrando pelos retângulos) e o balão não pode ficar
  alto demais no quadro. Virados para quem vem, sobem e descem e giram poucos graus; materiais toon.
- **Modelagem** (`blender/build_balloons.py`, `blender -b --factory-startup -P blender/build_balloons.py
  [-- --render <pasta>]`): metabolas (o corpo sai liso e "inflado", como um balão), uma família por
  cor, viradas malha. *Psyduck*: cabeça grande, corpo em pera, as mãos segurando a cabeça (braços em
  peça à parte, com vinco no ombro), bico creme chato em duas partes, olhinhos brancos com pupila de
  ponto, três fios de cabelo pretos e pés de pato com dedos. *Hamtaro*: cabeça de chibi com bochechas,
  testa laranja em arco por cima dos olhos com a faixa branca no meio, laterais/nuca/costas laranja e
  cara/barriga creme (a malha é cortada nas bordas antes de pintar, para as manchas saírem limpas),
  orelhas laranja e rosa, olhões pretos com dois brilhos, bochechas rosadas, nariz, boquinha em "w",
  bigodes e bracinhos para cima. Olhos, nariz e cabelos são presos na superfície por raycast.
- **Imagens de `assets/outdoors`** (todas as que estiverem na pasta; recorte central 3:2; importadas
  comprimidas, com mipmaps, até 1024 px), sempre discretas:
  - **dirigíveis**: um painel curvo (segue o casco) na traseira de alguns deles, nas duas pistas;
  - **outdoors**: até 4 placas de 6 × 4 m em dois postes, logo atrás da barreira e acima da tela,
    giradas 40° para quem vem pela reta (só em chão livre: fora de escapes, arquibancadas, boxes e
    prédios);
  - **murais**: no alto de paredes de prédios de Mônaco viradas para a pista (a 50–230 m, vistas da
    pista por cima dos outros prédios) e nas paredes laterais (sem janelas) das casas e nos
    campanários dos vilarejos ao fundo de Monza.

## Tela dividida (multiplayer local)

Dois jogadores no mesmo computador, numa corrida contra bots (ou só os dois), cada um numa metade
da tela: o **jogador 1 em cima** e o **jogador 2 embaixo**. Menu → **Tela dividida**: pista, voltas,
bots (0 a 12), dificuldade, largada (os dois lado a lado: primeira fila, meio ou última fila), DRS,
horário, ambiente e o **controle de cada jogador**. Só offline e só corrida (sem classificatória, sem
a apresentação antes da largada e sem modo espectador).

- **Controles** (`scripts/race/local_input.gd`, um por jogador): teclado **WASD**, teclado **setas**,
  **controle 1** ou **controle 2** — dá para jogar os dois no mesmo teclado, teclado + controle ou
  dois controles. As teclas são fixas (a posição física no teclado, qualquer layout) e a tela do menu
  mostra o resumo de cada esquema:
  - **WASD:** W acelera · S freia e dá ré · A/D direção · F DRS · Espaço boost · Q/E marchas · G
    câmbio · C câmera · V olhar para trás · R voltar à pista · B boxes (duas vezes) · Z limitador · T
    tração;
  - **Setas:** ↑ acelera · ↓ freia e dá ré · ←/→ direção · O DRS · P boost · vírgula/ponto marchas ·
    / câmbio · I câmera · U olhar para trás · J voltar à pista · Backspace boxes (duas vezes) · ;
    limitador · ' tração;
  - **Controle:** RT acelera · LT freia · B ré · analógico esquerdo · A DRS · → do direcional boost ·
    LB/RB marchas · X câmbio · Y câmera · analógico direito ◄ ► pneu (grid e boxes) · R3 olhar para trás · L3 voltar à pista · Back boxes (duas
    vezes) · ← do direcional limitador · ↑/↓ balanço de freio · Start pausa.
  Pneu do pit stop: jogador 1 nas teclas 1/2/3, jogador 2 nas teclas 8/9/0. Esc pausa (para os dois).
  O mapa de ações do jogo é um só e só conhece o primeiro controle, então na tela dividida os dois
  carros ficam com `player_controlled = false` e o `LocalInput` de cada um lê o teclado ou o controle
  direto e escreve no carro antes de cada passo de física (como o servidor faz com os carros da rede).
- **Tela** (`scripts/race/split_screen.gd`, cena `scenes/race/split_race.tscn`; `RaceSettings.race_scene()`
  escolhe entre ela e a da pista): duas metades, cada uma um SubViewport do tamanho exato dos pixels
  dela (as opções de gráficos da janela são copiadas para os dois). A cena da pista inteira fica
  dentro da primeira; a segunda usa o mesmo mundo 3D e só leva a câmera e o HUD do jogador 2. A
  `RaceCamera` da cena segue o jogador 1 e uma cópia dela segue o jogador 2 (cada jogador troca a
  sua câmera e olha para trás; `local_control`). O contorno anime de cada câmera vai para uma camada
  própria (senão sairia dobrado). O HUD de cada metade (velocímetro, classificação, minimapa, voltas,
  bandeiras e os avisos daquele jogador) é desenhado em 67% do tamanho. Com o jogo **pausado** e no
  **fim da corrida** a primeira metade ocupa a tela inteira (pausa, resultado e pódio).
- **Corrida** (`RaceManager.split`, `local_entries`): o segundo carro tem pintura própria (azul-claro),
  retrovisores e display; os dois aparecem como **Jogador 1 / P1** e **Jogador 2 / P2**. A corrida só
  termina quando **os dois** chegam (ou abandonam); penalidades, bandeira amarela, pit stop e
  "devolva a posição" valem para cada um. O **prêmio** vai para o perfil deste computador, pela
  corrida do jogador 1 (como numa corrida solo). Com muitos bots o grid é limitado aos boxes da pista.
- **Limites:** o que na cena segue "a câmera" — grama em volta, plateia, som dos rivais, fumaça dos
  pneus ao longe, a água de Atlantis — segue a do jogador 1; o som é ouvido da câmera dele (o motor do
  jogador 2 toca sem atenuação, para os dois ouvirem); a linha ideal no asfalto é a do jogador 1; e
  o desempenho cai para ~60% dos quadros do modo solo (são duas vistas).
- Teste: `tests/split_screen_test.gd` (as duas metades com o mesmo mundo, os dois jogadores no grid,
  câmera e HUD de cada um, contornos separados, comandos por dispositivo e uma corrida de uma volta
  que só termina quando os dois chegam); capturas em `tests/split_screen_shots.gd` (com janela).

## Multiplayer (servidor dedicado + Turso)

Servidor **autoritativo**: um processo Godot sem janela (`--server`) é dono de tudo que vale —
contas, créditos, roletas, coleção, equipamento (skins) e engenharia, resultados, ranking — e roda
as corridas em rede. O jogo só manda comandos e mostra o que o servidor diz. Transporte: ENet
(RPCs de alto nível do Godot) no autoload `Net` (`scripts/net/net.gd`), o mesmo nó nos dois lados.

**Rodar o servidor**

```
godot --headless --path . -- --server --db-url=libsql://<banco>.turso.io --db-token=<token> --port=7350
```

O banco também vem das variáveis `TURSO_DATABASE_URL` / `TURSO_AUTH_TOKEN` ou de um `server.cfg`
(veja `server.cfg.example`; não versionar o token). Funciona com o Turso na nuvem e com o libSQL
local da VM (`http://db:8080`, sem token). O servidor cria **tabelas próprias** com prefixo `sp_`
(`sp_accounts`, `sp_friends`, `sp_friend_requests`, `sp_matches`, `sp_meta`), sem tocar nas que já
existem no banco. O token do aparelho nunca é guardado, só o SHA-256 dele.

**Rodar o jogo conectado**: o jogo conecta sozinho ao abrir (`127.0.0.1:7350` por padrão); o
endereço muda na aba **SERVIDOR** da tela Multiplayer (fica salvo) ou com `-- --connect=host:porta`.
Para dois jogos no mesmo PC: `-- --account=segundo` (outra conta). `-- --offline` não conecta. Sem
servidor, o jogo segue offline com o perfil local do aparelho (solo, loja e estúdio locais).

**IPv6**: o servidor escuta em IPv4 e IPv6 na mesma porta (ENet com socket duplo). O endereço
aceita `host`, `host:porta`, IPv6 puro (`2001:db8::1`, porta padrão) ou com porta entre colchetes
(`[2001:db8::1]:7350`), e nomes que resolvem para IPv6 (`NetProtocol.parse_address` /
`format_address`). Na VM, a porta UDP precisa estar liberada também para IPv6.

**Aba SERVIDOR** (`multiplayer_panel.gd`, aparece também sem conexão):
- **Endereço** atual (com ping) e **Desconectar**; **servidores salvos com nome** (salvar de novo o
  mesmo endereço renomeia; editar, remover) e as **últimas conexões** (8, só as que entraram de
  fato, com "há 2 h"; salvar com nome, limpar). Ficam no arquivo da conta do aparelho
  (`account.cfg`, seção `[servers]`).
- **Hospedar** (`scripts/net/local_host.gd`, `LocalHost`, filho do `Net`): **ABRIR SERVIDOR** sobe o
  servidor dedicado num processo à parte, o mesmo executável sem janela
  (`--headless -- --server --host-dir=… --host-watch`; fora do jogo exportado, com `--path`).
  Com `--host-dir` o servidor usa um **banco em arquivo** em vez do Turso (`LocalStore`,
  `user://host/server_db.json`; mesmas operações do `AccountStore`, grava no máximo 1 vez por
  segundo, por troca atômica) — quem hospeda não precisa de banco nem de segredo. O jogo entra no
  próprio servidor sozinho (opção) sem trocar o servidor padrão; ao fechar, volta para ele.
- **Controle** por arquivos na pasta do host (`HostControl`, `scripts/server/host_control.gd`):
  `status.json` a cada segundo (no ar há quanto tempo, jogadores e onde estão, salas, contas) e
  `cmd_<n>.json` com **fechar** (grava o banco e sai) e **tirar** um jogador (ele vê o motivo e não
  reconecta sozinho). O jogo grava a hora em `alive` a cada 2 s; se parar por 30 s (jogo fechou ou
  travou), o servidor fecha sozinho. O log do processo aparece na tela (e em `server.log`).
- **Passe para os amigos**: endereços da rede local (IPv4/IPv6) e IPv6 público (forma curta), com
  Copiar; **UPnP** opcional abre a porta UDP no roteador (numa thread) e mostra o IP externo; a
  porta é fechada ao parar. O processo do servidor nunca grava o perfil nem as configurações do
  jogador (`NetProtocol.is_server_process()`).

**Conectado** (`Profile.mode = "remote"`): créditos, coleção e equipamento vêm do servidor; o giro
da loja é feito lá. **O carro do aparelho vale no servidor**: ao conectar, o jogo manda o visual
(pintura, cores, peças, acabamentos) e a engenharia do perfil local, e o servidor usa esse carro
nas corridas; a coleção local também conta para montar o carro no Estúdio enquanto conectado. **Qual carro vale**: o equipamento guarda a hora da última mudança do jogador (`equipped.edited`);
ao conectar, o servidor só troca o do banco pelo do aparelho se o do aparelho for mais novo, e o
jogo guarda no aparelho o equipamento que vale no servidor (`Profile.store_equipped_locally`). Assim
o que se configura online (decalques, skin, cores, peças, engenharia) fica salvo no banco e não é
apagado na próxima conexão pelo carro antigo do aparelho, e o carro offline é o mesmo. Uma resposta
do servidor mais velha que uma mudança ainda a caminho não desfaz a mudança na tela.
**Posse conferida no servidor** (desde 2026-12-10, `NetProtocol.TRUST_CLIENT_CAR = false`): o carro do
aparelho (aparência e saves de carro guardados no aparelho) vale ao conectar e a cada troca, mas o
servidor confere a coleção da conta (`PlayerProfile.apply_requested_equipped`): se a conta tem todos os
itens, o jogador usa o carro como está; o que ela não tem volta ao gratuito. Não existe mais coleção
"do aparelho" nem os selos CONTA/APARELHO: offline vale a coleção da conta guardada na última conexão
(`Net.apply_saved_collection`, que também mostra os créditos dela), as roletas só giram conectado
(`ShopPanel`: "CONECTE AO SERVIDOR PARA GIRAR") e as corridas offline não pagam créditos (o resultado
diz que os créditos só valem conectado); a corrida solo conectada manda o resultado e o servidor
confere (voltas, tempo plausível, dificuldade liberada pelo nível) e paga.

**Regras** (do documento do Pokeru, adaptadas para corridas):
- **Código de amigo** de 6 letras sem 0/O/1/I/L, mostrado como `ABC-234` (maiúsculas, espaços e
  hífen não importam). Até 100 amigos e 50 pedidos pendentes; pedido cruzado vira amizade na hora;
  repetido ou para si mesmo é recusado; recusar/cancelar limpa os dois lados; desfazer é mútuo e
  silencioso; dá para pedir amizade a quem está na mesma sala.
- **Presença**: online / em corrida (nada guardado); aviso quando um amigo entra.
- **Grupo** até 4: só o líder convida amigos online e escolhe a partida (contra bots, fila ou
  Custom); se o líder sai ou sobra um, o grupo se desfaz.
- **Observadores**: na sala (fora da fila), "SÓ ASSISTIR" deixa o jogador fora do grid — não precisa
  marcar pronto, não ocupa lugar (até `NetProtocol.MAX_SPECTATORS` por sala) e, na largada, abre a
  corrida sem carro, no modo espectador travado (câmeras de TV, livre e perseguição; Esc volta ao
  menu). Na lista de salas, as que estão correndo aparecem com "ASSISTIR": dá para entrar no meio da
  corrida só para ver (o servidor manda a largada na hora e os instantâneos dali em diante). Uma sala
  só de observadores não larga.
- **Atualizações da sala** (ajustes do anfitrião, alguém pronto) não tiram ninguém da tela em que
  está (garagem, loja…): a tela da sala só abre sozinha quando o jogador entra numa sala nova, e a
  própria tela da sala se refaz mantendo a rolagem e o foco.
- **Salas**: corrida rápida (fila, larga quando todos marcam pronto), Custom (nome, senha, pista,
  voltas 3/5/10/15, bots e dificuldade, **corredores no grid** 2–14 — jogadores + bots; a sala
  aceita até 10 jogadores —, classificatória (voltas, tempo limite, colisão e se infração anula a
  volta), DRS, colisões no box, volta de aquecimento, guia de linha ideal (`line_guide`: desligada
  pelo anfitrião, a guia não é criada para nenhum jogador da sala, no torneio inteiro, e a tecla
  dela não faz nada; o HUD avisa "SEM LINHA IDEAL" no grid), horário, ambiente; o anfitrião
  larga), contra bots (do grupo). Quem está na sala Custom convida amigos online, e o convidado
  entra mesmo com senha.
- **Sala de espera**: quando o jogador está numa sala, o painel do multiplayer ocupa a tela quase
  toda (`MenuUI.set_wide`; o logo e o contador de créditos saem e o painel vai até o topo) em duas colunas: à esquerda a corrida (modo, carrossel de
  pistas, lista do torneio e ajustes da prova), à direita os **cards dos jogadores** numa grade de
  duas colunas (`scripts/ui/player_card.gd`), a classificatória e a senha. As ações (pronto, só
  assistir, largar, sair) ficam num rodapé fixo, fora da rolagem.
- **Card de jogador**: o banner de fundo, o ícone numa moldura com a cor da raridade, nome, título,
  nível, comportamento, vitórias e o estado na sala (pronto, anfitrião, observador). Ícones e
  banners são itens das roletas (tipos `icon` e `banner` do `ShopCatalog`, 16 ícones e 13 banners,
  mais o capacete e a grade neon que vêm com a conta); a arte vem das sprite sheets
  `perfil_icones` e `perfil_banners` (`scripts/ui/card_art.gd`; os banners que "se mexem" passeiam
  devagar pela largura da imagem). O jogador escolhe
  os seus na aba CARD do menu de perfil; ficam em `equipped.card_icon` /
  `card_banner` do perfil e chegam aos outros pela sala (`_room_payload`) e pelo perfil de amigo.
- **Torneio** (`scripts/net/tournament.gd`): na sala Custom o anfitrião troca o modo para TORNEIO e
  monta a lista de 2 a 8 pistas (o carrossel escolhe, "ADICIONAR" põe na lista, ✕ tira; repetir
  pista pode). As pistas são corridas em sequência com os mesmos pilotos e os **mesmos bots**
  (nome, sigla e nível guardados na primeira corrida). Quando a corrida acaba para todos, o servidor
  soma os pontos (25 18 15 12 10 8 6 4 2 1, +1 pela volta mais rápida; quem abandona ou é
  desclassificado não pontua; desempate por vitórias e melhor resultado) e manda o placar para
  todos da sala (mensagem `tournament`). O fim de cada corrida é **uma tela só**
  (`scripts/ui/tournament_screen.gd`, por cima da corrida ou do menu; antes eram três seguidas:
  pódio, resultado e placar). Quem termina já a vê, com três abas: **RESULTADO DA CORRIDA** (o
  grid no estilo do placar, ao vivo: tempo, melhor volta e os pontos que a posição vale; quem
  ainda corre aparece "em pista"), **PLACAR DO TORNEIO** e **DETALHES** (a tabela completa, as
  penalidades e o prêmio da corrida, com a roleta do vencedor). Os botões são os de todas as telas
  antigas — **PRÓXIMA CORRIDA** (desligado, com o aviso "Aguardando os outros jogadores
  terminarem a corrida…", até o placar chegar), **Pódio**, **Assistir** e **Continuar
  dirigindo** — mais um **"sair do torneio"** pequeno e vermelho no canto, que pede confirmação
  e sai da sala; não há mais "voltar". Com a tela aberta os motores ficam a 10%. Quando todos
  terminam o placar chega, a aba dele abre (a tela volta sozinha se estava escondida) e mostra
  as linhas na ordem de antes, os pontos
  ganhos ao lado, os totais subindo em contagem e as linhas trocando de lugar até a ordem nova. A
  próxima pista larga sozinha depois do intervalo (24 s), ou antes, se todos os pilotos pedirem
  (`tour_ready`). No fim, o resultado final com o campeão; os três primeiros jogadores ganham
  créditos (400/250/150 por pista) e a sala volta para o lobby. Durante o torneio a sala fica
  fechada para novos pilotos (dá para entrar como observador).
  - **Horário, ambiente e clima por pista:** cada linha da lista do torneio tem os três, escolhidos
    pelo anfitrião (`room_settings` com `tournament_mood: {index, time_of_day, biome, weather}`; a
    lista inteira fica em `settings.tournament_moods`). O servidor valida (`Tournament.clean_mood`:
    faixa de cada valor, pista sem chuva volta ao clima padrão) e todos na sala veem. Mensagem ou
    sala antiga sem esses campos usa o padrão (dia, ambiente da pista, clima padrão). O clima de
    cada corrida é sorteado uma vez (`Tournament.rain_at`) e não muda se a corrida recomeçar; o
    placar entre as corridas mostra como será a próxima pista (`next_mood`) e avisa se vai chover.
  - **Pneus limitados:** veja "Pneus limitados no torneio"; o placar tem a coluna PNEUS QUE RESTAM
    (`rows[].tyres`) e a sala mostra o saldo do jogador (`tour.tyres`).
  - **Protocolo 14** (`NetProtocol.VERSION`): clima, moods por pista, pneu escolhido no grid
    (`race_cmd` `start_compound`) e estoque de pneus. O servidor precisa ser atualizado junto com
    o cliente.
  - **Protocolo 15**: chuva que começa e para durante a corrida (o clima de agora vem no estado
    da prova, `wx`). O servidor precisa ser atualizado junto com o cliente.
- **Comportamento** (`scripts/net/behavior.gd`): pontuação de 0 a 100 por conta (começa em 80; fica
  em `counters.behavior`, só o servidor escreve). Cada colisão em que o jogador é o culpado
  (penalidade COLISÃO do diretor de prova) tira 6 se a vítima é outro jogador ou 2 se é um bot, e
  mais 4 quando a batida arranca uma peça de outro jogador (até 30 por corrida); corrida online
  completada sem causar colisão devolve 4. A pontuação **decide o grid**: sem classificatória, os
  jogadores largam por faixa (Exemplar 90+, Limpo 70+, Regular 50+, Agressivo 30+, Perigoso), as
  melhores na frente e sorteio dentro da faixa; com classificatória, comportamento abaixo de
  50 / 35 / 20 perde 1 / 2 / 3 posições no grid (com aviso). Aparece no card, no perfil e no
  resultado da corrida ("COMPORTAMENTO 80 → 84").
- **Ranking**: Geral, Vitórias, Ganhos, Volta mais rápida; Geral = soma de round(valor ÷ líder ×
  1000) por aba; só valores > 0; empates por nome e id dividem a posição (1, 2, 2, 4); 50 linhas e
  a sua; cache de 15 s (um recorde novo em qualquer pista derruba o cache); sem temporadas. A
  **Volta mais rápida tem uma lista por pista** (um seletor de pista na aba; `Ranking.lap_tab`:
  `best_lap` é Monza e `lap_<pista>` as outras); no Geral vale a de Monza.
- **Recordes por pista:** a melhor volta da conta em cada pista (`Ranking.records`: Monza em
  `best_lap`, as outras em `best_lap_<pista>` nos contadores) aparece no perfil (seção RECORDES
  POR PISTA, com todas as pistas), no carrossel de escolha da pista ("seu recorde 1:32.917") e na
  lista daquela pista no ranking. Antes só o recorde de Monza aparecia, como "Melhor volta". O
  histórico de corridas diz a pista de cada uma.
- **Perfil** (só amigos e o dono): nome (até 16, vazio = Jogador), código, nível, título (validado
  pelas conquistas e pelos títulos-item da coleção), últimas 5 corridas, 25 conquistas, "como você
  pilota" (6 traços das últimas 10 corridas, 0,5 sem histórico). Ganhos totais só o dono vê.
- **Conquistas pagam** (uma vez, `counters.ach_paid`): 300 / 800 / 2.000 / 5.000 / 12.000 créditos
  pelo grau; Interceptor (300 posições ganhas online) dá também a **Sirene**. Contas antigas
  recebem as já feitas ao entrar (aviso "Recompensas de conquistas"). Conquistas difíceis novas,
  com **títulos especiais**: **Midnight** (100 vitórias online à noite), **Winged Death** (1.000
  batidas fortes causadas em outros jogadores: a culpa da colisão, `_penalize` "COLISÃO", junto de
  uma peça arrancada da vítima em até 2 s, `RaceManager.note_crash`) e **Nightmare** (vencer
  ultrapassando o líder humano na reta final da última volta; `RaceTrack.final_straight_s`).
- **Títulos especiais** (`scripts/ui/title_label.gd`, `TitleLabel`): fonte própria
  (`assets/fonts/neon/`) e animação — Midnight (Monoton, pulso azul), Winged Death (Rye, vermelho
  com tremor), Nightmare (Bungee, glitch roxo), Tempestade (clarão percorrendo as letras), Fantasma
  (some e volta) e Soberano do Céu (dourado com brilho deslizando). Aparecem na sala, no perfil,
  na lista de amigos e nos cartões da Galeria; os comuns ficam na cor do grau.
- **Missões diárias** (`scripts/server/missions.gd`, aba MISSÕES): três por dia, iguais para todos,
  sorteadas pela data (Brasília) entre 10 tipos (corridas, pódio, vitória, voltas, corrida limpa,
  volta mais rápida, pista do dia, corrida à noite, ganhar 4 posições, corridas online), de 300 a
  1.000 créditos cada, pagos na hora. Completar as 21 da semana (segunda a domingo) dá 3.000
  créditos e um exclusivo. Contam as corridas validadas pelo servidor (online e solo conectado); o
  estado fica em `counters.missions`, sem tabela nova, e vira o dia sem job (comparação preguiçosa).
- **Roleta do vencedor** (online, 1º lugar sem desclassificação): o servidor guarda o giro
  (`counters.race_spins`) e sorteia em `race_spin` — 5% exclusivo (2.000 créditos se já tiver
  todos), 50% 500 créditos, 30% 1.000 créditos, 15% um ticket (`ShopCatalog.WINNER_WHEEL`). A roda
  (`scripts/ui/prize_wheel.gd`) tem as fatias do tamanho das chances e para na sorteada; quem fechar
  a tela final sem girar gira depois na aba MISSÕES. Visual: holofote e raios girando atrás, fatias em
  degradê com filetes dourados, aro dourado com lâmpadas (correm enquanto gira, piscam quando para),
  pinos na borda que o ponteiro vai batendo (ele balança e faz o tique), miolo com o troféu, a fatia
  do exclusivo brilhando, a ganhadora pulsando e a legenda das chances embaixo enquanto gira; quando
  para, a roda sobe e diminui para o prêmio caber embaixo.
- **Nível** = 1 + ⌊√(xp ÷ 40)⌋, xp dos contadores (volta 3, corrida 10, pódio 15, vitória 25).
  Bots liberados por nível: fácil 1, médio 3, difícil 6, mista 3.

**Corrida em rede**: a cena de Monza roda no servidor dentro de um `SubViewport` com mundo 3D
próprio (cada sala tem a sua física) e só o que tem colisão (sem árvores, folhas, público…). O
`RaceManager` em modo `SERVER` monta o grid (humanos na frente por faixa de comportamento, bots completando
até 10 se a sala usa bots; carros com o visual e a engenharia das contas) e aplica todas as regras
(penalidades, pit, bandeira amarela, safety car). O cliente manda os comandos a cada passo de
física (pedais, direção e contadores das ações de toque, que não se perdem); recebe instantâneos
de todos os carros 30×/s (`NetSnapshot`, 64 bytes por carro; o servidor desconta o intervalo em
vez de zerar, sem deriva) e o estado da prova 5×/s; desenha os carros um pouco no passado (a
**folga de interpolação**), interpolando (`NetRaceClient`; os carros do cliente são marionetes
cinemáticas, `F1Car.set_puppet`). A folga é **adaptativa**: para cada instantâneo o cliente mede o
quanto ele chegou atrasado em relação ao mais rápido dos últimos ~3 s e usa um intervalo entre
instantâneos + o percentil 95 desses atrasos + 10 ms (entre 40 e 250 ms; começa em 150 ms), subindo
rápido quando a rede piora e descendo devagar. Numa rede estável fica em ~55 ms (era 150 fixa);
com 60 ms de variação, ~100 ms, faltando instantâneo em menos de 1% dos passos
(`tests/interp_test.gd`, `-- --net-jitter=ms` simula variação). **Conexão**: o ENet tolera 15 a
30 s sem resposta (`NetProtocol.PEER_TIMEOUT_*`; o padrão de ~5 s derrubava quem engasgava
gerando a pista ao carregar a corrida). O relógio do servidor no cliente é o maior "tempo do
instantâneo − hora local" dos últimos 15 instantâneos: sobe na hora e desce aos poucos (~0,5 s),
então um passo atrasado no servidor (o tempo da simulação fica para trás) não deixa o cliente
adiante dos instantâneos. Sem instantâneo novo, a última posição é esticada pela velocidade (até
0,25 s) e, quando eles voltam, o carro vai até a posição interpolada em 8 passos, sem salto.

**Predição no cliente** (`NetPrediction`, só o carro do próprio jogador): o carro roda a física no
aparelho com o comando aplicado na hora — sem a ida e volta ao servidor nem o atraso de
interpolação no controle (com 120 ms de ida e volta, o carro respondia em ~370 ms; com predição,
em ~50 ms, o mesmo de jogar sem rede). O servidor aplica os comandos **um por passo, em ordem**
(fila curta contra o jitter; repete o último se faltar, descarta os mais velhos se acumular) e
manda no fim do instantâneo de cada jogador o **ack** (u32: último comando aplicado + quantas
vezes ele foi repetido desde que chegou, zerando a cada comando novo; clientes antigos ignoram).
Na 0.8.1 a repetição adiantava a numeração de vez: depois de um engasgo do jogo (carregando a
pista, na largada, ao recomeçar) o ack passava à frente do jogo e a limpeza do histórico da
predição entrava em loop infinito — o jogo congelava na largada. O histórico agora é descartado
pela ordem das sequências, sem contador (`tests/prediction_test.gd` congela o jogo 1,5 s no meio
da corrida). Na 0.8.2, ao recomeçar, o carro voltava aos saltos para onde estava: na sala nova
o servidor deixava os carros dos jogadores soltos enquanto esperava todos carregarem e repetia o
último comando da corrida anterior (quem vota costuma estar acelerando) — o carro saía andando
sozinho, a predição saltava atrás dele e a largada o devolvia ao grid. Agora os humanos ficam
travados no grid desde que a corrida nova é montada até o semáforo, e a numeração dos comandos é
contínua entre corridas (fica no `Net`; o servidor recomeça a fila se ela voltar muito para trás,
p. ex. jogo reiniciado) — `tests/restart_jump_test.gd`. O cliente guarda o estado previsto depois
de cada comando e,
quando o instantâneo chega, compara com o estado do servidor para o mesmo comando
(**reconciliação**): erro pequeno (< 5 cm, 0,3 m/s, 1°) é ignorado; médio corrige a velocidade na
hora e a posição/rotação aos poucos (25% por passo), corrigindo junto o histórico posterior;
grande (> 4 m: batida, carro levado aos boxes ou de volta à pista) salta para o estado do
servidor. Largada/parada, dano, pneus, rodas quebradas e bateria vêm sempre do servidor; o dano das
batidas também (os contatos locais não viram dano). Servidor antigo (sem ack), depois da
bandeirada ou abandono: o carro volta a seguir o servidor como os outros. Para testar com atraso:
`-- --net-lag=120` (ida e volta simulada) e `-- --no-prediction` (comparar com o modo antigo).

**Batidas fantasmas e trancos (protocolo 8)**. O carro previsto fica à frente do servidor (os
comandos dele ainda vão chegar lá) e os outros eram desenhados no passado (atraso + folga): juntos,
100–200 ms, 8–16 m a 300 km/h. O carro daqui colidia com esse "fantasma" (às vezes ficava preso nele
enquanto o servidor seguia: "travo, volto e bato") e, no servidor, quem passava "perto" batia de
verdade no carro que estava bem mais à frente. Agora:
- **Os outros no instante do meu carro** (`NetRaceClient._update_lead`): a pose interpolada é
  esticada pela velocidade e pelo giro até o instante em que o servidor aplica o comando atual do
  jogador (o instante mostrado anda um passo do servidor por passo e o esticar acompanha o relógio
  da interpolação na hora — um ajuste nele cancela o outro; só a velocidade e o giro usados para
  esticar são suavizados, sem quina no começo de uma freada). `-- --no-lead` desliga.
- **Colisão entre carros é do servidor**: aqui o carro previsto não colide com os outros em
  movimento nem com os destroços (simulados à parte em cada máquina); com um carro parado (batido,
  rodado, no grid) colide também, porque a posição dele é a de verdade.
- **Comandos com redundância**: cada pacote leva os 4 anteriores (`NetProtocol.INPUT_REDUNDANCY`);
  o que se perdeu ou chegou fora de ordem entra pelo seguinte (antes o servidor repetia o último).
- **Ritmo**: o servidor manda no instantâneo a folga dos comandos (percentil 5 da janela de 1 s) e
  o cliente roda 1 ou 2 passos de física por segundo a mais ou a menos para mantê-la entre 2 e 4
  (`physics_ticks_per_second` e `time_scale` juntos: o passo tem a duração do do servidor). Segurar
  ou pular um passo no servidor movia o carro um passo inteiro (~0,7 m a 300 km/h) — agora só fora
  dessa faixa.
- O salto da correção grande mantém a altura do carro acima do piso (adiantado em linha reta numa
  chicane, podia ficar dentro do chão).

Medido com `tests/net_frame_probe.gd` (Monza, 10 carros, bot pilotando o carro do jogador; antes →
depois): com 60 ms de ida e volta e 20 ms de variação, o outro carro perto aparecia a 9,0 m
(mediana; p95 26 m) de onde estava no servidor → 0,6 m (p95 1,8 m); colisões só no cliente 79 → 0;
batidas do jogador no servidor 20 → 0; comandos repetidos 1.270/min → 1; correções 272 → 68 (erro
máx. 8,8 → 0,07 m); saltos visuais do meu carro 271 → 0. Com 90/45 ms: 28 → 0 batidas, 300 → 0
colisões fantasmas, 2.409 → ~10 repetidos. A sonda mede também os saltos visuais dos outros carros
(passo × passo anterior: 25 antes, 4–22 depois).

**Servidor sem travar as salas**: a thread principal do servidor roda a física, os bots e a rede
de todas as salas a 120 Hz, então nada pode prendê-la por muito tempo.
- **Pistas geradas uma vez**: na subida, `RaceTrack.prewarm_server` gera a versão de servidor de
  cada pista (só colisão, sem o visual de `SERVER_SKIP`; ~10 a 15 s, em etapas) e guarda uma cópia
  dos nós e os dados calculados. Cada sala só copia os nós (`duplicate`, ~50 ms; os shapes de colisão
  são compartilhados e cada sala monta os próprios corpos no seu mundo de física) e monta luzes de
  largada novas. Os shapes criados direto no corpo (`create_shape_owner`: barreiras e muros do
  corte de Suzuka) não vão no `duplicate` e são recriados na cópia (sem isso, na 0.8.0, os muros não
  tinham colisão no servidor). Uma sala que larga antes de a pista ficar pronta espera por ela. O log mostra
  `RaceTrack: ... copiados do cache` em vez de `gerados em`.
- **Carros do servidor**: nascem sem som, efeitos, piloto animado e retrovisores, e o dano não copia
  as malhas (a zona de cada peça sai da caixa da malha; o amassado é coisa dos clientes). O grid entra
  **um carro por quadro**, cada um já no seu lugar. Antes, uma largada prendia a thread uns 5 s (pista
  ~3,5 s + carros ~1,3 s) e as outras salas congelavam e depois davam um salto.
- **Medidor** (`ServerStats`): a cada minuto o log mostra quantos passos de física passaram de 8,3 ms,
  o pior passo e quantas salas estavam correndo. Avisos e penalidades chegam só para o piloto envolvido; cada batida
(ponto, direção, força e a resistência de todas as peças) e as peças arrancadas vão para todos:
o carro amassa no lugar certo em todas as telas e o diagrama/"DANO %" do HUD mostra o dano
calculado no servidor (`CarDamage.hit_applied` → evento `hit` → `CarDamage.remote_hit`). Esc abre o menu sem parar o jogo (os pedais soltam). **Votações** (protocolo
5: `{"cmd": "vote", "kind": "pause" | "resume" | "restart", "yes": bool}`): no menu (Esc)
qualquer jogador abre uma; a faixa no HUD mostra o tipo, os votos e o tempo, e os outros aceitam
com **Y / Touchpad** sem abrir o menu. Uma votação por vez, aberta 30 s; passa com a maioria dos
humanos ainda na corrida (2 de 2, 2 de 3, 3 de 4…; sozinho, 1).
  - **Pausar:** o servidor congela a física e a cena da corrida (relógio parado para todos, painel
    "PAUSADO" no HUD). Volta por outra votação (**Voltar**, com contagem de 3 s) ou sozinha depois
    de 3 min.
  - **Recomeçar:** a corrida é descartada sem resultado nem prêmio e o servidor larga outra com a
    mesma sala (os clientes recarregam o grid).

**Modo espectador** (`scripts/camera/spectator.gd`, F6 ou o botão na pausa; online, depois de
terminar ou abandonar; solo, a qualquer momento, com o piloto automático — um bot difícil, que faz
o pit obrigatório — dirigindo o seu carro até sair): o HUD do carro some e uma faixa embaixo mostra
a câmera e as teclas.
  - **Câmeras fixas** de TV geradas pela pista: uma na largada, alta, olhando o grid, e gruas
    altas logo atrás da barreira das curvas mais fechadas (no máximo 9, afastadas entre si). Em
    Mônaco ficam fora dos prédios e só onde enxergam o ápice e os trechos antes e depois dele por
    cima dos prédios e arquibancadas. Cada uma sabe que trecho da pista enxerga: segue o carro
    escolhido ali com zoom de TV (o carro fica do mesmo tamanho), um outro carro que esteja
    passando, ou mostra a curva vazia.
  - **TV automática:** corta para a câmera que enxerga o carro, a mais perto dele; nenhuma
    enxerga → helicóptero, alto e atrás do carro.
  - **Câmera livre:** WASD/setas, Q/E desce/sobe, Shift rápido, botão direito do mouse olha
    (controle: analógicos, LB/RB desce/sobe).
  - **Perseguição** de qualquer carro (a câmera normal da corrida).
  - Teclas: 1–9 câmera fixa · 0 TV automática · F livre · C perseguição · ← → carro · F6 sai. No
    controle: D-pad ← → carro, ↑ alterna TV/perseguição/livre, Y próxima câmera fixa, B sai. Fim: quando todos os
humanos terminam/abandonam (ou 150 s depois do primeiro); quem sai vira abandono. Depois que os
três primeiros recebem a bandeirada (`podium_done` no estado da corrida), quem ainda corre vê o
aviso "PODE SAIR DA CORRIDA" (e uma nota no menu de pausa): sair a partir daí conta como chegada
com as voltas que tinha (`RaceManager.leave_after_podium`: créditos inteiros, sem a metade do
abandono; sem o pit stop obrigatório continua desclassificado) e o carro sai da pista. O servidor paga e
registra o resultado de cada um e a sala volta ao lobby.

Arquivos: `scripts/net/` (`net.gd`, `net_protocol.gd`, `progression.gd`, `ranking.gd`,
`net_snapshot.gd`, `net_race_client.gd`), `scripts/server/` (`game_server.gd`, `race_session.gd`,
`account_store.gd`, `turso_db.gd`), `scripts/menu/multiplayer_panel.gd`.

## Testes

```
godot --headless --path . -s res://tests/drive_test.gd      # física: cargas, 0-100, frenagem, curva, sub/sobreesterço
godot --headless --path . -s res://tests/gearbox_test.gd    # câmbio: neutro e ré no acelerador (manual), ré na tecla S (automático)
godot --path . -s res://tests/capture.gd -- <pasta>          # screenshots automáticos
godot --path . -s res://tests/capture_slide.gd -- <pasta>    # screenshots de derrapagem
godot --path . -s res://tests/capture_cameras.gd -- <pasta>  # screenshots das câmeras
godot --headless --path . -s res://tests/ik_test.gd         # IK: erro mão→manopla com o volante girando
godot --path . -s res://tests/capture_ik.gd -- <pasta>       # screenshots dos braços no volante
godot --headless --path . -s res://tests/track_test.gd      # Monza: comprimento, pisos, terreno, largada, zebra, brita, barreira
godot --path . -s res://tests/capture_track.gd -- <pasta>    # screenshots do circuito + medição de FPS
godot --headless --path . -s res://tests/audio_test.gd      # mixer de som: camadas do motor, pneus, pisos, batida
godot --path . -s res://tests/record_audio.gd -- <pasta>     # grava o som de uma largada (WAV + rpm em CSV)
godot --headless --path . -s res://tests/damage_test.gd     # dano: dirigir sem dano, raspada, batidas, destroços, reparo
godot --headless --path . -s res://tests/signal_repair_test.gd -- --offline  # seta dos retrovisores volta a acender depois do reparo (pit stop, queda na Sky Aerobase)
godot --path . -s res://tests/capture_pilot_look.gd -- <pasta> --offline  # aparência do piloto: formatos de capacete, desenhos, poses em pé e o piloto sentado com enfeite
godot --path . -s res://tests/capture_style.gd -- <pasta> [pista] --offline  # estilo visual: a mesma cena em anime, realista e anime de novo (confere a troca dos shaders e a volta)
godot --headless --path . -s res://tests/podium_test.gd -- --offline  # pódio: as cópias dos três primeiros com as quatro rodas no lugar
godot --headless --path . -s res://tests/pit_collisions_test.gd -- --offline  # colisões no box: ligadas colidem; desligadas jogador e bot se atravessam nos boxes
godot --headless --path . -s res://tests/leave_after_podium_test.gd -- --offline  # online: aviso quando os 3 primeiros chegam; sair depois conta como chegada (créditos inteiros)
godot --path . -s res://tests/capture_crash.gd -- <pasta>    # screenshots de uma batida
godot --path . -s res://tests/capture_moods.gd -- <pasta>    # todos os horários × ambientes
godot --path . -s res://tests/style_shots.gd -- <pasta> <pista> [horário] [quantas] --offline  # revisão de estilo: as mesmas vistas em qualquer pista, cada uma também com a máscara do contorno anime (magenta = sem linha)
godot --headless --path . -s res://tests/style_inventory.gd -- <pista> --offline  # revisão de estilo: materiais da pista com o modo de luz, marcando os que levam contorno
godot --path . -s res://tests/capture_boost.gd -- <pasta>    # boost, marcas de pneu, sombra, fantasia
godot --path . -s res://tests/capture_trails.gd -- <pasta> [efeito ...]   # rastros de partículas: perseguição, lado, parado e à noite
godot --path . -s res://tests/capture_extra_fx.gd -- <pasta> [efeito ...] --offline   # efeitos extras (fogo de escapamento, raios): troca de marcha e limite da marcha, duas cores, de dia e à noite, vitrine
godot --headless --path . -s res://tests/split_screen_test.gd -- [pista] --offline  # tela dividida: duas metades com o mesmo mundo, dois jogadores locais, câmera e HUD de cada um, comandos por dispositivo (teclado e controle 2) e a corrida só termina quando os dois chegam
godot --path . -s res://tests/split_screen_shots.gd -- <pasta> [pista] [horário] --offline  # screenshots da tela dividida (grid, corrida, câmera do piloto no jogador 2 e pausa)
godot --headless --path . -s res://tests/race_test.gd -- 3 9 3  # corrida de 3 voltas, 9 bots, dificuldade mista (+ monaco, suzuka, las_vegas, sky_aerobase ou atlantis_abyss no fim = nessa pista)
godot --headless --path . -s res://tests/sky_aerobase_test.gd # Sky Aerobase: traçado, bordas abertas com escape e vazio embaixo, cenário, quedas (jogador, bot, treino) voltando pelo box
godot --path . -s res://tests/sky_aerobase_shots.gd -- <pasta> [horário] [prefixo]  # screenshots da Sky Aerobase (curvas, túnel, borda do abismo, motores, base aérea)
godot --headless --path . -s res://tests/atlantis_abyss_test.gd # Atlantis Abyss: traçado abaixo/acima da água, Chicane do Tridente, barreiras em toda a volta, tubo cobrindo a pista submersa, cânion, montanhas, cenário, linha d'água (névoa) e carro parado nas rampas; piso hexagonal com setas de luz e painéis BOOST, halos das lanternas, colossos junto do tubo, bichos passando por cima do tubo, tubarões-baleia e cardumes em redemoinho
godot --path . -s res://tests/atlantis_models_gallery.gd -- <pasta> [só,estas] --offline  # galeria da Atlantis Abyss: cada peça do fundo do mar sozinha, de perto, num leito plano longe da pista (bichos, polvo, peixes, peixes-voadores, águas-vivas, estátuas, os 22 tipos de coral e de vida presa, naufrágio, praça, templo redondo, fonte, estátuas no pedestal, tombada e enterradas, arco de pedra, pináculos, ânforas, âncora, baú, poça de vida, vulcão e chaminé, colunas, lanterna, torre, prédio e aqueduto)
godot --path . -s res://tests/atlantis_abyss_shots.gd -- <pasta> [horário] [prefixo] [só,estes]  # screenshots da Atlantis Abyss (tubo, cânion com pontes e fachadas, túnel de cristal, aqueduto, montanhas, cachoeiras largas e aquedutos sobre a pista, abismo, as duas chicanes e o tridente gigante, espelho d'água, vulcões, recifes, kelp, relíquias, cardumes, águas-vivas, bichos e baleias de perto, barcos); os colossos de dentro e de fora do tubo, um bicho por cima do tubo, o tubarão-baleia, o redemoinho, as setas de luz e um painel BOOST
godot --headless --path . -s res://tests/vale_real_test.gd # Circuito Vale Real: traçado, tema de pedra, rio/lago cavados no terreno, Ponte da Cascata com tabuleiro, túnel, vão livre, grid, boxes, construções e áreas sem árvores
godot --path . -s res://tests/vale_real_shots.gd -- <pasta> [horário] [prefixo] [só,estes] --offline  # screenshots do Circuito Vale Real (os sete setores do conceito e cada peça de perto)
godot --headless --path . -s res://tests/rainbow_raceway_test.gd # Rainbow Raceway: traçado com a espiral por baixo da Reta do Mirante, barreiras em toda a volta, vão livre, arcos e enfeites altos, nuvens da ponte, ilhas longe da plataforma, pelúcias atrás das barreiras, noite e carro parado em cima e embaixo da ponte; jardins colados na plataforma, os cinco modelos de pelúcia, o arco de pelúcia com os ursões e o letreiro em letras 3D
godot --path . -s res://tests/rainbow_raceway_shots.gd -- <pasta> [horário] [prefixo] [só,estes] --offline  # screenshots da Rainbow Raceway (Arco do Coração, túnel, espiral e torre, ponte, castelo, ilhas, ursinhos, mirante, presentes, vistas do alto)
godot --path . -s res://tests/rainbow_models_gallery.gd -- <pasta> [só,estas] --offline  # galeria da Rainbow Raceway: cada modelo de pelúcia de perto (três cores e emblemas por modelo), sem gerar a pista
godot --headless --path . -s res://tests/monaco_test.gd     # Mônaco: traçado, desnível, pisos, túnel coberto, cidade, porto, carro na rampa
godot --path . -s res://tests/monaco_shots.gd -- <pasta> [horário] [ambiente] [prefixo]  # screenshots de Mônaco (+ calçadas, navios, balões, dirigíveis e o céu visto da pista)
godot --headless --path . -s res://tests/suzuka_test.gd     # Suzuka: traçado, desnível, cruzamento (folga, projeção nos dois níveis), nada acima do asfalto, terreno, carro na ponte e embaixo dela
godot --path . -s res://tests/suzuka_shots.gd -- <pasta> [horário] [ambiente] [prefixo] [tomadas...]  # screenshots de Suzuka (ponte, corte, roda-gigante, curvas)
godot --headless --path . -s res://tests/track_bot_probe.gd -- suzuka 2 2 0 - 2700-2900  # bot sozinho: onde perde velocidade, sai da linha ou bate (trecho com registro detalhado)
godot --path . -s res://tests/capture_decals.gd -- <pasta>   # decalques no carro, SVG do jogador (pasta de teste) e a aba do Estúdio
godot --path . -s res://tests/capture_race.gd -- <pasta>     # menu, grid, HUD da corrida, boxes, mecânicos
godot --path . -s res://tests/capture_loading.gd -- <pasta>  # tela de carregamento (circuito e grid)
godot --path . -s res://tests/capture_ui.gd -- <pasta>       # HUD em cada paleta + garagem
godot --headless --path . -s res://tests/settings_test.gd   # configurações: salvar, remapear, gráficos, áudio, músicas
godot --headless --path . -s res://tests/race_menu_test.gd    # Tab só no treino, horário/ambiente da corrida, música menu x pista
godot --headless --path . -s res://tests/race_control_test.gd # bandeira amarela, safety car, ida ao box, penalidades
godot --headless --path . -s res://tests/last_lap_yellow_test.gd # amarela de 10 s só na última volta
godot --path . -s res://tests/capture_yellow.gd -- <pasta>   # instrução da amarela, safety car
godot --headless --path . -s res://tests/safety_car_test.gd # modelo do safety car: todo slot tem material, rodas no lugar
godot --path . -s res://tests/capture_safety_car.gd -- <pasta> [pista] [day|sunset|night]   # safety car de vários ângulos, nas duas fases do pisca
godot --headless --path . -s res://tests/ui_nav_test.gd     # menus pelo controle: foco, D-pad, A/B, LB/RB
godot --headless --path . -s res://tests/economy_test.gd    # economia: chances, sorteio, giro, repetidas, loja, estúdio, partículas, faíscas de frenagem, tickets, exclusivos, Sirene
godot --headless --path . -s res://tests/missions_test.gd   # missões diárias e da semana, conquistas pagas, títulos especiais e roleta do vencedor (sem rede)
godot --path . -s res://tests/capture_menu.gd -- <pasta>     # menu principal: início, jogar solo, estúdio, galeria, loja, giro
godot --headless --path . -s res://tests/track_carousel_test.gd # carrossel de pistas e abas Reais/Fantasia, peças por categoria na Galeria, Roleta Dragão
godot --path . -s res://tests/capture_cards.gd -- <pasta>    # capturas: carrossel, silhuetas e partículas no Estúdio/Galeria, giro da Dragão
godot --path . -s res://tests/part_silhouette_probe.gd -- <pasta> # folha com a silhueta de todas as peças
godot --path . -s res://tests/capture_parts.gd -- <pasta> [lugares] --offline # cada variante de cada peça no carro, conjuntos de peças e as câmeras de bordo com cada halo/retrovisor
godot --path . -s res://tests/capture_body_kits.gd -- <pasta> --offline # a aba Body kits da Galeria (kit selecionado, kit que falta) e a garagem com a interface recolhida
godot --path . -s res://tests/capture_room_stage.gd -- <pasta> --offline # a sala do multiplayer em vitrine (2, 4 e 7 pilotos de mentira) e os ajustes da sala
godot --path . -s res://tests/capture_settings.gd -- <pasta> # menu de configurações + monitor de desempenho
godot --headless --path . -s res://tests/compile_check.gd   # carrega todos os scripts (erros de compilação)
godot --headless --path . -s res://tests/ccd_probe.gd       # carro não "para do nada" em zebra/raspão a 320 km/h e não atravessa muros
godot --headless --path . -s res://tests/highspeed_probe.gd # pneus em alta velocidade: carga, aderência, boost, toque de direção, batente
godot --headless --path . -s res://tests/engineer_test.gd   # engenheiro no rádio: falas de início/fim/colisão sempre e alternadas, intervalo de 10 a 30 s, fila, configurações e uma corrida
godot --headless --path . -s res://tests/tournament_test.gd # torneio (pontos, placar entre corridas, intervalo, horário/ambiente/clima por pista, pneus limitados), comportamento (variação e grid) e card de jogador; abre o próprio servidor
godot --headless --path . -s res://tests/rain_change_test.gd -- --offline  # chuva que começa aos 17% e para aos 55% de uma corrida de 6 voltas: avisos, pista molhando e secando aos poucos, bots indo buscar o pneu de chuva e voltando ao de seco, estado para os clientes
godot --headless --path . -s res://tests/online_rain_test.gd -- --offline  # o mesmo num servidor hospedado com um cliente de verdade: a chuva chega e vai embora no cliente pelo estado da prova
godot --headless --path . -s res://tests/weather_test.gd -- --offline    # clima: sorteio de 10% com semente, plano da chuva (começa durante a corrida, para ou não), transição da chuva e da pista, pistas sem chuva, aderência por composto, estoque de pneus, moods do torneio e carros na pista molhada e seca
godot --headless --path . -s res://tests/tyre_grid_test.gd -- --offline  # pneu escolhido no grid e pneus limitados numa corrida: gasto na largada e no pit stop, esgotado recusado, jogo usado
godot --headless --path . -s res://tests/rain_race_test.gd -- --offline  # corrida de 3 voltas na chuva: bots com pneu de chuva, pit stop obrigatório, ritmo recalculado
godot --path . -s res://tests/capture_tyre_selector.gd -- <pasta> [clima 0/1] [estoque "a,b,c"] [prefixo] [telas 1/2] --offline # seletor de pneus no grid e nos boxes
godot --headless --path . -s res://tests/menu_focus_test.gd      # dica de seleção dos menus (toque e marcador), os quatro lados andando na direção apertada sem editar campo, slider editado só depois do A, paginador sem cortar itens
godot --headless --path . -s res://tests/server_probe_test.gd    # sonda de servidor (responde / sem resposta, com um servidor ENet de teste) e o cartão do servidor oficial com a engrenagem
godot --path . -s res://tests/capture_menu_nav.gd -- --offline <pasta>  # capturas: início com Multiplayer aberto, garagem paginada, slider em edição, cartão do servidor oficial
godot --headless --path . -s res://tests/formation_test.gd       # volta de aquecimento: fila antes do grid, 80 km/h, sem ultrapassar, pneu esquenta e não gasta, cada um na sua vaga, depois a largada; reinício direto no grid com os pneus guardados
godot --path . -s res://tests/capture_formation.gd -- <pasta> --offline  # capturas da volta de aquecimento
godot --headless --path . -s res://tests/finish_screens_test.gd [-- <pasta>]  # ultrapassagem (torcida e brilho verde), motores a 10% no resultado, ASSISTIR e a tela única do torneio (com a pasta e janela, salva capturas)
godot --path . -s res://tests/capture_name_tags.gd -- <pasta> --offline  # nomes sobre os carros, de dia e à noite
godot --path . -s res://tests/capture_room.gd -- <pasta> --offline # sala de espera com cards, torneio, dicas do controle, editor do card, manual e o placar do torneio
godot --headless --path . -s res://tests/net_test.gd        # multiplayer de ponta a ponta, com votações de pausa/voltar/recomeçar (precisa do libSQL local; SPEEDORU_TEST_DB=local usa o banco em arquivo)
godot --headless --path . -s res://tests/track_cache_test.gd -- --server # pista do servidor copiada do cache: mesmos shapes de colisão e raios batendo nas barreiras
godot --headless --path . -s res://tests/equip_persist_test.gd -- --offline # equipamento (decalques, skin) salvo no banco: online, offline, carro antigo do aparelho, servidor reiniciado
godot --headless --path . -s res://tests/prediction_test.gd -- --offline [--net-lag=120] [--no-prediction] # predição: resposta ao acelerador, erro previsto x servidor, correções e saltos
godot --headless --path . -s res://tests/server_load_test.gd # servidor com duas salas: pistas geradas uma vez, a sala correndo não congela quando outra larga, 30 instantâneos/s, relógio da interpolação
godot --headless --path . -s res://tests/host_test.gd       # endereços IPv4/IPv6, banco local, hospedar (entrar por ::1, status, tirar, fechar, batimento), skins pela rede, salvos e histórico (+ -- <Speedoru.exe> = build exportada)
godot --path . -s res://tests/skin_test.gd -- [pasta]        # skin: planificação, importar/arquivos, ida e volta pelo molde, pintar um lado só muda ele (com janela)
godot --path . -s res://tests/capture_skin.gd -- <pasta> --offline # aba Skin, molde exportado, pintura simulada importada e o carro na garagem
godot --path . -s res://tests/capture_host.gd -- <pasta> [porta] --offline # aba SERVIDOR: salvos, histórico, hospedando com um amigo, log
godot --headless --path . -s res://tests/puppet_wheel_test.gd # rodas dos carros da rede: altura do servidor, esterço e giro, sem tremer
godot --headless --path . -s res://tests/updater_test.gd    # atualizador: versões e download/SHA-256 da última release (internet)
godot --headless --path . -s res://tests/chase_camera_test.gd # câmera de perseguição: frenagem (mergulho), aceleração, velocidade, boost, lombada, curva, batida
godot --headless --path . -s res://tests/tyre_model_test.gd   # pneus: desgaste pela duração da corrida e pelo composto, temperatura, aderência, medidor, instantâneo de rede
godot --headless --path . -s res://tests/hud_alerts_test.gd   # alertas sonoros (DRS disponível, bateria cheia, volta mais rápida) e nome dos outros jogadores a menos de 2 s
godot --path . -s res://tests/pilot_color_test.gd -- <pasta> --offline  # seletor de cor do capacete/macacão na aba PILOTO: abrir, arrastar e fechar sem travar
godot --path . -s res://tests/capture_hud_alerts.gd -- <pasta> --offline  # fotos: aviso de DRS, temperatura dos pneus, nomes dos jogadores, rastro arco-íris
godot --headless --path . -s res://tests/bot_yield_test.gd  # bots dão passagem ao jogador (fácil/médio), o difícil defende, amarela; ultrapassam com 90 m de reta e não desistem lado a lado
godot --headless --path . -s res://tests/bot_recover_test.gd # bot preso apontado para o muro sai sozinho (ré esterçando, volta à pista) e segue a corrida
godot --headless --path . -s res://tests/interp_test.gd -- --offline [--net-lag=ms] [--net-jitter=ms] # folga de interpolação adaptativa: pequena sem variação, sobe só o necessário com variação
godot --headless --path . -s res://tests/restart_jump_test.gd -- --offline [--net-lag=ms] # recomeçar acelerando: o carro não volta aos saltos para trás até a largada
godot --path . -s res://tests/frame_probe.gd -- [monza,monaco] [segundos] [puro] [--deep=race_manager,bot_driver] # com janela: onde vai o tempo de cada quadro numa corrida com 10 carros (GDScript por função, física, render, GPU)
godot --path . -s res://tests/online_restart_test.gd -- --offline [vezes] # corrida online com skins e bots, com janela: largada e recomeços seguidos sem o jogo travar
godot --path . -s res://tests/perf_probe.gd -- [monza,suzuka] [grupos[@0.75]] [sombra_grupos[@0.75]] [sombras] [hud] [pinheiros] [noite|entardecer] # FPS, CPU/GPU, desenhos e triângulos em pontos da volta; custo de cada grupo da pista (os nós em blocos contam juntos; e da sombra dele), das cascatas, da interface e de cada nível de detalhe dos pinheiros
godot --path . -s res://tests/shadow_atlas_probe.gd -- <pasta> [pistas] [16384,8192] # atlas da sombra do sol: GPU de cada tamanho (alternando) e capturas para comparar a imagem
godot --path . -s res://tests/cpu_probe.gd -- [pistas] [s] [adversários] [--trace] [--experimentos] # CPU numa corrida de verdade (física, lógica, desenho por quadro; scripts cronometrados; custo de efeitos, som, dano e IK dos rivais)
godot --path . -s res://tests/capture_far_model.gd -- <pasta> # modelo de longe dos carros: capturas com e sem, objetos e desenhos do quadro
godot --path . -s res://tests/net_frame_probe.gd -- --offline [pista] [s] [carros] [--net-lag=ms] [--net-jitter=ms] [--no-lead] # corrida online como o jogador vê: quadros, instantâneos, trancos e saltos visuais, correções, outro carro perto (onde aparece × servidor), colisões só no cliente, batidas no servidor
godot --headless --path . -s res://tests/start_pause_test.gd # pausa na largada congela o semáforo
godot --headless --path . -s res://tests/drs_rule_test.gd   # DRS livre ou só a até 1 s do carro da frente
godot --headless --path . -s res://tests/slipstream_test.gd # vácuo: força no rastro e perda de velocidade com e sem
godot --headless --path . -s res://tests/qualifying_test.gd # classificatória: volta anulada, grid pelos tempos, colisão
godot --headless --path . -s res://tests/qualifying_time_test.gd # classificatória: voltas livres, o tempo acaba e a sessão acaba na hora, tempo automático, infração sem efeito
godot --headless --path . -s res://tests/formation_free_test.gd  # volta de aquecimento: jogador parado na pole não segura ninguém, é levado para a vaga no fim, todos de frente
godot --headless --path . -s res://tests/steer_low_speed_test.gd # mais esterço em baixa (grampos de Mônaco), igual de 60 km/h para cima
godot --headless --path . -s res://tests/give_up_test.gd         # desistir depois da bandeirada do primeiro; bandeira e votação à esquerda
godot --headless --path . -s res://tests/tutorial_test.gd        # tutorial: Gerald no rádio, falas com voz, tarefas passando as etapas, pausa do tutorial
godot --headless --path . -s res://tests/icon_atlas_test.gd      # sprite sheets de ícones: todo ícone/banner/aura/efeito extra/som/roleta/aba tem imagem, folhas com mipmaps, desenho com reserva
godot --headless --path . -s res://tests/extra_fx_test.gd        # efeitos extras e sons: catálogo e cores de opção, perfil (cor por efeito, os Raios que eram aura, servidor antigo), momentos (troca, pisada, alívio, limite), o nó no carro, as buzinas geradas, abas do Estúdio e da Galeria
godot --headless --path . -s res://tests/gallery_page_test.gd    # Galeria: clicar numa peça não muda a paginação (o cartão de detalhes e o botão de ação, embaixo da paginação, têm altura reservada: GalleryPanel.DETAILS_HEIGHT e ACTION_HEIGHT)
godot --headless --path . -s res://tests/garage_inspect_test.gd  # Garagem: aba Body kits (oito kits lendários, prévia e Equipar do carro inteiro, ganhar o kit entrega as oito peças) e a interface que se recolhe para inspecionar o carro (dois cliques fora dos painéis, Y no controle)
godot --headless --path . -s res://tests/room_stage_test.gd      # Sala do multiplayer em vitrine, com uma sala de mentira: até 4 pilotos lado a lado, mais de 4 em lista, troca de modo, ajustes, anfitrião e convidado, saída
godot --path . -s res://tests/capture_driver.gd -- <piloto.glb> <pasta>  # prévia de um modelo de piloto no carro (sem trocar o asset)
godot --path . -s res://tests/capture_pit_crew.gd -- <pasta> --offline  # equipe de pit stop: esperando no box, trabalho, placa, caminho aberto, volta à posição, segunda parada depois de um conserto e a troca de um pneu quadro a quadro
godot --headless --path . -s res://tests/damage_rules_test.gd -- --offline  # toques leves não arrancam peça nem chamam o safety car; batida forte arranca e chama; peças somem quando ele sai; força da bateria
godot --headless --path . -s res://tests/pad_context_test.gd -- --offline  # Touchpad do controle: nada com o carro inteiro, direto ao box com o carro quebrado, quadro de votação
godot --path . -s res://tests/capture_quali_vote.gd -- <pasta>  # menu com as opções da classificatória, relógio dela e faixa da votação
godot --headless --path . -s res://tests/give_back_test.gd  # devolver a posição: resolvido deixando passar, +5 s se não
godot --headless --path . -s res://tests/yellow_pass_test.gd # sob amarela: jogador passa (aviso, +10 s sem devolver) e é passado (aviso)
godot --path . -s res://tests/capture_slipstream.gd -- <pasta>  # vento do vácuo e pisca dos retrovisores
godot --headless --path . -s res://tests/track_bot_probe.gd -- monaco 2 2 [adversários]  # bot sozinho: onde bate/perde tempo
godot --path . -s res://tests/audio_hum_probe.gd -- <pasta>  # grava o som silenciando um bus de cada vez (zumbidos)
godot --path . -s res://tests/capture_spectator.gd -- <pasta> [monaco|monza]  # modo espectador: TV automática, câmeras fixas, livre, perseguição
godot --path . -s res://tests/capture_showcase.gd -- <pasta> [monza|monaco]  # balões de personagem vistos da pista, outdoors, murais e dirigível com imagem
godot --headless --path . -s res://tests/user_data_migration_test.gd # nome Speedoru e cópia da pasta antiga (F1 Gatcha), sem copiar por cima
godot --headless --path . -s res://tests/server_host_migration_test.gd -- --offline  # endereço antigo do servidor oficial (speedoru.padoru.org) vira play.speedoru.padoru.org no arquivo da conta
godot --headless --path . -s res://tests/parts_test.gd     # cada variante de peça monta no carro, com dano, DRS e retrovisores, e está numa roleta
godot --headless --path . -s res://tests/return_pit_test.gd # voltar aos boxes com confirmação, dano replicado na rede, contadores das ações
godot --headless --path . -s res://tests/pit_time_test.gd # pit stop no tempo normal mesmo amassado e mais longo só com peça faltando (jogador, batida e bots), analógico direito no seletor de pneus, modo de câmera salvo por jogador
godot --headless --path . -s res://tests/offtrack_probe.gd  # fora da pista: velocidade perdida e aderência lateral por piso
godot --path . -s res://tests/capture_online.gd -- <pasta> <porta> --offline  # telas do multiplayer + corrida online
```

Os testes de multiplayer usam um libSQL local no Docker (`docker run -d -p 18080:8080
ghcr.io/tursodatabase/libsql-server`; outra URL com `SPEEDORU_TEST_DB`) e contas de teste próprias
(`user://test_net_*.cfg`, apagadas no fim). O `capture_online` precisa de um servidor rodando na
porta indicada.

Resultado de referência (880 kg): 0–100 km/h em 2,5 s · 0–200 em 5,0 s · 0–300 em 10,6 s · máx.
~334 km/h (sem DRS) · 334→0 km/h em 3,4 s / 122 m · 2,1 G lateral a 120 km/h e 3,1 G a 220 km/h.
