# Referências

Material de consulta para desenhar as peças do jogo. As imagens são de terceiros e ficam fora do
git (`.gitignore`); o que vai para o repositório são os textos que dizem o que se tirou delas.
O arquivo `.gdignore` faz o Godot ignorar a pasta: nada daqui é importado nem entra no jogo exportado.

## highspeed_etoile/

Os carros dos oito pilotos do anime de corrida HIGHSPEED Étoile, que servem de base aos oito kits
de peças do Speedoru.

- `01_rin/` … `08_lorenzo/`: as nove vistas oficiais de cada carro (`car_NN_VV.png`), baixadas da
  página CHARACTER do site oficial (<https://highspeed-etoile.com/character/>). Vistas: 01 frente,
  02 e 09 três quartos de frente, 03 três quartos baixo, 04 e 08 laterais, 05 e 07 três quartos de
  trás, 06 traseira.
- `cena_lorenzo_alice.jpg`: a cena do anime que deu a partida no tema (o carro do Lorenzo na frente
  e o da Alice atrás).
- `mapa_pecas.json`: para cada carro, o piloto, a equipe, o kit do Speedoru e, peça a peça (bico,
  asa dianteira, cobertura dianteira, sidepods, cabine, cobertura do motor, cobertura traseira, asa
  traseira), o que o carro de referência tem (`na_referencia`), como isso é desenhado no Speedoru
  (`como_desenhar_no_speedoru`) e qual é a peça (`peca`: lugar/variante, e `nome_no_jogo`). O
  bloco `geral` diz o que muda do anime para o Speedoru e o que é igual em todos os carros.
  Se editar à mão, confira com `python -m json.tool`.
- `comparacao/`: uma folha por kit com a referência em cima (vistas 02, 04 e 05, espelhadas para
  o mesmo lado) e o kit no jogo embaixo, com três cores parecidas com as do carro. Refeitas com
  `tests/capture_parts.gd` (conjuntos `1_vega` … `8_polaris`).
  As folhas `frente_<kit>.jpg` comparam só a frente (bico, asa dianteira e cobertura das rodas):
  referência à esquerda (vistas 01, 02, 03 e a metade da frente da 04), kit à direita, renderizado
  no Blender (`build_f1_car.py --sheets`) nas cores do carro de referência.
  As folhas `medida_<kit>.jpg` são a comparação medida: a lateral da referência (em cima) e a do
  kit (embaixo) na mesma escala, pelo raio do pneu, alinhadas pelo eixo dianteiro (metade da
  frente) e pelo traseiro (metade de trás), com linhas no chão, nos eixos e a cada 0,5 m. É por
  elas que se confere onde cada peça começa e termina.
  As folhas `cabines_referencia_1.jpg` e `_2.jpg` mostram o meio de cada carro de referência, de
  lado, com o vidro clareado e uma grade em metros a partir do eixo dianteiro: é delas que saíram
  o começo, o fim, a cintura e o topo do vidro de cada canopy.

| Pasta | Piloto | Apelido no mapa | Equipe | Kit |
|---|---|---|---|---|
| `01_rin` | Rindo Rin | rin | Bussen Racing | Vega |
| `02_kanata` | Asakawa Kanata | kanata | Izanami Racing | Sirius |
| `03_towa` | Komachi Towa | towa | Izanami Racing | Altair |
| `04_sophia` | Sophia B. Tokitou | sophia | Poreille Racing | Spica |
| `05_youran` | Liu Youran | youran | Baihu Racing | Antares |
| `06_alice` | Alice Summerwood, a "Queen" | queen | Arianrhod Grand Prix | Capella |
| `07_richard` | Richard Parker | richard | Arianrhod Grand Prix | Rigel |
| `08_lorenzo` | Lorenzo M. Salvatore, o "King" | king | Adriano Formula | Polaris |

O que **não** entra no jogo: pinturas, patrocinadores, nomes de pilotos, equipes ou do anime. As
peças são formas inspiradas em cada carro, adaptadas a um monoposto de rodas à mostra, pintadas com
as três cores que o jogador escolher.
