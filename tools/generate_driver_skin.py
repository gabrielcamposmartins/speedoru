"""Skins e gabarito do piloto e da equipe de box (racer-guy e racer-girl usam o mesmo atlas).

    python tools/generate_driver_skin.py

Lê tools/data/driver_uv_layout.json (gerado por blender/build_racers.py: as regiões do atlas e os
triângulos do UV de cada modelo) e escreve em assets/driver/:

* skin_default.png   skin padrão do piloto (RGBA). RGB = cor; A = quanto a cor do jogador entra:
                     onde A = 255 o shader multiplica o RGB (um cinza claro, mais escuro nos
                     vincos) pela cor do capacete (regiões do capacete) ou do macacão (o resto);
                     onde A é quase 0 (2: com 0 a importação do Godot mexe no RGB) o RGB aparece
                     como pintado.
* skin_crew.png      uniforme da equipe de box (RGB = máscara): vermelho = cor 1 do carro da
                     equipe, verde = cor 2, azul = cor 3; o que sobra é escuro (luvas, botas,
                     gola). Os mesmos desenhos da skin padrão, com as cores da equipe.
* skin_template.png  gabarito para pintar: regiões com nome, a malha dos dois modelos por cima
                     (racer-guy em ciano, racer-girl em rosa) e as linhas-guia.
* designs/suit_<id>.png e designs/helmet_<id>.png
                     desenhos do macacão e do capacete que o jogador escolhe na tela do piloto
                     (CarPartCatalog.LOOK_SLOTS). São máscaras RGB como a da equipe: vermelho = a
                     cor do macacão (ou do capacete), verde = cor 2 do carro, azul = cor 3 do
                     carro; o que sobra é escuro. O desenho "standard" não tem arquivo: é a
                     skin_default.png.
"""
import json
import math
import os
import random

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LAYOUT = os.path.join(ROOT, "tools", "data", "driver_uv_layout.json")
OUT = os.path.join(ROOT, "assets", "driver")
SIZE = 2048
SKIN_SIZE = 1024

LABELS = {
    "helmet": "CAPACETE (frente no meio, nuca nas bordas, topo em cima)",
    "visor": "VISEIRA", "ornaments": "ENFEITES DO CAPACETE", "head": "CABEÇA / BALACLAVA",
    "torso_front": "TRONCO FRENTE", "torso_back": "TRONCO COSTAS",
    "leg_L": "PERNA ESQ.", "leg_R": "PERNA DIR.", "hans": "HANS", "free_a": "LIVRE",
    "arm_L": "BRAÇO ESQ. (ombro → punho)", "arm_R": "BRAÇO DIR. (ombro → punho)",
    "glove_L_back": "LUVA E. DORSO", "glove_L_palm": "LUVA E. PALMA",
    "glove_R_back": "LUVA D. DORSO", "glove_R_palm": "LUVA D. PALMA",
    "boot_L_out": "BOTA E. FORA", "boot_L_in": "BOTA E. DENTRO",
    "boot_R_out": "BOTA D. FORA", "boot_R_in": "BOTA D. DENTRO", "free_b": "LIVRE",
}
# Skin padrão: cinzas que recebem a cor do jogador (A = 255) e cores fixas (A = 2)
DEFAULT = {
    "main": (236, 236, 236, 255), "fold": (176, 176, 176, 255), "main_dark": (150, 150, 150, 255),
    "main_mid": (196, 196, 196, 255), "stripe": (245, 245, 245, 2), "panel": (24, 25, 30, 2),
    "trim": (24, 25, 30, 2), "dark": (24, 25, 30, 2), "carbon": (44, 46, 54, 2), "grey": (120, 124, 134, 2),
    "visor": (18, 24, 46, 2), "head": (60, 60, 68, 2), "helmet": (236, 236, 236, 255),
    "helmet_band": (245, 245, 245, 2), "helmet_low": (150, 150, 150, 255), "accent": (236, 236, 236, 255),
    "glove": (236, 236, 236, 255), "glove_palm": (132, 136, 146, 2),
}
# Uniforme da equipe: R = cor 1, G = cor 2, B = cor 3 (soma menor que 255 = mais escuro)
CREW = {
    "main": (255, 0, 0), "fold": (190, 0, 0), "main_dark": (170, 0, 0), "main_mid": (215, 0, 0),
    "stripe": (0, 255, 0), "panel": (0, 235, 0), "trim": (0, 0, 255), "dark": (0, 0, 0), "carbon": (0, 0, 0),
    "grey": (0, 90, 0), "visor": (0, 0, 0), "head": (0, 0, 0), "helmet": (0, 255, 0),
    "helmet_band": (255, 0, 0), "helmet_low": (0, 0, 255), "accent": (0, 0, 255),
    "glove": (0, 0, 255), "glove_palm": (70, 70, 70),
}


def font(size):
    for name in ("arialbd.ttf", "arial.ttf", "DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


class Chart:
    """Desenha dentro de uma região com coordenadas 0..1 (a para a direita, b para cima)."""

    def __init__(self, img, rect, pad, size):
        self.d = ImageDraw.Draw(img)
        u0, v0, u1, v1 = rect
        self.x0 = u0 * size
        self.x1 = u1 * size
        self.y0 = (1 - v1) * size
        self.y1 = (1 - v0) * size
        self.pad = pad * size
        self.size = size

    def px(self, a, b):
        return (self.x0 + self.pad + a * (self.x1 - self.x0 - 2 * self.pad),
                self.y1 - self.pad - b * (self.y1 - self.y0 - 2 * self.pad))

    def fill(self, color):
        self.d.rectangle([self.x0, self.y0, self.x1 - 1, self.y1 - 1], fill=color)

    def box(self, a0, b0, a1, b1, color):
        x0, y0 = self.px(a0, b1)
        x1, y1 = self.px(a1, b0)
        if a0 <= 0.0:
            x0 = self.x0
        if a1 >= 1.0:
            x1 = self.x1 - 1
        if b0 <= 0.0:
            y1 = self.y1 - 1
        if b1 >= 1.0:
            y0 = self.y0
        self.d.rectangle([x0, y0, x1, y1], fill=color)

    def poly(self, pts, color):
        self.d.polygon([self.px(a, b) for a, b in pts], fill=color)

    def line(self, pts, color, width):
        self.d.line([self.px(a, b) for a, b in pts], fill=color, width=max(1, int(width * self.size / 1024)))

    def aspect(self):
        """Largura / altura da região em pixels (para desenhar formas sem achatar)."""
        return (self.x1 - self.x0 - 2 * self.pad) / (self.y1 - self.y0 - 2 * self.pad)

    def star(self, a, b, r, color, points=5, turn=0.0):
        """Estrela de raio r (em fração da altura da região)."""
        k = 1.0 / self.aspect()
        pts = []
        for i in range(points * 2):
            ang = math.pi / 2 + turn + i * math.pi / points
            rr = r if i % 2 == 0 else r * 0.42
            pts.append((a + math.cos(ang) * rr * k, b + math.sin(ang) * rr))
        self.poly(pts, color)

    def blob(self, a, b, r, color, rng, lobes=9):
        """Mancha irregular (camuflagem)."""
        k = 1.0 / self.aspect()
        pts = []
        for i in range(lobes):
            ang = 2 * math.pi * i / lobes
            rr = r * rng.uniform(0.55, 1.25)
            pts.append((a + math.cos(ang) * rr * k * 1.3, b + math.sin(ang) * rr))
        self.poly(pts, color)

    def flame(self, a, base, width, height, color, lean=0.0):
        """Língua de fogo que sobe de `base` (b), com a ponta inclinada."""
        self.poly([(a - width / 2, base), (a - width * 0.42, base + height * 0.35), (a - width * 0.12 + lean, base + height * 0.62),
                   (a + lean * 1.6, base + height), (a + width * 0.16 + lean, base + height * 0.55),
                   (a + width * 0.44, base + height * 0.3), (a + width / 2, base)], color)

    def bolt(self, pts, width, color):
        """Raio em zigue-zague: uma faixa de largura `width` (em a) seguindo os pontos."""
        left = [(a - width / 2, b) for a, b in pts]
        right = [(a + width / 2, b) for a, b in reversed(pts)]
        self.poly(left + right, color)

    def folds(self, lines, color, width=2.5):
        """Vincos do tecido: traços curtos, um pouco curvos."""
        for (a0, b0, a1, b1, bend) in lines:
            mid = ((a0 + a1) / 2 - (b1 - b0) * bend, (b0 + b1) / 2 + (a1 - a0) * bend)
            self.line([(a0, b0), mid, (a1, b1)], color, width)


def paint_skin(layout, size, pal, mode, suit=None, helmet=None):
    """suit / helmet: funções (nome da região, Chart) que pintam o desenho escolhido no lugar das
    faixas e painéis padrão do macacão / do capacete (None = o padrão)."""
    img = Image.new(mode, (size, size), pal["carbon"])
    charts = {name: Chart(img, rect, layout["pad"], size) for name, rect in layout["charts"].items()}

    # --- Capacete: cor principal, faixa na altura da testa, friso e borda de baixo
    c = charts["helmet"]
    c.fill(pal["helmet"])
    if helmet:
        helmet("helmet", c)
    else:
        c.box(0.0, 0.0, 1.0, 0.2, pal["helmet_low"])
        c.box(0.0, 0.2, 1.0, 0.225, pal["helmet_band"])
        c.box(0.0, 0.66, 1.0, 0.75, pal["helmet_band"])
        c.box(0.0, 0.75, 1.0, 0.77, pal["dark"])
        c.box(0.0, 0.64, 1.0, 0.66, pal["dark"])
        c.poly([(0.32, 0.4), (0.68, 0.4), (0.7, 0.62), (0.3, 0.62)], pal["helmet_low"])
    charts["visor"].fill(pal["visor"])
    charts["visor"].box(0.0, 0.78, 1.0, 1.0, pal["dark"])
    charts["ornaments"].fill(pal["carbon"])
    charts["ornaments"].box(0.0, 0.62, 1.0, 1.0, pal["grey"])
    charts["head"].fill(pal["head"])
    charts["hans"].fill(pal["carbon"])
    charts["free_a"].fill(pal["carbon"])
    charts["free_b"].fill(pal["carbon"])

    # --- Tronco: painéis laterais, gola, cinto, zíper e faixa no peito
    for name in ("torso_front", "torso_back"):
        c = charts[name]
        c.fill(pal["main"])
        if suit:
            suit(name, c)
        else:
            c.poly([(0.0, 0.0), (0.13, 0.0), (0.2, 0.45), (0.1, 0.8), (0.0, 0.8)], pal["panel"])
            c.poly([(1.0, 0.0), (0.87, 0.0), (0.8, 0.45), (0.9, 0.8), (1.0, 0.8)], pal["panel"])
            c.box(0.0, 0.62, 1.0, 0.7, pal["stripe"])
            c.box(0.0, 0.7, 1.0, 0.715, pal["trim"])
            c.box(0.0, 0.605, 1.0, 0.62, pal["trim"])
        c.box(0.0, 0.93, 1.0, 1.0, pal["dark"])
        c.box(0.0, 0.905, 1.0, 0.93, pal["stripe"])
        c.box(0.0, 0.335, 1.0, 0.375, pal["dark"])
        # vincos: cintura (acima e abaixo do cinto), virilha e axilas
        c.folds([(0.27, 0.41, 0.40, 0.44, 0.15), (0.60, 0.44, 0.73, 0.41, 0.15), (0.30, 0.47, 0.42, 0.485, 0.1),
                 (0.58, 0.485, 0.70, 0.47, 0.1), (0.28, 0.31, 0.44, 0.285, -0.12), (0.56, 0.285, 0.72, 0.31, -0.12),
                 (0.33, 0.22, 0.46, 0.17, -0.1), (0.54, 0.17, 0.67, 0.22, -0.1),
                 (0.22, 0.80, 0.30, 0.74, 0.2), (0.78, 0.80, 0.70, 0.74, -0.2), (0.24, 0.86, 0.34, 0.82, 0.15),
                 (0.76, 0.86, 0.66, 0.82, -0.15)], pal["fold"])
    c = charts["torso_front"]
    c.line([(0.5, 0.36), (0.5, 0.93)], pal["dark"], 3)
    c.box(0.47, 0.345, 0.53, 0.365, pal["grey"])

    # --- Pernas: faixa na lateral de fora, barra e joelho reforçado; vincos na virilha, atrás do
    # joelho e no tornozelo
    for name, outer in (("leg_L", 0.75), ("leg_R", 0.25)):
        c = charts[name]
        c.fill(pal["main"])
        if suit:
            suit(name, c)
        else:
            c.box(0.36, 0.42, 0.64, 0.56, pal["main_mid"])
        c.folds([(0.30, 0.90, 0.46, 0.85, 0.12), (0.54, 0.85, 0.70, 0.90, 0.12), (0.34, 0.84, 0.47, 0.80, 0.1),
                 (0.53, 0.80, 0.66, 0.84, 0.1),
                 (0.02, 0.50, 0.20, 0.49, 0.08), (0.80, 0.49, 0.98, 0.50, 0.08), (0.03, 0.465, 0.19, 0.455, 0.08),
                 (0.81, 0.455, 0.97, 0.465, 0.08), (0.04, 0.53, 0.18, 0.525, 0.06), (0.82, 0.525, 0.96, 0.53, 0.06),
                 (0.38, 0.40, 0.62, 0.40, 0.05), (0.40, 0.585, 0.60, 0.585, -0.05),
                 (0.08, 0.14, 0.42, 0.125, 0.04), (0.58, 0.125, 0.92, 0.14, 0.04), (0.14, 0.18, 0.46, 0.17, 0.05),
                 (0.54, 0.17, 0.86, 0.18, 0.05), (0.2, 0.105, 0.8, 0.10, 0.02)], pal["fold"])
        if not suit:
            c.box(outer - 0.05, 0.0, outer + 0.05, 1.0, pal["stripe"])
            c.box(outer - 0.065, 0.0, outer - 0.05, 1.0, pal["trim"])
            c.box(outer + 0.05, 0.0, outer + 0.065, 1.0, pal["trim"])
        c.box(0.0, 0.0, 1.0, 0.07, pal["dark"])
    # --- Braços: faixa por cima, ombreira e punho; vincos na dobra do cotovelo e no punho
    for name in ("arm_L", "arm_R"):
        c = charts[name]
        c.fill(pal["main"])
        if suit:
            suit(name, c)
        c.folds([(0.555, 0.10, 0.56, 0.34, 0.1), (0.585, 0.08, 0.59, 0.36, 0.08), (0.615, 0.10, 0.62, 0.34, -0.1),
                 (0.555, 0.66, 0.56, 0.90, -0.1), (0.585, 0.64, 0.59, 0.92, -0.08), (0.615, 0.66, 0.62, 0.90, 0.1),
                 (0.83, 0.12, 0.835, 0.38, 0.06), (0.83, 0.62, 0.835, 0.88, -0.06),
                 (0.20, 0.08, 0.215, 0.30, 0.15), (0.20, 0.70, 0.215, 0.92, -0.15)], pal["fold"])
        if not suit:
            c.box(0.0, 0.42, 1.0, 0.58, pal["stripe"])
            c.box(0.0, 0.4, 1.0, 0.42, pal["trim"])
            c.box(0.0, 0.58, 1.0, 0.6, pal["trim"])
            c.box(0.0, 0.0, 0.14, 1.0, pal["main_dark"])
        c.box(0.9, 0.0, 1.0, 1.0, pal["dark"])
    # --- Luvas: dorso e dedos na cor do jogador (pretas, sumiam contra o volante preto na
    # câmera do piloto), reforço escuro nos nós dos dedos, palma cinza e punho claro
    # (o pulso fica em 0,62 da altura do retângulo nos dois pilotos: abaixo a mão, acima o punho.
    # O punho é pintado igual no dorso e na palma: a costura entre os dois não aparece nele)
    for sd in "LR":
        c = charts["glove_%s_back" % sd]
        c.fill(pal["glove"])
        c.box(0.12, 0.28, 0.88, 0.36, pal["dark"])
        c = charts["glove_%s_palm" % sd]
        c.fill(pal["glove_palm"])
        c.box(0.25, 0.22, 0.75, 0.46, pal["carbon"])
        c.box(0.0, 0.6, 1.0, 1.0, pal["glove"])
        for face in ("back", "palm"):
            c = charts["glove_%s_%s" % (sd, face)]
            c.box(0.0, 0.86, 1.0, 1.0, pal["stripe"])
            c.box(0.0, 0.835, 1.0, 0.86, pal["dark"])
    # --- Botas: escuras, faixa com a cor principal e sola clara
    for sd in "LR":
        for face in ("out", "in"):
            c = charts["boot_%s_%s" % (sd, face)]
            c.fill(pal["dark"])
            c.box(0.0, 0.42, 1.0, 0.6, pal["accent"])
            c.box(0.0, 0.0, 1.0, 0.12, pal["stripe"])
    return img


# ---------------------------------------------------------------------------
# Desenhos do macacão e do capacete (máscaras: R = cor do macacão/capacete, G = cor 2, B = cor 3)
# ---------------------------------------------------------------------------
R1 = (255, 0, 0)
G2 = (0, 255, 0)
B3 = (0, 0, 255)
DARK = (0, 0, 0)
# Mesmas regiões da equipe; as luvas e botas seguem a cor do macacão
DESIGN = {
    "main": R1, "fold": (196, 0, 0), "main_dark": (175, 0, 0), "main_mid": (225, 0, 0),
    "stripe": G2, "panel": DARK, "trim": B3, "dark": DARK, "carbon": DARK,
    "grey": (70, 70, 70), "visor": DARK, "head": DARK, "helmet": R1,
    "helmet_band": G2, "helmet_low": B3, "accent": B3,
    "glove": R1, "glove_palm": (70, 70, 70),
}


def _side(name, a):
    """+1 no lado esquerdo do piloto, -1 no direito (o tronco de frente e de costas têm o eixo
    invertido; pernas e braços são um lado inteiro)."""
    if name == "torso_front":
        return 1 if a > 0.5 else -1
    if name == "torso_back":
        return 1 if a < 0.5 else -1
    return 1 if name.endswith("_L") else -1


def suit_stripes(name, c):
    if name.startswith("torso"):
        for a in (0.40, 0.60):
            c.box(a - 0.05, 0.0, a + 0.05, 1.0, G2)
            c.box(a - 0.065, 0.0, a - 0.05, 1.0, B3)
            c.box(a + 0.05, 0.0, a + 0.065, 1.0, B3)
    elif name.startswith("leg"):
        outer = 0.75 if name.endswith("L") else 0.25
        c.box(outer - 0.09, 0.0, outer + 0.09, 1.0, G2)
        c.box(outer - 0.115, 0.0, outer - 0.09, 1.0, B3)
        c.box(outer + 0.09, 0.0, outer + 0.115, 1.0, B3)
    else:
        c.box(0.0, 0.38, 1.0, 0.62, G2)
        c.box(0.0, 0.35, 1.0, 0.38, B3)
        c.box(0.0, 0.62, 1.0, 0.65, B3)


def suit_split(name, c):
    if name.startswith("torso"):
        half = (0.5, 1.0) if _side(name, 0.75) > 0 else (0.0, 0.5)
        c.box(half[0], 0.0, half[1], 1.0, G2)
        c.box(0.485, 0.0, 0.515, 1.0, B3)
    elif _side(name, 0.0) > 0:
        c.fill(G2)
        c.box(0.0, 0.47, 1.0, 0.53, B3) if name.startswith("arm") else c.box(0.72, 0.0, 0.78, 1.0, B3)
    else:
        c.box(0.0, 0.47, 1.0, 0.53, B3) if name.startswith("arm") else c.box(0.22, 0.0, 0.28, 1.0, B3)


def suit_chevron(name, c):
    def vee(a0, a1, b, depth, thick, color):
        mid = (a0 + a1) / 2
        c.poly([(a0, b), (mid, b - depth), (a1, b), (a1, b - thick), (mid, b - depth - thick), (a0, b - thick)], color)
    if name.startswith("torso"):
        for k, b in enumerate((0.88, 0.76, 0.64)):
            vee(0.14, 0.86, b, 0.16, 0.075, G2 if k != 1 else B3)
    elif name.startswith("leg"):
        for k, b in enumerate((0.62, 0.52)):
            vee(0.0, 1.0, b, 0.07, 0.045, G2 if k == 0 else B3)
    else:
        # (no braço a região corre do ombro para o punho: as flechas apontam para a mão)
        for k, a in enumerate((0.22, 0.34)):
            col = G2 if k == 0 else B3
            c.poly([(a, 0.0), (a + 0.1, 0.5), (a, 1.0), (a + 0.07, 1.0), (a + 0.17, 0.5), (a + 0.07, 0.0)], col)


def suit_flames(name, c):
    rng = random.Random(7 + sum(map(ord, name)))
    if name.startswith("arm"):
        # do punho (a = 0,9) para o cotovelo
        for k in range(7):
            b = (k + 0.5) / 7
            length = rng.uniform(0.2, 0.38)
            c.poly([(0.9, b - 0.085), (0.9 - length * 0.4, b - 0.05), (0.9 - length, b + rng.uniform(-0.03, 0.03)),
                    (0.9 - length * 0.45, b + 0.05), (0.9, b + 0.085)], G2)
            c.poly([(0.9, b - 0.045), (0.9 - length * 0.55, b), (0.9, b + 0.045)], B3)
        return
    base = 0.07 if name.startswith("leg") else 0.0
    top = 0.36 if name.startswith("leg") else 0.30
    n = 6
    for k in range(n):
        a = (k + 0.5) / n
        h = top * rng.uniform(0.7, 1.15)
        c.flame(a, base, 1.25 / n, h, G2, rng.uniform(-0.03, 0.03))
    for k in range(n):
        a = (k + 0.5) / n
        c.flame(a, base, 0.7 / n, top * rng.uniform(0.35, 0.6), B3, rng.uniform(-0.02, 0.02))


def suit_stars(name, c):
    rng = random.Random(21 + sum(map(ord, name)))
    n = 9 if name.startswith("torso") else 7
    for k in range(n):
        a, b = rng.uniform(0.08, 0.86 if name.startswith("arm") else 0.92), rng.uniform(0.1, 0.9)
        big = k % 3 == 0
        c.star(a, b, 0.075 if big else 0.042, G2 if k % 2 == 0 else B3, turn=rng.uniform(-0.4, 0.4))


def suit_camo(name, c):
    rng = random.Random(33 + sum(map(ord, name)))
    for k in range(26):
        c.blob(rng.uniform(0.0, 1.0), rng.uniform(0.0, 1.0), rng.uniform(0.05, 0.11), G2 if k % 2 == 0 else B3, rng)
    for k in range(8):
        c.blob(rng.uniform(0.0, 1.0), rng.uniform(0.0, 1.0), rng.uniform(0.04, 0.07), DARK, rng)


def suit_checker(name, c):
    def checks(a0, a1, b0, b1, cols, rows):
        for i in range(cols):
            for j in range(rows):
                if (i + j) % 2 == 0:
                    c.box(a0 + (a1 - a0) * i / cols, b0 + (b1 - b0) * j / rows,
                          a0 + (a1 - a0) * (i + 1) / cols, b0 + (b1 - b0) * (j + 1) / rows, G2)
                else:
                    c.box(a0 + (a1 - a0) * i / cols, b0 + (b1 - b0) * j / rows,
                          a0 + (a1 - a0) * (i + 1) / cols, b0 + (b1 - b0) * (j + 1) / rows, DARK)
    if name.startswith("torso"):
        checks(0.0, 1.0, 0.52, 0.72, 16, 4)
        c.box(0.0, 0.72, 1.0, 0.74, B3)
        c.box(0.0, 0.50, 1.0, 0.52, B3)
    elif name.startswith("leg"):
        outer = 0.75 if name.endswith("L") else 0.25
        checks(outer - 0.12, outer + 0.12, 0.07, 1.0, 3, 22)
        c.box(outer - 0.14, 0.0, outer - 0.12, 1.0, B3)
        c.box(outer + 0.12, 0.0, outer + 0.14, 1.0, B3)
    else:
        checks(0.0, 0.9, 0.38, 0.62, 16, 3)
        c.box(0.0, 0.35, 0.9, 0.38, B3)
        c.box(0.0, 0.62, 0.9, 0.65, B3)


def suit_lightning(name, c):
    if name.startswith("torso"):
        sgn = 1 if name == "torso_front" else -1
        pts = [(0.5 - 0.30 * sgn, 0.92), (0.5 - 0.02 * sgn, 0.66), (0.5 - 0.16 * sgn, 0.62), (0.5 + 0.16 * sgn, 0.36),
               (0.5 + 0.03 * sgn, 0.34), (0.5 + 0.30 * sgn, 0.06)]
        c.bolt(pts, 0.20, B3)
        c.bolt(pts, 0.13, G2)
    elif name.startswith("leg"):
        pts = [(0.30, 0.95), (0.56, 0.70), (0.42, 0.66), (0.66, 0.42), (0.50, 0.38), (0.70, 0.10)]
        c.bolt(pts, 0.26, B3)
        c.bolt(pts, 0.17, G2)
    else:
        pts = [(0.14, 0.30), (0.36, 0.60), (0.40, 0.42), (0.62, 0.68), (0.66, 0.50), (0.88, 0.62)]
        c.poly([(a, b - 0.13) for a, b in pts] + [(a, b + 0.13) for a, b in reversed(pts)], B3)
        c.poly([(a, b - 0.08) for a, b in pts] + [(a, b + 0.08) for a, b in reversed(pts)], G2)


def suit_stealth(name, c):
    """Quase todo escuro, com filetes na cor do macacão e detalhes na cor 2."""
    c.fill(DARK)
    if name.startswith("torso"):
        for a in (0.30, 0.70):
            c.box(a - 0.012, 0.0, a + 0.012, 1.0, R1)
        c.box(0.0, 0.66, 1.0, 0.685, G2)
        c.poly([(0.40, 0.86), (0.60, 0.86), (0.5, 0.74)], R1)
    elif name.startswith("leg"):
        outer = 0.75 if name.endswith("L") else 0.25
        c.box(outer - 0.015, 0.0, outer + 0.015, 1.0, R1)
        c.box(0.0, 0.46, 1.0, 0.50, G2)
    else:
        c.box(0.0, 0.485, 0.9, 0.515, R1)
        c.box(0.14, 0.0, 0.17, 1.0, G2)


SUIT_DESIGNS = {"stripes": suit_stripes, "split": suit_split, "chevron": suit_chevron, "flames": suit_flames,
                "stars": suit_stars, "camo": suit_camo, "checker": suit_checker, "lightning": suit_lightning,
                "stealth": suit_stealth}


# Capacete: a = volta (0 e 1 na nuca, 0,5 na frente), b = altura (o topo em cima)
def helmet_stripe(_name, c):
    for a0, a1 in ((0.42, 0.58), (0.0, 0.08), (0.92, 1.0)):
        c.box(a0, 0.0, a1, 1.0, G2)
    for a0, a1 in ((0.40, 0.42), (0.58, 0.60), (0.08, 0.10), (0.90, 0.92)):
        c.box(a0, 0.0, a1, 1.0, B3)
    c.box(0.0, 0.0, 1.0, 0.12, DARK)


def helmet_halves(_name, c):
    c.box(0.5, 0.0, 1.0, 1.0, G2)
    c.box(0.485, 0.0, 0.515, 1.0, B3)
    c.box(0.0, 0.0, 0.015, 1.0, B3)
    c.box(0.985, 0.0, 1.0, 1.0, B3)
    c.box(0.0, 0.0, 1.0, 0.1, DARK)


def helmet_flames(_name, c):
    rng = random.Random(51)
    n = 12
    for k in range(n):
        c.flame((k + 0.5) / n, 0.0, 1.3 / n, rng.uniform(0.5, 0.78), G2, rng.uniform(-0.012, 0.012))
    for k in range(n):
        c.flame((k + 0.5) / n, 0.0, 0.7 / n, rng.uniform(0.25, 0.42), B3, rng.uniform(-0.008, 0.008))


def helmet_stars(_name, c):
    rng = random.Random(57)
    c.box(0.0, 0.0, 1.0, 0.16, B3)
    for k in range(16):
        c.star((k + 0.5) / 16 + rng.uniform(-0.015, 0.015), rng.uniform(0.28, 0.9), 0.085 if k % 4 == 0 else 0.05,
               G2 if k % 2 == 0 else B3, turn=rng.uniform(-0.4, 0.4))


def helmet_checker(_name, c):
    cols, rows = 24, 3
    for i in range(cols):
        for j in range(rows):
            c.box(i / cols, 0.42 + 0.3 * j / rows, (i + 1) / cols, 0.42 + 0.3 * (j + 1) / rows, G2 if (i + j) % 2 == 0 else DARK)
    c.box(0.0, 0.72, 1.0, 0.75, B3)
    c.box(0.0, 0.39, 1.0, 0.42, B3)
    c.box(0.0, 0.0, 1.0, 0.14, B3)


def helmet_rings(_name, c):
    c.box(0.0, 0.0, 1.0, 0.18, G2)
    c.box(0.0, 0.18, 1.0, 0.22, B3)
    c.box(0.0, 0.52, 1.0, 0.66, G2)
    c.box(0.0, 0.66, 1.0, 0.70, B3)
    c.box(0.0, 0.48, 1.0, 0.52, B3)
    c.box(0.0, 0.88, 1.0, 1.0, G2)


def helmet_lightning(_name, c):
    n = 10
    pts = []
    for k in range(n * 2 + 1):
        pts.append((k / (n * 2), 0.62 if k % 2 == 0 else 0.44))
    c.poly([(a, b + 0.13) for a, b in pts] + [(a, b - 0.13) for a, b in reversed(pts)], B3)
    c.poly([(a, b + 0.085) for a, b in pts] + [(a, b - 0.085) for a, b in reversed(pts)], G2)
    c.box(0.0, 0.0, 1.0, 0.12, DARK)


def helmet_rays(_name, c):
    """Gomos que descem do topo, alternando as cores."""
    n = 12
    for k in range(n):
        a = (k + 0.5) / n
        c.poly([(a - 0.5 / n, 1.0), (a + 0.5 / n, 1.0), (a + 0.12 / n, 0.2), (a - 0.12 / n, 0.2)], G2 if k % 2 == 0 else B3)
    c.box(0.0, 0.0, 1.0, 0.16, DARK)
    c.box(0.0, 0.16, 1.0, 0.2, G2)


HELMET_DESIGNS = {"stripe": helmet_stripe, "halves": helmet_halves, "flames": helmet_flames, "stars": helmet_stars,
                  "checker": helmet_checker, "rings": helmet_rings, "lightning": helmet_lightning, "rays": helmet_rays}


def paint_template(layout):
    colors = [(52, 60, 78), (60, 52, 78), (50, 70, 70), (74, 62, 52), (56, 70, 54), (72, 54, 62)]
    img = Image.new("RGBA", (SIZE, SIZE), (30, 32, 40, 255))
    d = ImageDraw.Draw(img)
    for k, (name, (u0, v0, u1, v1)) in enumerate(layout["charts"].items()):
        d.rectangle([u0 * SIZE, (1 - v1) * SIZE, u1 * SIZE - 1, (1 - v0) * SIZE - 1], fill=(*colors[k % len(colors)], 255),
                    outline=(230, 230, 240, 255), width=2)
    for who, color in (("guy", (90, 220, 240, 255)), ("girl", (255, 130, 190, 255))):
        for tris in layout["models"].get(who, {}).values():
            for tri in tris:
                pts = [(u * SIZE, (1 - v) * SIZE) for u, v in tri]
                d.line(pts + [pts[0]], fill=color, width=1)
    c = Chart(img, layout["charts"]["helmet"], layout["pad"], SIZE)
    for a, text in ((0.0, "NUCA"), (0.25, "LADO DIREITO"), (0.5, "FRENTE"), (0.75, "LADO ESQUERDO"), (1.0, "NUCA")):
        c.line([(a, 0.0), (a, 1.0)], (255, 220, 80, 255), 1)
        x, y = c.px(a, 0.08)
        d.text((min(max(x - 40, c.x0 + 6), c.x1 - 150), y), text, fill=(255, 220, 80, 255), font=font(20))
    f = font(22)
    for name, (u0, v0, u1, v1) in layout["charts"].items():
        d.text((u0 * SIZE + 10, (1 - v1) * SIZE + 8), LABELS[name], fill=(255, 255, 255, 255), font=f,
               stroke_width=3, stroke_fill=(0, 0, 0, 255))
    return img


def main():
    with open(LAYOUT, encoding="utf-8") as f:
        layout = json.load(f)
    os.makedirs(OUT, exist_ok=True)
    paint_skin(layout, SKIN_SIZE, DEFAULT, "RGBA").save(os.path.join(OUT, "skin_default.png"))
    paint_skin(layout, SKIN_SIZE, CREW, "RGB").save(os.path.join(OUT, "skin_crew.png"))
    paint_template(layout).save(os.path.join(OUT, "skin_template.png"))
    print("assets/driver/skin_default.png, skin_crew.png, skin_template.png")
    designs = os.path.join(OUT, "designs")
    os.makedirs(designs, exist_ok=True)
    for name, fn in SUIT_DESIGNS.items():
        paint_skin(layout, SKIN_SIZE, DESIGN, "RGB", suit=fn).save(os.path.join(designs, "suit_%s.png" % name))
    for name, fn in HELMET_DESIGNS.items():
        paint_skin(layout, SKIN_SIZE, DESIGN, "RGB", helmet=fn).save(os.path.join(designs, "helmet_%s.png" % name))
    print("assets/driver/designs/: %d macacões, %d capacetes" % (len(SUIT_DESIGNS), len(HELMET_DESIGNS)))


if __name__ == "__main__":
    main()
