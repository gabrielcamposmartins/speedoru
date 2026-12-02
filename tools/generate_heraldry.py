"""Gera o brasão do Circuito Vale Real (pista medieval): o leão rampante e o atlas de panos heráldicos.

Saída (assets/track/vale_real/):
  lion.png             o leão rampante com coroa (branco, com alfa), 512x512: o emblema das bandeiras
                       (royal_banner.gdshader pinta de ouro), dos escudos e do atlas
  heraldry_atlas.png   o atlas de anúncios (assets/track/ads/ad_atlas.png) com um pano de brasão no
                       lugar de cada marca (mesmo arranjo: 16 células de 512x128 em cima) e as placas
                       de baixo (frenagem, setas, boxes) como estão: nesta pista TrackMaterials.ads()
                       usa este atlas

Rodar:  python tools/generate_heraldry.py [--debug pasta]
"""

import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "track", "vale_real")
ADS = os.path.join(HERE, "..", "assets", "track", "ads", "ad_atlas.png")

RED = (176, 24, 30)
RED_DARK = (128, 14, 22)
PURPLE = (96, 38, 150)
PURPLE_DARK = (64, 22, 106)
GOLD = (250, 200, 52)
GOLD_DARK = (196, 140, 24)
CREAM = (244, 232, 200)


# ---------------------------------------------------------------------------
# Leão rampante (coordenadas numa grade de 100x100, y para baixo, olhando para a esquerda)
# ---------------------------------------------------------------------------
def bezier(p0, p1, p2, p3, n=40):
    out = []
    for k in range(n + 1):
        t = k / n
        a = (1 - t) ** 3
        b = 3 * (1 - t) ** 2 * t
        c = 3 * (1 - t) * t ** 2
        d = t ** 3
        out.append((a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0], a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1]))
    return out


def lion(size=512):
    scale = 4
    s = size * scale / 100.0
    img = Image.new("L", (size * scale, size * scale), 0)
    d = ImageDraw.Draw(img)

    def P(p):
        return (p[0] * s, p[1] * s)

    def limb(pts, w0, w1):
        """Membro: curva grossa (discos ao longo dela), da largura w0 até w1."""
        n = len(pts)
        for k, p in enumerate(pts):
            w = (w0 + (w1 - w0) * k / max(n - 1, 1)) * 0.5
            x, y = P(p)
            d.ellipse([x - w * s, y - w * s, x + w * s, y + w * s], fill=255)

    def poly(pts):
        d.polygon([P(p) for p in pts], fill=255)

    def paw(c, ang, r=3.6):
        """Pata: disco com três garras apontando no ângulo ang (graus)."""
        x, y = P(c)
        d.ellipse([x - r * s, y - r * s, x + r * s, y + r * s], fill=255)
        for off in (-28, 0, 28):
            a = math.radians(ang + off)
            b = math.radians(ang + off + 90)
            tip = (c[0] + math.cos(a) * (r + 3.4), c[1] + math.sin(a) * (r + 3.4))
            w = 1.1
            poly([(c[0] + math.cos(a) * r * 0.5 + math.cos(b) * w, c[1] + math.sin(a) * r * 0.5 + math.sin(b) * w), tip,
                  (c[0] + math.cos(a) * r * 0.5 - math.cos(b) * w, c[1] + math.sin(a) * r * 0.5 - math.sin(b) * w)])

    # Tronco: do quadril (embaixo, à direita) ao peito (em cima, à esquerda), afinando na cintura
    limb(bezier((63, 66), (60, 56), (52, 48), (45, 38)), 17, 19)
    limb(bezier((60, 62), (57, 55), (52, 50), (48, 44)), 13, 12)
    # Juba: tufos em volta do pescoço e do peito
    for k in range(11):
        a = math.radians(-150 + k * 27)
        c = (43 + math.cos(a) * 9.0, 30 + math.sin(a) * 10.0)
        tip = (43 + math.cos(a) * 19.5, 30 + math.sin(a) * 19.5 + 2.0)
        b = a + math.pi / 2
        poly([(c[0] + math.cos(b) * 4.6, c[1] + math.sin(b) * 4.6), tip, (c[0] - math.cos(b) * 4.6, c[1] - math.sin(b) * 4.6)])
    x, y = P((43, 31))
    d.ellipse([x - 12.5 * s, y - 13 * s, x + 12.5 * s, y + 13 * s], fill=255)
    # Cabeça, focinho com a boca aberta, orelha
    x, y = P((33.5, 20.5))
    d.ellipse([x - 8.6 * s, y - 8.2 * s, x + 8.6 * s, y + 8.2 * s], fill=255)
    poly([(30, 14), (17.5, 16.5), (16.5, 20.2), (27, 22.5)])       # maxila
    poly([(28, 24.5), (19.5, 25.6), (20.5, 29.2), (31, 30)])       # mandíbula
    poly([(18.2, 20.0), (15.0, 23.6), (20.2, 21.6)])               # presa
    poly([(24.5, 22.2), (13.0, 27.5), (25.5, 25.2)])               # língua
    poly([(36, 13.5), (40.5, 6.0), (43.5, 14.5)])                  # orelha
    # Coroa
    poly([(24.5, 13.2), (22.8, 3.2), (27.6, 8.4), (30.8, 1.2), (33.6, 7.8), (38.6, 2.6), (37.6, 12.6)])
    # Patas da frente (erguidas para a esquerda)
    limb(bezier((40, 34), (32, 34), (25, 31), (15.5, 31.5)), 8.5, 5.6)
    paw((14.0, 31.5), 190)
    limb(bezier((43, 45), (35, 49), (27, 49), (18.5, 45.5)), 8.5, 5.6)
    paw((17.0, 45.0), 200)
    # Patas de trás: uma no chão, a outra erguida para a frente
    limb(bezier((63, 68), (68, 78), (58, 82), (58, 91)), 11, 6.2)
    limb(bezier((58, 91), (56, 93), (52, 93.5), (48, 93.5)), 6.2, 5.6)
    paw((46.0, 93.5), 180)
    limb(bezier((57, 66), (48, 70), (42, 66), (33, 70)), 10.5, 5.8)
    paw((31.0, 70.6), 185)
    # Cauda em S com o tufo na ponta
    limb(bezier((69, 66), (84, 70), (90, 54), (80, 44)), 4.6, 3.6)
    limb(bezier((80, 44), (70, 34), (78, 22), (88, 20)), 3.6, 3.0)
    for a_deg in (-70, -30, 10, 50):
        a = math.radians(a_deg)
        b = a + math.pi / 2
        c = (88.5, 19.5)
        tip = (c[0] + math.cos(a) * 9.5, c[1] + math.sin(a) * 9.5)
        poly([(c[0] + math.cos(b) * 2.6, c[1] + math.sin(b) * 2.6), tip, (c[0] - math.cos(b) * 2.6, c[1] - math.sin(b) * 2.6)])
    x, y = P((88.5, 19.5))
    d.ellipse([x - 3.4 * s, y - 3.4 * s, x + 3.4 * s, y + 3.4 * s], fill=255)
    # Olho (vazado)
    x, y = P((31.0, 18.6))
    d.ellipse([x - 1.25 * s, y - 1.1 * s, x + 1.25 * s, y + 1.1 * s], fill=0)
    mask = img.resize((size, size), Image.LANCZOS)
    out = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    out.putalpha(mask)
    return out


# ---------------------------------------------------------------------------
# Atlas de panos
# ---------------------------------------------------------------------------
def tinted(emblem, color, height):
    w = int(round(emblem.width * height / emblem.height))
    e = emblem.resize((w, height), Image.LANCZOS)
    solid = Image.new("RGBA", e.size, color + (255,))
    solid.putalpha(e.getchannel("A"))
    return solid


def fleur(d, cx, cy, r, color):
    """Flor-de-lis simples: pétala do meio, duas de lado e a faixa."""
    d.polygon([(cx, cy - r), (cx + r * 0.32, cy - r * 0.2), (cx + r * 0.16, cy + r * 0.45), (cx, cy + r * 0.9),
               (cx - r * 0.16, cy + r * 0.45), (cx - r * 0.32, cy - r * 0.2)], fill=color)
    for sg in (-1, 1):
        d.polygon([(cx + sg * r * 0.2, cy + r * 0.3), (cx + sg * r * 0.75, cy - r * 0.45), (cx + sg * r * 0.95, cy + r * 0.05),
                   (cx + sg * r * 0.55, cy + r * 0.45)], fill=color)
    d.rectangle([cx - r * 0.5, cy + r * 0.28, cx + r * 0.5, cy + r * 0.48], fill=color)


def cloth(index, emblem):
    """Um pano de 512x128: fundo (vermelho ou roxo), barra dourada em cima e embaixo e o desenho."""
    w, h = 512, 128
    # Vermelho e roxo alternando, trocados de uma fileira do atlas para a outra
    field, dark = (RED, RED_DARK) if (index + index // 4) % 2 == 0 else (PURPLE, PURPLE_DARK)
    img = Image.new("RGBA", (w, h), field + (255,))
    d = ImageDraw.Draw(img)
    style = index % 8
    if style in (1, 5):
        # Losangos em dois tons
        step = 32
        for k in range(-2, w // step + 3):
            for j in range(-1, h // step + 2):
                if (k + j) % 2 == 0:
                    cx, cy = k * step, j * step
                    d.polygon([(cx, cy - step), (cx + step, cy), (cx, cy + step), (cx - step, cy)], fill=dark)
    elif style in (2, 6):
        # Faixas verticais (palas) ouro e fundo nas pontas
        for x0 in (0, 56, w - 112, w - 56):
            d.rectangle([x0, 0, x0 + 28, h], fill=GOLD)
    elif style in (3, 7):
        # Asnas (chevrons) douradas apontando para o meio
        for k in range(3):
            for sg in (-1, 1):
                x0 = w // 2 + sg * (150 + k * 34)
                d.polygon([(x0, 14), (x0 - sg * 30, h // 2), (x0, h - 14), (x0 + sg * 14, h - 14),
                           (x0 - sg * 16, h // 2), (x0 + sg * 14, 14)], fill=GOLD if k != 1 else CREAM)
    d.rectangle([0, 0, w, 9], fill=GOLD)
    d.rectangle([0, h - 10, w, h], fill=GOLD)
    d.rectangle([0, 9, w, 12], fill=GOLD_DARK)
    d.rectangle([0, h - 13, w, h - 10], fill=GOLD_DARK)
    # Desenho do meio: leões (um ou três), flores-de-lis ou coroa
    if style in (0, 4, 2, 6):
        lions = 1 if style in (2, 6) else 3
        e = tinted(emblem, GOLD, 100)
        gap = 150
        for k in range(lions):
            x = w // 2 - e.width // 2 + int((k - (lions - 1) / 2.0) * gap)
            img.alpha_composite(e, (x, 14))
        if lions == 1:
            for sg in (-1, 1):
                fleur(d, w // 2 + sg * 120, h // 2, 34, GOLD)
    elif style in (1, 5):
        e = tinted(emblem, GOLD, 100)
        for sg in (-1, 1):
            img.alpha_composite(e, (w // 2 - e.width // 2 + sg * 130, 14))
        fleur(d, w // 2, h // 2, 40, GOLD)
    else:
        e = tinted(emblem, GOLD, 100)
        img.alpha_composite(e, (w // 2 - e.width // 2, 14))
    return img.convert("RGB")


def main():
    debug = sys.argv[sys.argv.index("--debug") + 1] if "--debug" in sys.argv else None
    os.makedirs(OUT, exist_ok=True)
    emblem = lion(512)
    emblem.save(os.path.join(OUT, "lion.png"))
    atlas = Image.open(ADS).convert("RGB")
    for k in range(16):
        atlas.paste(cloth(k, emblem), ((k % 4) * 512, (k // 4) * 128))
    atlas.save(os.path.join(OUT, "heraldry_atlas.png"))
    print("lion.png e heraldry_atlas.png gerados")
    if debug:
        os.makedirs(debug, exist_ok=True)
        prev = Image.new("RGB", (512, 512), RED)
        prev.paste(tinted(emblem, GOLD, 512), (0, 0), emblem.getchannel("A"))
        prev.save(os.path.join(debug, "lion_preview.png"))
        atlas.resize((1024, 512), Image.LANCZOS).save(os.path.join(debug, "heraldry_preview.png"))


if __name__ == "__main__":
    main()
