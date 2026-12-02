"""Gera o Circuito Vale Real (pista fantasia medieval num vale) a partir de uma lista de trechos: retas
e arcos, cada um com a altura no fim (mesmo método da Sky Aerobase e da Rainbow Raceway). A pista
larga em frente à Arquibancada Real com o castelo ao fundo, entra na Floresta do Vale, cruza o rio na
Ponte da Cascata, passa por baixo do Portão do Castelo, desce pelo Túnel da Mina, atravessa a Vila do
Mercado e volta pela Reta dos Cavaleiros.

Saída (assets/track/vale_real/ e resources/tracks/):
  vale_real_centerline.csv   x, y (leste/norte, m), meia-largura direita/esquerda, elevação (m)
  vale_real_raceline.csv     linha de corrida (curvatura mínima aproximada) e elevação
  vale_real_relief.json      relevo de base do terreno (grade de 16 m, coordenadas do Godot): superfície
                             suave (Laplace) presa à altura da pista perto dela e ao nível da água no
                             rio e no lago; o jogo soma os morros
  vale_real_world.json       o mundo em volta (coordenadas do Godot): rio, poço da cachoeira e lago, o
                             morro do castelo e o platô da cachoeira (TrackTerrain) e o s de cada trecho
                             e de cada lugar (ponte, portão, túnel, vila, estátuas, moinho)
  vale_real_layout.tres      o TrackLayout (boxes, barreiras, arquibancadas, postes...), com os s daqui

O circuito fecha sozinho: os comprimentos de duas retas são resolvidos para o fim cair no começo, e o
ângulo da última curva completa a volta (sentido horário: DIRECTION = -1).

Rodar:  python tools/build_vale_real.py [--debug pasta]   (a pasta recebe o desenho do traçado)
"""

import base64
import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_monaco import raceline, resample, smooth_closed  # noqa: E402
from build_sky_aerobase import elevation, solve, trace  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "track", "vale_real")
LAYOUT = os.path.join(HERE, "..", "resources", "tracks", "vale_real_layout.tres")
CSV_STEP = 3.0
HALF = 7.0
# O traçado é montado com a largada apontando para o leste e depois girado: no mapa a reta
# principal sobe pelo lado esquerdo (largada para o norte), como no desenho de conceito
ROTATE = 90.0

# Trechos a partir da linha de largada. Cada um:
#   ("S", comprimento, z no fim, nome)            reta
#   ("C", ângulo°, raio, z no fim, nome)          arco (+ esquerda, - direita)
#   ("S?", None, z, nome) / ("C?", None, raio, z, nome)   resolvidos para fechar o circuito
# Meia-largura opcional como último item (padrão HALF).
TRACK = [
    ("S?", None, 21.0, "Reta Real"),
    ("C", -34.0, 190.0, 23.0, "Esses da Floresta (1)"),
    ("C", 68.0, 115.0, 26.0, "Esses da Floresta (2)"),
    ("C", -68.0, 125.0, 28.5, "Esses da Floresta (3)"),
    ("C", 68.0, 125.0, 30.0, "Esses da Floresta (4)"),
    ("C", -34.0, 170.0, 30.0, "Esses da Floresta (5)"),
    ("S", 100.0, 28.5, "Descida do Vale"),
    ("C", 38.0, 210.0, 23.0, "Curva do Lenhador"),
    ("S", 180.0, 22.5, "Ponte da Cascata"),
    ("C", -68.0, 95.0, 26.0, "Curva da Muralha"),
    ("S", 160.0, 31.0, "Portão do Castelo"),
    ("C", -110.0, 48.0, 33.0, "Grampo do Castelo", 7.6),
    ("S", 280.0, 27.0, "Descida da Mina"),
    ("C", -40.0, 520.0, 18.0, "Túnel da Mina", 6.8),
    ("S", 110.0, 16.0, "Saída da Mina"),
    ("C", 48.0, 32.0, 15.0, "Chicane do Mercado (esq.)", 6.8),
    ("S", 60.0, 15.0, "Meio da Chicane", 6.8),
    ("C", -48.0, 32.0, 15.0, "Chicane do Mercado (dir.)", 6.8),
    ("S", 420.0, 15.0, "Rua do Mercado"),
    ("C", 36.0, 220.0, 14.0, "Esse do Vale (esq.)"),
    ("C", -36.0, 220.0, 14.0, "Esse do Vale (dir.)"),
    ("S", 400.0, 14.5, "Reta da Colheita"),
    ("C", 50.0, 100.0, 15.0, "Curva do Ferreiro"),
    ("S", 150.0, 16.0, "Subida do Moinho"),
    ("C", -140.0, 55.0, 17.0, "Grampo do Moinho", 7.6),
    ("S?", None, 19.0, "Reta das Bandeiras"),
    ("C?", None, 110.0, 20.0, "Curva da Coroa"),
    ("S", 500.0, 20.0, "Reta dos Cavaleiros"),
]
DIRECTION = -1  # horário (soma -360°)

# Água: altura da superfície do rio e do lago (a ponte passa ~6 m acima)
WATER = 16.5
RIVER_HALF = 8.0
# Relevo: célula (m), margem além da pista (m) e faixa presa à altura da pista (m do eixo)
RELIEF_CELL = 16.0
RELIEF_MARGIN = 1000.0
RELIEF_FIXED = 30.0

DEBUG = None


def main():
    global DEBUG
    if "--debug" in sys.argv:
        DEBUG = sys.argv[sys.argv.index("--debug") + 1]
        os.makedirs(DEBUG, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    segs = solve(TRACK, DIRECTION)
    pts, half_raw, ends = trace(segs, default_half=HALF)
    print("fechamento: %.3f m" % np.hypot(*pts[-1]))
    a = math.radians(ROTATE)
    rot = np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]])
    pts = pts @ rot.T
    spans = {}
    prev = 0.0
    ok = True
    for seg, e in zip(segs, ends):
        desc = ("%.0f m" % seg[1]) if seg[0].startswith("S") else ("%+.0f° R%.0f" % (seg[1], seg[2]))
        print("  s %6.0f-%6.0f  z %5.1f  %-30s %s" % (prev, e[0], e[1], e[2], desc))
        spans[e[2]] = (prev, e[0])
        if seg[0].startswith("S") and seg[1] < 40.0:
            print("AVISO: reta '%s' curta demais (%.0f m)" % (e[2], seg[1]))
            ok = False
        prev = e[0]
    dense, total = resample(pts[:-1], 1.0)
    n = len(dense)
    src = np.linspace(0, len(half_raw) - 1, n).round().astype(int)
    half = smooth_closed(half_raw[src], 10.0)
    elev = elevation(ends, total, n)
    ok = check(dense, elev, total) and ok
    world = build_world(dense, elev, total, spans)
    write_csv(dense, total, elev, half)
    line, lat = raceline(dense, half)
    write_raceline(line, elev)
    print("linha de corrida: deslocamento %.1f a %.1f m" % (lat.min(), lat.max()))
    relief(dense, elev, world)
    with open(os.path.join(OUT, "vale_real_world.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(world, f, ensure_ascii=False, indent=1)
    write_layout(world, total)
    if DEBUG:
        draw(dense, ends, elev, world)
    if not ok:
        print("ATENÇÃO: o traçado não passou nas conferências")


def check(dense, elev, total):
    ok = True
    grade = np.gradient(elev) * 100.0
    vc = np.gradient(np.gradient(elev))
    print("comprimento %.0f m; altura %.1f a %.1f m" % (total, elev.min(), elev.max()))
    print("rampa máx %.1f%% / mín %.1f%%; curvatura vertical máx %.4f (raio %.0f m)" % (
        grade.max(), grade.min(), np.abs(vc).max(), 1.0 / max(np.abs(vc).max(), 1e-9)))
    # Trechos não vizinhos (mais de 150 m de pista entre eles) perto demais: cruzamento ou quase
    n = len(dense)
    worst = (1e9, 0, 0)
    for i in range(0, n, 4):
        d = np.hypot(*(dense - dense[i]).T)
        sep = np.abs(np.arange(n) - i)
        sep = np.minimum(sep, n - sep)
        d[sep < 150] = 1e9
        j = int(np.argmin(d))
        if d[j] < worst[0]:
            worst = (d[j], i, j)
    print("menor distância entre trechos não vizinhos: %.0f m (s %.0f e %.0f)" % worst)
    if worst[0] < 90.0:
        print("AVISO: trechos perto demais")
        ok = False
    return ok


# ---------------------------------------------------------------------------
# O mundo em volta: rio, lago, morros e lugares
# ---------------------------------------------------------------------------
def frame(dense, s):
    """Ponto, tangente e normal esquerda (x leste, y norte) em s."""
    n = len(dense)
    i = int(round(s)) % n
    t = dense[(i + 2) % n] - dense[(i - 2) % n]
    t = t / np.hypot(*t)
    return dense[i], t, np.array([-t[1], t[0]])


def godot(p):
    """(x leste, y norte) -> [x, z] do Godot (z = -norte)."""
    return [round(float(p[0]), 2), round(float(-p[1]), 2)]


def chaikin(pts, rounds=3):
    pts = np.asarray(pts, float)
    for _ in range(rounds):
        out = [pts[0]]
        for a, b in zip(pts[:-1], pts[1:]):
            out.append(a * 0.75 + b * 0.25)
            out.append(a * 0.25 + b * 0.75)
        out.append(pts[-1])
        pts = np.array(out)
    return pts


def lake_sd(lake, x, z):
    """Distância com sinal (m, negativa dentro) até a margem do lago: elipse com a borda ondulada.
    (As mesmas contas de RoyalWorld.lake_sd, no jogo.)"""
    dx = x - lake["center"][0]
    dz = z - lake["center"][1]
    c, s = math.cos(-lake["rot"]), math.sin(-lake["rot"])
    u = (dx * c - dz * s) / lake["rx"]
    v = (dx * s + dz * c) / lake["rz"]
    th = np.arctan2(v, u)
    edge = 1.0 + 0.10 * np.sin(3.0 * th + 0.7) + 0.06 * np.sin(5.0 * th + 2.1)
    return (np.hypot(u, v) - edge) * min(lake["rx"], lake["rz"])


def river_sd(river, x, z):
    """Distância com sinal até a margem do rio (polilinha com meia-largura)."""
    pts = np.asarray(river["points"], float)
    x = np.asarray(x, float)
    z = np.asarray(z, float)
    best = np.full(x.shape, np.inf)
    for a, b in zip(pts[:-1], pts[1:]):
        ab = b - a
        t = np.clip(((x - a[0]) * ab[0] + (z - a[1]) * ab[1]) / max(ab @ ab, 1e-9), 0.0, 1.0)
        best = np.minimum(best, np.hypot(x - (a[0] + ab[0] * t), z - (a[1] + ab[1] * t)))
    return best - river["half_width"]


def water_sd(world, x, z):
    pool = world["pool"]
    d = np.minimum(river_sd(world["river"], x, z), lake_sd(world["lake"], x, z))
    return np.minimum(d, np.hypot(x - pool["center"][0], z - pool["center"][1]) - pool["radius"])


def build_world(dense, elev, total, spans):
    n = len(dense)

    def mid(name, f=0.5):
        a, b = spans[name]
        return a + (b - a) * f

    # Ponte da Cascata: o rio cruza a reta no meio, vindo da cachoeira (lado de fora = esquerda, no
    # sentido horário) e seguindo para o lago, no miolo do circuito
    s_bridge = mid("Ponte da Cascata")
    c, t, left = frame(dense, s_bridge)
    head = c + left * 128.0 + t * 14.0
    lake_c = c - left * 168.0 - t * 60.0
    ctrl = [head, c + left * 70.0 + t * 12.0, c + left * 24.0, c - left * 24.0, c - left * 78.0 - t * 16.0,
            c - left * 125.0 - t * 44.0, lake_c]
    river = chaikin(ctrl, 3)
    lake = {"center": godot(lake_c), "rx": 66.0, "rz": 48.0, "rot": round(math.atan2(-t[1], t[0]) + 0.5, 4)}
    pool = {"center": godot(head), "radius": 21.0, "upstream": godot(left * 1.0 + t * 0.12)}
    up = np.array(pool["upstream"])
    pool["upstream"] = [round(float(v), 4) for v in up / np.hypot(*up)]
    z_bridge = float(elev[int(s_bridge) % n])
    print("ponte: s %.0f, pista a %.1f m, água a %.1f m (folga %.1f m)" % (s_bridge, z_bridge, WATER, z_bridge - WATER))

    # Morro do castelo: do lado de fora do Grampo do Castelo, bem mais alto que a pista (o castelo
    # aparece por cima das árvores desde a Reta Real)
    s_hair = mid("Grampo do Castelo")
    hc, ht, hl = frame(dense, s_hair)
    castle = hc + hl * 215.0
    z_hair = float(elev[int(s_hair) % n])
    d_castle = np.hypot(*(dense - castle).T).min()
    print("castelo: a %.0f m da pista, base a %.1f m" % (d_castle, z_hair + 52.0))
    # Platô da cachoeira: atrás do poço, de onde a água cai
    fall = head + (left * 1.0 + t * 0.12) / np.hypot(1.0, 0.12) * 62.0
    stamps = [
        {"name": "castelo", "x": godot(castle)[0], "z": godot(castle)[1], "r_in": 78.0, "r_out": 250.0, "h": round(z_hair + 52.0, 1)},
        {"name": "cachoeira", "x": godot(fall)[0], "z": godot(fall)[1], "r_in": 46.0, "r_out": 130.0, "h": WATER + 30.0},
    ]
    # Onde o rio e o lago ficam em relação à pista (só a ponte pode passar por cima da água)
    world = {
        "water_level": WATER,
        "river": {"points": [godot(p) for p in river], "half_width": RIVER_HALF},
        "pool": pool,
        "lake": lake,
        "stamps": stamps,
        "castle": {"center": godot(castle), "base": round(z_hair + 52.0, 1), "s": round(s_hair, 1)},
        "length": round(total, 1),
        "bridge": [round(s_bridge - 34.0, 1), round(s_bridge + 34.0, 1)],
        "gate": round(mid("Portão do Castelo", 0.45), 1),
        "tunnel": [round(spans["Túnel da Mina"][0] + 6.0, 1), round(spans["Túnel da Mina"][1] - 6.0, 1)],
        "village": [round(spans["Saída da Mina"][0] + 45.0, 1), round(spans["Rua do Mercado"][1] - 20.0, 1)],
        "clock": round(spans["Meio da Chicane"][1] + 55.0, 1),
        "statues": [round(total - 492.0, 1), round(total - 250.0, 1)],
        "mill": round(mid("Grampo do Moinho"), 1),
        "spans": {k: [round(v[0], 1), round(v[1], 1)] for k, v in spans.items()},
    }
    gp = np.stack([dense[:, 0], -dense[:, 1]], axis=1)
    sd = water_sd(world, gp[:, 0], gp[:, 1])
    wet = np.nonzero(sd < 6.0)[0]
    if len(wet):
        s0, s1 = wet.min(), wet.max()
        print("pista sobre a água: s %.0f a %.0f (ponte de %.0f a %.0f)" % (s0, s1, world["bridge"][0], world["bridge"][1]))
        assert world["bridge"][0] < s0 and s1 < world["bridge"][1], "a água passa da ponte"
    far = sd[(np.arange(n) < world["bridge"][0] - 20) | (np.arange(n) > world["bridge"][1] + 20)].min()
    print("água mais perto da pista fora da ponte: %.0f m" % far)
    return world


def relief(dense, elev, world):
    """Relevo de base: perto da pista (RELIEF_FIXED) a altura do ponto mais próximo; no rio e no
    lago, o nível da água; no resto, Laplace (a superfície mais suave que passa por essas alturas),
    com borda livre."""
    step = 2
    gp = np.stack([dense[::step, 0], -dense[::step, 1]], axis=1)
    z = elev[::step]
    lo = gp.min(axis=0) - RELIEF_MARGIN
    hi = gp.max(axis=0) + RELIEF_MARGIN
    lo = np.floor(lo / RELIEF_CELL) * RELIEF_CELL
    w = int(math.ceil((hi[0] - lo[0]) / RELIEF_CELL)) + 1
    h = int(math.ceil((hi[1] - lo[1]) / RELIEF_CELL)) + 1
    xs = lo[0] + np.arange(w) * RELIEF_CELL
    zs = lo[1] + np.arange(h) * RELIEF_CELL
    gx, gz = np.meshgrid(xs, zs)
    cells = np.stack([gx.ravel(), gz.ravel()], axis=1)
    near_d = np.full(len(cells), np.inf)
    near_i = np.zeros(len(cells), int)
    for k0 in range(0, len(cells), 2000):
        c = cells[k0:k0 + 2000]
        d = np.hypot(c[:, None, 0] - gp[None, :, 0], c[:, None, 1] - gp[None, :, 1])
        near_i[k0:k0 + 2000] = d.argmin(axis=1)
        near_d[k0:k0 + 2000] = d.min(axis=1)
    val = z[near_i].copy()
    fixed = near_d < RELIEF_FIXED
    sd = water_sd(world, cells[:, 0], cells[:, 1])
    wet = (sd < 6.0) & ~fixed
    val[wet] = WATER + 0.6
    fixed = fixed | wet
    grid = val.reshape(h, w)
    free = ~fixed.reshape(h, w)
    out = grid.copy()
    for _ in range(6000):
        p = np.pad(out, 1, mode="edge")
        avg = 0.25 * (p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:])
        out = np.where(free, out + 0.95 * (avg - out), grid)
    print("relevo: %dx%d células de %.0f m, %.1f a %.1f m" % (w, h, RELIEF_CELL, out.min(), out.max()))
    data = {
        "origin": [float(lo[0]), float(lo[1])],
        "cell": RELIEF_CELL,
        "size": [w, h],
        "h": base64.b64encode(out.astype(np.float32).tobytes()).decode("ascii"),
    }
    with open(os.path.join(OUT, "vale_real_relief.json"), "w", encoding="utf-8", newline=chr(10)) as f:
        json.dump(data, f)


# ---------------------------------------------------------------------------
# Arquivos
# ---------------------------------------------------------------------------
def write_csv(dense, total, elev, half):
    step = int(CSV_STEP)
    path = os.path.join(OUT, "vale_real_centerline.csv")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("# Circuito Vale Real - pista fantasia medieval: linha central (x leste, y norte, metros),"
                " larguras e elevação.\n")
        f.write("# Gerada por tools/build_vale_real.py.\n")
        f.write("# x_m,y_m,w_tr_right_m,w_tr_left_m,z_m\n")
        for i in range(0, len(dense), step):
            x, y = dense[i]
            f.write("%.2f,%.2f,%.2f,%.2f,%.2f\n" % (x, y, half[i], half[i], elev[i]))
    print("linha central: %.0f m, %d pontos" % (total, len(dense) // step))


def write_raceline(line, elev):
    path = os.path.join(OUT, "vale_real_raceline.csv")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("# Circuito Vale Real - linha de corrida (x leste, y norte, metros), curvatura mínima aproximada,"
                " e elevação.\n")
        f.write("# x_m,y_m,z_m\n")
        for i in range(0, len(line), int(CSV_STEP)):
            f.write("%.2f,%.2f,%.2f\n" % (line[i][0], line[i][1], elev[i]))


# Tipos de TrackFeature (TrackFeature.Kind) e lados (TrackFeature.Side)
GRANDSTAND, SPECTATORS, GRAVEL, BARRIER, BARRIER_ADS, BILLBOARD, LIGHTS, AD_BRIDGE, START_GANTRY, BRAKE_MARKERS, \
    BUNTING = range(11)
LEFT, RIGHT, BOTH = 0, 1, 2


def write_layout(world, total):
    sp = world["spans"]
    feats = []

    def feat(kind, label, s0, s1, side, distance=2.0, rows=12, spacing=40.0, roof=False, variant=0):
        feats.append((kind, label, s0, s1, side, distance, rows, spacing, roof, variant))

    def w(s):
        """s com volta: os trechos antes da largada ficam negativos."""
        return s - total if s > total * 0.5 else s

    b0, b1 = world["bridge"]
    t0, t1 = world["tunnel"]
    v0, v1 = world["village"]
    gate = world["gate"]
    # Muros de pedra (variant 1); o resto da volta é cerca de madeira (a barreira padrão)
    feat(BARRIER, "Muro da Reta Real", -250.0, 250.0, LEFT, 4.5, variant=1)
    feat(BARRIER, "Parapeito da Ponte da Cascata", b0 - 22.0, b1 + 22.0, BOTH, 2.0, variant=1)
    feat(BARRIER, "Muralha do Portão", gate - 62.0, gate + 62.0, BOTH, 2.4, variant=1)
    feat(BARRIER, "Cercas da mina", t0 - 30.0, t1 + 30.0, BOTH, 2.0, variant=0)
    feat(BARRIER, "Muros da Vila do Mercado", v0, v1, BOTH, 2.6, variant=1)
    feat(BARRIER, "Muro dos Cavaleiros", w(world["statues"][0]) - 8.0, -250.0, LEFT, 4.5, variant=1)
    feat(BARRIER, "Muro dos Cavaleiros (dir.)", w(world["statues"][0]) - 8.0, -306.0, RIGHT, 4.5, variant=1)
    # Arquibancadas e barrancos com público
    feat(GRANDSTAND, "Arquibancada Real", -236.0, 236.0, LEFT, 3.0, rows=26, roof=True, variant=0)
    feat(GRANDSTAND, "Arquibancada da Floresta", sp["Esses da Floresta (2)"][0] + 10.0, sp["Esses da Floresta (2)"][1] - 20.0,
         RIGHT, 5.0, rows=12, variant=2)
    feat(GRANDSTAND, "Arquibancada do Castelo", sp["Grampo do Castelo"][0] - 50.0, sp["Grampo do Castelo"][0] - 4.0, RIGHT, 6.0,
         rows=14, variant=3)
    feat(GRANDSTAND, "Arquibancada do Moinho", sp["Grampo do Moinho"][0] + 20.0, sp["Grampo do Moinho"][1] - 20.0, LEFT, 6.0,
         rows=14, roof=True, variant=3)
    feat(GRANDSTAND, "Arquibancada da Coroa", w(sp["Curva da Coroa"][0]) + 12.0, w(sp["Curva da Coroa"][1]) - 12.0, LEFT, 6.0,
         rows=12, variant=0)
    feat(SPECTATORS, "Barranco da Floresta", sp["Esses da Floresta (4)"][0], sp["Esses da Floresta (5)"][1] - 30.0, LEFT, 3.0, rows=7)
    feat(SPECTATORS, "Barranco da Cascata", sp["Curva do Lenhador"][0] + 30.0, sp["Curva do Lenhador"][1] - 10.0, RIGHT, 3.0, rows=6)
    feat(SPECTATORS, "Barranco da Colheita", sp["Esse do Vale (dir.)"][0], sp["Reta da Colheita"][1] - 20.0, LEFT, 3.0, rows=7)
    feat(SPECTATORS, "Barranco das Bandeiras", w(sp["Reta das Bandeiras"][0]) + 40.0, w(sp["Reta das Bandeiras"][1]) - 60.0,
         LEFT, 3.0, rows=7)
    # Panos de brasão na face dos muros
    feat(BARRIER_ADS, "Panos da Reta Real", -250.0, 250.0, LEFT, variant=0)
    feat(BARRIER_ADS, "Panos da ponte", b0 - 22.0, b1 + 22.0, BOTH, variant=2)
    feat(BARRIER_ADS, "Panos do portão", gate - 62.0, gate + 62.0, BOTH, variant=4)
    feat(BARRIER_ADS, "Panos da vila", v0, v1, BOTH, variant=6)
    feat(BARRIER_ADS, "Panos dos Cavaleiros", w(world["statues"][0]) - 8.0, -250.0, LEFT, variant=1)
    feat(BARRIER_ADS, "Panos dos Cavaleiros (dir.)", w(world["statues"][0]) - 8.0, -306.0, RIGHT, variant=1)
    # Postes de lanterna em toda a volta (os dois lados, alternando)
    feat(LIGHTS, "Lanternas", 0.0, total - 1.0, BOTH, 0.0, spacing=58.0, variant=1)
    feat(START_GANTRY, "Arco da Largada", 0.0, 0.0, BOTH)
    for name in ["Esses da Floresta (1)", "Curva da Muralha", "Grampo do Castelo", "Chicane do Mercado (esq.)",
                 "Curva do Ferreiro", "Grampo do Moinho", "Curva da Coroa"]:
        feat(BRAKE_MARKERS, name, w(sp[name][0]), w(sp[name][0]), BOTH)
    feat(BUNTING, "Bandeirolas da Reta Real", -300.0, 300.0, BOTH, spacing=75.0)
    feat(BUNTING, "Bandeirolas da vila", v0 + 20.0, v1 - 20.0, BOTH, spacing=48.0)

    out = ['[gd_resource type="Resource" script_class="TrackLayout" load_steps=%d format=3]' % (len(feats) + 3), "",
           '[ext_resource type="Script" path="res://scripts/track/track_layout.gd" id="1_layout"]',
           '[ext_resource type="Script" path="res://scripts/track/track_feature.gd" id="2_feature"]', ""]
    for k, f in enumerate(feats):
        out += ['[sub_resource type="Resource" id="F%d"]' % k, 'script = ExtResource("2_feature")', "kind = %d" % f[0],
                'label = "%s"' % f[1], "s_start = %.1f" % f[2], "s_end = %.1f" % f[3], "side = %d" % f[4],
                "distance = %s" % repr(float(f[5])), "rows = %d" % f[6], "spacing = %s" % repr(float(f[7])),
                "roof = %s" % ("true" if f[8] else "false"), "variant = %d" % f[9], ""]
    out += ["[resource]", 'script = ExtResource("1_layout")',
            'centerline = "res://assets/track/vale_real/vale_real_centerline.csv"',
            'raceline = "res://assets/track/vale_real/vale_real_raceline.csv"',
            "line_margin = 1.5", "bot_pace = 0.94", "start_offset = 0.0", "width_scale = 1.0", "min_half_width = 5.0",
            'display_name = "Circuito Vale Real"',
            # Bandeira do reino: vermelho, ouro, vermelho (faixas horizontais)
            "flag_colors = PackedColorArray(0.72, 0.1, 0.12, 1, 0.98, 0.78, 0.2, 1, 0.72, 0.1, 0.12, 1)", "flag_style = 1",
            "tunnel = Vector2(%.1f, %.1f)" % (t0, t1),
            "medieval = true", 'world = "res://assets/track/vale_real/vale_real_world.json"',
            'relief = "res://assets/track/vale_real/vale_real_relief.json"',
            "auto_kerbs = true", "kerb_max_radius = 200.0", "kerb_width = 1.5", "auto_gravel = true",
            "gravel_max_radius = 120.0", "gravel_width = 16.0", "barrier_distance = 7.0",
            "has_pit = true", "pit_side = -1", "pit_entry_s = -300.0", "pit_exit_s = 236.0", "pit_taper = 80.0",
            "pit_lane_width = 12.0", "garage_count = 14", "garage_width = 12.0", "garage_center_s = -40.0",
            "pit_building_length = 264.0", "paddock_depth = 40.0",
            "grid_slots = 20", "grid_spacing = 8.0", "grid_lateral = 2.6",
            "features = Array[ExtResource(\"2_feature\")]([%s])" % ", ".join('SubResource("F%d")' % k for k in range(len(feats))), ""]
    with open(LAYOUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out))
    print("layout: %d elementos" % len(feats))


def draw(dense, ends, elev, world):
    from PIL import Image, ImageDraw
    lo = dense.min(axis=0) - 320
    hi = dense.max(axis=0) + 320
    scale = 1400.0 / max(hi - lo)
    size = ((hi - lo) * scale).astype(int)
    img = Image.new("RGB", (int(size[0]), int(size[1]) + 240), (46, 66, 44))
    d = ImageDraw.Draw(img)

    def px(p):
        return ((p[0] - lo[0]) * scale, (hi[1] - p[1]) * scale)

    # Água (amostrada na grade)
    step = 6.0
    xs = np.arange(lo[0], hi[0], step)
    ys = np.arange(lo[1], hi[1], step)
    gx, gy = np.meshgrid(xs, ys)
    sd = water_sd(world, gx, -gy)
    for iy, ix in zip(*np.nonzero(sd < 0.0)):
        x, y = px((xs[ix], ys[iy]))
        d.rectangle([x, y, x + step * scale + 1, y + step * scale + 1], fill=(70, 150, 220))
    for st in world["stamps"]:
        x, y = px((st["x"], -st["z"]))
        for r, col in ((st["r_out"], (90, 110, 80)), (st["r_in"], (150, 150, 140))):
            d.ellipse([x - r * scale, y - r * scale, x + r * scale, y + r * scale], outline=col, width=2)
        d.text((x - 20, y - 6), st["name"], fill=(255, 255, 255))
    zmin, zmax = elev.min(), elev.max()
    for i in range(len(dense)):
        t = (elev[i] - zmin) / max(zmax - zmin, 1e-6)
        c = (int(255), int(120 + 110 * t), int(230 - 60 * t))
        a, b = px(dense[i]), px(dense[(i + 1) % len(dense)])
        d.line([a, b], fill=c, width=5)
    x, y = px(dense[0])
    d.ellipse([x - 8, y - 8, x + 8, y + 8], fill=(255, 255, 255))
    for s, z, name in ends:
        p = px(dense[int(s) % len(dense)])
        d.text((p[0] + 6, p[1] - 6), "%s (%.0f)" % (name, s), fill=(255, 250, 200))
    base = size[1] + 220
    k = 4.0
    for i in range(0, len(elev) - 1):
        x0 = i / len(elev) * size[0]
        x1 = (i + 1) / len(elev) * size[0]
        d.line([(x0, base - elev[i] * k), (x1, base - elev[i + 1] * k)], fill=(255, 200, 240), width=2)
    img.save(os.path.join(DEBUG, "vale_real.png"))


if __name__ == "__main__":
    main()
