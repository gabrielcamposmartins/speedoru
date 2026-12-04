extends RefCounted
## Capítulo PNEUS do manual (ManualPanel). Fica separado para acompanhar o modelo dos pneus
## (scripts/car/tyre_model.gd): ao mudar desgaste, temperatura ou compostos, mude este texto junto.
## Os números vêm das medições com o bot difícil dando voltas sozinho (tests/track_bot_probe.gd).

const TEXT := """[b]Desgaste[/b]: cada pneu se gasta sozinho, pelo trabalho que faz. Escorregar de lado, frear e acelerar forte em alta velocidade, fazer curva no limite, travar a roda e patinar na saída gastam mais. O pneu que carrega mais peso gasta mais: os de fora da curva, os traseiros na aceleração, os dianteiros na freada. O número ao lado de cada pneu no painel é quanto resta dele.

[b]Pneu gasto segura menos[/b]: com 35 por cento de desgaste o pneu já perdeu 5 por cento da aderência; com 65, perdeu 13; no fim, 26. Dá para terminar a volta com o pneu acabado, mas o carro freia pior, escapa nas curvas e perde tempo.

[b]Corrida curta gasta mais depressa[/b]: corrida de 3 voltas, desgaste de 300 por cento; de 5 voltas, 200; de 10 voltas ou mais, 100. Assim um jogo de pneus dura mais ou menos a mesma fração de qualquer corrida.

[b]Compostos[/b]
[table=4][cell][b]Composto    [/b][/cell][cell][b]Aderência    [/b][/cell][cell][b]Desgaste    [/b][/cell][cell][b]Janela ideal e aquecimento[/b][/cell]
[cell]Macio (vermelho)    [/cell][cell]a maior    [/cell][cell]o mais rápido    [/cell][cell]85 a 105 °C · rende tudo em uns 30 s[/cell]
[cell]Médio (amarelo)    [/cell][cell]referência    [/cell][cell]referência    [/cell][cell]90 a 112 °C · uns 45 s[/cell]
[cell]Duro (branco)    [/cell][cell]a menor    [/cell][cell]o mais lento    [/cell][cell]92 a 118 °C · mais de 1 minuto[/cell][/table]
Em Monza, com tudo aquecido, a volta de macio foi 1,2 s mais rápida que a de médio, e a de duro 2,3 s mais lenta. Com os pneus ainda frios, o duro perde mais.

[b]Quanto dura cada um[/b] (voltas até o pneu perder 13 por cento da aderência; o primeiro número é de pistas que castigam o pneu, o segundo de pistas de retas)
[table=4][cell][b]Corrida    [/b][/cell][cell][b]Macio    [/b][/cell][cell][b]Médio    [/b][/cell][cell][b]Duro[/b][/cell]
[cell]3 voltas    [/cell][cell]1 a 2    [/cell][cell]2 a 3    [/cell][cell]quase a corrida toda[/cell]
[cell]5 voltas    [/cell][cell]2 a 3    [/cell][cell]3 a 4    [/cell][cell]4 ou mais[/cell]
[cell]10 voltas    [/cell][cell]3 a 5    [/cell][cell]5 a 9    [/cell][cell]8 ou mais[/cell][/table]

[b]Temperatura[/b]: cada pneu tem a sua, mostrada embaixo do desgaste. Ele esquenta com o mesmo trabalho que o gasta e esfria com o vento. Pneus novos saem do cobertor a 70 °C, abaixo da janela de todos os compostos. Dentro da janela ideal a aderência é total. Frio, o pneu perde até 10 por cento; superaquecido, perde até 12 e ainda se gasta até 40 por cento mais depressa.

[b]Cores do medidor[/b] (a mesma cor aparece num filete na borda do pneu)
[color=#ffffff]■ Branco[/color]: gelado, bem abaixo da janela. Aderência de 6 a 10 por cento menor.
[color=#5aa8ff]■ Azul[/color]: frio, ainda abaixo da janela.
[color=#ffd84d]■ Amarelo[/color]: na janela ideal. Aderência total.
[color=#ff9a3d]■ Laranja[/color]: quente. Começa a perder aderência e a se gastar mais.
[color=#ff4d4d]■ Vermelho[/color]: superaquecido. Aderência 12 por cento menor e desgaste 40 por cento maior.

[b]Como aquecer[/b]: depois da largada, do pit stop e do safety car os pneus estão frios. Faça zigue-zague na reta, freie e acelere forte algumas vezes e contorne as primeiras curvas com calma. O macio responde em poucas curvas; o duro precisa de uma volta inteira andando forte.

[b]Como poupar[/b]: não deixe o carro escorregar. Freie em linha reta sem travar roda, acelere aos poucos na saída e evite corrigir o volante no meio da curva. Se o medidor de um pneu ficar laranja ou vermelho, alivie por meia volta nas curvas que carregam aquele pneu: ele volta para a janela.

[b]Estratégia[/b]: o macio é o mais rápido, mas pede pit stop cedo (entre 30 e 45 por cento da corrida). O médio aguenta até perto da metade ou um pouco mais. O duro vai longe, mas é mais lento e demora a aquecer."""
