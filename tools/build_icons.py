"""Ícones do Speedoru: arte gerada por IA, montada em sprite sheets que o jogo usa.

Folhas (assets/ui/icons/<folha>.png):
  perfil_icones   ícones do card de jogador (itens "icon" do ShopCatalog), coloridos
  perfil_banners  banners do card de jogador (itens "banner"), faixas 4:1 opacas
  loja            auras, efeitos extras, sons do pedir passagem (o pisca, a Sirene, as buzinas),
                  brilho do boost/neon (em cinza, o jogo tinge), emblemas das roletas, ticket e créditos
  abas            pictogramas brancos das abas do Estúdio e da Galeria (o jogo tinge com a cor do
                  tema ou com a cor equipada)

O índice de cada folha (posição de cada id) vai para scripts/ui/icon_sheets.gd, gerado aqui; quem
desenha é scripts/ui/icon_atlas.gd. Sem a folha (ou sem o id nela) o jogo volta ao desenho em
código de antes.

Passos:
  python tools/build_icons.py status
  python tools/build_icons.py gerar  [--folha F] [--id ID ...] [--refazer] [--paralelo 4]
  python tools/build_icons.py folhas            # monta as folhas + icon_sheets.gd + .import
  python tools/build_icons.py contato           # folhas de contato com os nomes (build/icones/)

As imagens originais ficam em tools/data/icons/src/<folha>/<id>.png (fora do git: refazer custa
chamadas à API), com o pedido e o modelo em <id>.json. A chave da OpenAI é procurada como na
ferramenta dos engenheiros (variável de ambiente, variável de usuário, assets-pipeline/.env) e
nunca é impressa nem gravada.
"""
from __future__ import annotations

import argparse
import base64
import io
import json
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_engineer as be  # noqa: E402  (chaves, HTTP e o modelo de imagem de sempre)

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "tools" / "data" / "icons" / "src"
OUT = ROOT / "assets" / "ui" / "icons"
INDEX = ROOT / "scripts" / "ui" / "icon_sheets.gd"
CONTACT = ROOT / "build" / "icones"

GAP = 8   # pixels entre células (com as bordas estendidas nos banners: o mipmap não mistura vizinhos)

# ─────────────────────────────────────────────────────────────── estilo

COLOR_STYLE = (
    "A single game UI icon for Speedoru, an anime-style formula racing game. Polished cel-shaded anime "
    "game art: bold clean readable silhouette, thick dark navy outline, vibrant saturated colors, soft neon "
    "rim glow, glossy highlights, slight three-quarter depth. The subject is centered and fills about 80% "
    "of the square canvas, completely inside the frame with empty margin on every side. Transparent "
    "background: no backdrop, no circle badge, no frame, no ground shadow. It must read clearly when shown "
    "as small as 64 pixels. No text, no letters, no numbers, no logos, no watermark. Original design, not "
    "from any existing franchise or brand."
)
GRAY_STYLE = (
    "A single game UI icon for Speedoru, an anime-style formula racing game, rendered ONLY in white and "
    "light gray tones (no hue at all) so the game can tint it with any color. Glowing, luminous, soft "
    "bloom, clean cel-shaded shapes. Centered, filling about 80% of the square canvas, completely inside "
    "the frame. Transparent background, no backdrop, no frame. No text, no letters, no numbers, no logos."
)
GLYPH_STYLE = (
    "A single flat user-interface pictogram. Solid pure white (#FFFFFF) shapes only, one single color, on "
    "a fully transparent background. Bold, simple, geometric, thick strokes and filled shapes, readable "
    "at 24 pixels, in the style of a modern racing game menu icon set. Centered, filling about 75% of the "
    "square canvas, with margin on every side. No other colors, no gradient, no outline of another color, "
    "no shadow, no text, no letters, no numbers."
)
BANNER_STYLE = (
    "A wide decorative background banner for a player profile card in Speedoru, an anime-style racing "
    "game. The image will be cropped to a thin horizontal 4:1 strip through its vertical middle, so the "
    "interesting detail spreads across the full width along the middle band and nothing important sits at "
    "the top or bottom. The left third is calmer and a bit darker so white text can sit on top of it. Rich "
    "anime background art, cel shading, neon highlights, high contrast but not busy. Fills the entire "
    "canvas edge to edge, fully opaque. No text, no letters, no numbers, no logos, no people, no "
    "characters, no cars."
)
RARITY = ["", "", " Add a little extra sparkle.",
          " Epic rarity: richer detail and a violet magical glow.",
          " Legendary rarity: ornate, golden accents and a radiant aura."]

# ─────────────────────────────────────────────────────────────── conteúdo
# (id, descrição, raridade 0-4) — os ids são os "art" do ShopCatalog / os ids de CarParticles,
# das abas do Estúdio etc.

PROFILE_ICONS = [
    ("helmet", "a sleek racing helmet seen from the front-side, dark visor with a cyan reflection, red and white livery stripes", 0),
    ("star", "a chunky golden five-pointed star with a smaller bright inner star, cute and shiny", 0),
    ("bolt", "a cyan lightning bolt crackling with electric energy", 0),
    ("moon", "a pale golden crescent moon with a tiny four-pointed sparkle beside it", 1),
    ("cat", "a cute pink cat face with big anime eyes and pointy ears", 1),
    ("sakura", "a pink cherry blossom flower with five petals and two small falling petals", 2),
    ("comet", "a blazing comet with a long cyan-and-violet tail streaking diagonally", 2),
    ("ghost", "a cute mischievous little ghost with a wavy tail, glowing lavender, sticking its tongue out", 3),
    ("gem", "a brilliant faceted diamond gem with prismatic rainbow refractions", 4),
    ("tyre", "a racing slick tyre with a red sidewall stripe, seen at an angle, its tread glowing hot", 0),
    ("flag", "a waving black-and-white checkered racing flag on a short pole", 0),
    ("wrench", "a chrome wrench crossed with a screwdriver, mechanic tools", 1),
    ("flame", "a stylized orange-red fire flame with a bright yellow core", 1),
    ("trophy", "a golden racing trophy cup with two handles on a dark base", 2),
    ("skull", "a cartoon skull wearing a racing visor, edgy but friendly, white bone with red accents", 2),
    ("crown", "an ornate golden crown set with red and blue jewels", 3),
    ("dragon_eye", "a fierce dragon eye with a glowing amber slit pupil, framed by dark red scales and small flames", 4),
]

PROFILE_BANNERS = [
    ("grid", "a retro synthwave neon grid floor receding to a glowing horizon under a dark purple sky", 0),
    ("stripes", "bold diagonal neon stripes in violet and magenta over deep indigo, sleek and graphic", 0),
    ("waves", "stylized ocean waves at night in teal and cyan with glowing foam lines", 1),
    ("city", "a neon city skyline at night with glowing windows and pink and cyan signs without any readable writing", 2),
    ("stars", "a deep blue night sky full of twinkling stars and a soft milky way band", 2),
    ("sakura", "a shower of pink cherry blossom petals drifting over a soft dusk sky, blossoming branches at the edges", 3),
    ("aurora", "vivid aurora borealis ribbons in green, cyan and magenta over a dark snowy horizon", 4),
    ("checker", "a bold black-and-white checkered racing pattern bending in perspective with red accents", 0),
    ("speed", "dynamic anime speed lines rushing horizontally in orange and white over dark red", 1),
    ("carbon", "close-up woven carbon fiber texture with a glossy diagonal highlight and one thin red pinstripe", 1),
    ("sunset", "a racing circuit straight at sunset, orange and purple sky, the sun on the horizon, silhouettes of grandstands", 2),
    ("scales", "glittering dragon scales in crimson and gold, overlapping in rows", 3),
    ("flames", "roaring stylized hot-rod flames sweeping horizontally in orange, yellow and red over black", 3),
    ("magma", "flowing molten magma with glowing cracks across black volcanic rock", 4),
]

SHOP = [
    # auras (CarParticles: ids dos efeitos, com o prefixo trail_)
    ("trail_bubbles", "a particle-effect icon: a cluster of iridescent soap bubbles floating in a curved trail", 1, "color"),
    ("trail_stars", "a particle-effect icon: a curved trail of small sparkling stars in gold, pink and cyan", 2, "color"),
    ("trail_fire", "a particle-effect icon: a low streak of fire burning along the ground", 4, "color"),
    ("trail_embers", "a particle-effect icon: glowing orange embers and sparks rising and swirling", 3, "color"),
    ("trail_coins", "a particle-effect icon: a shower of shiny spinning gold coins without any symbols on them", 2, "color"),
    ("trail_smoke", "a particle-effect icon: puffs of colorful smoke in pink, cyan and yellow", 1, "color"),
    ("trail_lightning", "a particle-effect icon: branching electric lightning bolts in cyan and white", 4, "color"),
    ("trail_sakura", "a particle-effect icon: swirling pink cherry blossom petals in a curved trail", 3, "color"),
    ("trail_snow", "a particle-effect icon: crystalline snowflakes in icy blue drifting in a curved trail", 0, "color"),
    ("trail_rainbow", "a particle-effect icon: a short glowing rainbow arc with little sparkles", 3, "color"),
    # luz de ultrapassagem (StudioPanel.draw_signal_art: "" = âmbar, "police")
    ("signal_amber", "two small rear-view-mirror LED light bars side by side, glowing warm amber", 0, "color"),
    ("signal_police", "two small LED light bars side by side, one flashing red and one flashing blue like a police siren", 4, "color"),
    # brilho do boost e neon (cinza: o jogo tinge com a cor do item)
    ("boost", "a burst of glowing energy flame like a jet exhaust boost, shooting to the right", 0, "gray"),
    ("neon", "a glowing neon underglow light tube with light spilling downward", 0, "gray"),
    # loja
    ("roulette_neon", "an emblem of a roulette prize wheel in neon cyan and pink, with cherry blossom petals and a small lightning bolt", 2, "color"),
    ("roulette_inferno", "an emblem of a roulette prize wheel in fiery red and orange with a small dragon coiled around it", 3, "color"),
    ("roulette_exclusive", "an emblem of a golden roulette prize wheel framed by a laurel wreath with a star on top", 4, "color"),
    ("ticket", "a single golden spin ticket with a star cut-out and perforated edges, tilted slightly", 0, "color"),
    ("credits", "a small stack of shiny gold coins with a cyan speed swoosh embossed on the top coin", 0, "color"),
    # efeitos extras (car_extra_fx.gd: ids dos efeitos, com o mesmo prefixo trail_ dos ícones de efeito)
    ("trail_exhaust_fire", "a particle-effect icon: two chrome race car exhaust pipes side by side, each shooting a long jet of orange and yellow fire to the right, with a few sparks", 3, "color"),
    # buzinas (itens de som: StudioPanel.draw_signal_art, estilos "horn" e "airhorn")
    ("signal_horn", "a classic red car horn shaped like a short trumpet with a round bell, with three curved yellow sound waves coming out of the bell", 1, "color"),
    ("signal_airhorn", "a pair of long chrome truck air horns, two parallel trumpets of different lengths, blasting curved sound waves", 2, "color"),
    # aura "Raios no chão" (acrescentada depois: fica no fim para as outras células não mudarem de lugar)
    ("trail_volt", "a particle-effect icon: two jagged streaks of electric lightning crawling flat along dark asphalt ground like tyre tracks, cyan and white with a violet glow, with small sparks jumping off them", 4, "color"),
]

TABS = [
    ("engineering", "a wrench crossed with a gear"),
    ("livery", "a paint brush next to three diagonal stripes"),
    ("scheme", "the side profile of a race car body split by two diagonal stripes"),
    ("finish", "a glossy sphere with a curved shine highlight"),
    ("decals", "a star-shaped sticker with one corner peeling off"),
    ("skin", "a paint roller"),
    ("paint", "a single paint drop"),
    ("helmet", "a racing helmet in side view with a visor"),
    ("suit", "a one-piece racing suit seen from the front"),
    ("rim", "a racing wheel rim with five spokes"),
    ("boost", "a lightning bolt with three speed lines behind it"),
    ("neon", "a horizontal light bar with three glow lines below it"),
    ("trail", "a shooting star with a curved trail"),
    ("signal", "two small rectangular LED lights side by side, glowing"),
    ("parts", "a race car rear wing with two endplates"),
    ("title", "a ribbon banner with a small star above it"),
    ("icon", "a square profile frame with a racing helmet inside"),
    ("banner", "a wide horizontal pennant banner with a zigzag edge"),
    ("kit", "the side profile of a low futuristic closed-cockpit hypercar with a bubble canopy, big covered wheel arches and a tall rear wing, with one small four-pointed sparkle above the roof"),
    ("fx", "a flame next to a lightning bolt"),
    ("sound", "a loudspeaker with three curved sound waves coming out of it"),
]

SHEETS: dict[str, dict] = {
    "perfil_icones": {"cell": (256, 256), "cols": 6, "kind": "color", "size": "1024x1024",
                      "items": [(i, d, r, "color") for i, d, r in PROFILE_ICONS]},
    "perfil_banners": {"cell": (1024, 256), "cols": 2, "kind": "banner", "size": "1536x1024",
                       "items": [(i, d, r, "banner") for i, d, r in PROFILE_BANNERS]},
    "loja": {"cell": (256, 256), "cols": 6, "kind": "color", "size": "1024x1024", "items": SHOP},
    "abas": {"cell": (128, 128), "cols": 6, "kind": "glyph", "size": "1024x1024",
             "items": [(i, d, 0, "glyph") for i, d in TABS]},
}


def prompt_for(desc: str, rarity: int, kind: str) -> str:
    if kind == "banner":
        return f"{BANNER_STYLE}\n\nTheme: {desc}.{RARITY[rarity]}"
    if kind == "glyph":
        return f"{GLYPH_STYLE}\n\nPictogram: {desc}."
    if kind == "gray":
        return f"{GRAY_STYLE}\n\nSubject: {desc}."
    return f"{COLOR_STYLE}\n\nSubject: {desc}.{RARITY[rarity]}"


# ─────────────────────────────────────────────────────────────── geração

def _openai(prompt: str, size: str, transparent: bool) -> Image.Image:
    key, _ = be.find_key("openai")
    if not key:
        raise be.ToolError("Sem chave da OpenAI (OPENAI_API_KEY).")
    fields = {"model": be.OPENAI_MODEL, "prompt": prompt, "size": size, "quality": "medium", "n": 1,
              "output_format": "png", "background": "transparent" if transparent else "opaque"}
    optional = ["quality", "background"]
    while True:
        body = json.dumps(fields).encode("utf-8")
        status, raw = be._with_retry(lambda: be._request("https://api.openai.com/v1/images/generations", body,
                                                         {"Authorization": f"Bearer {key}",
                                                          "Content-Type": "application/json"}, 600), "a OpenAI")
        if status == 200:
            break
        message = be._api_message(raw)
        rejected = next((n for n in optional if status == 400 and n in message and n in fields), None)
        if rejected:
            fields.pop(rejected)
            continue
        raise be.ToolError(f"A OpenAI recusou o pedido (HTTP {status}): {message}")
    item = (json.loads(raw).get("data") or [{}])[0]
    if not item.get("b64_json"):
        raise be.ToolError("A OpenAI não devolveu imagem.")
    return Image.open(io.BytesIO(base64.b64decode(item["b64_json"]))).convert("RGBA")


def _opaque_share(img: Image.Image) -> float:
    a = img.getchannel("A")
    hist = a.histogram()
    return sum(hist[250:]) / max(1, img.width * img.height)


def generate_one(sheet: str, item: tuple) -> str:
    iid, desc, rarity, kind = item
    cfg = SHEETS[sheet]
    prompt = prompt_for(desc, rarity, kind)
    transparent = kind != "banner"
    t0 = time.time()
    for attempt in range(2):
        img = _openai(prompt, cfg["size"], transparent)
        # fundo que veio opaco num ícone: tenta de novo uma vez
        if not transparent or _opaque_share(img) < 0.92:
            break
    dest = SRC / sheet
    dest.mkdir(parents=True, exist_ok=True)
    img.save(dest / f"{iid}.png")
    meta = {"id": iid, "sheet": sheet, "kind": kind, "prompt": prompt, "model": be.OPENAI_MODEL,
            "size": cfg["size"], "seconds": round(time.time() - t0, 1),
            "created": time.strftime("%Y-%m-%dT%H:%M:%S"),
            "opaque_share": round(_opaque_share(img), 3)}
    (dest / f"{iid}.json").write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8")
    return f"{sheet}/{iid} ({meta['seconds']} s)"


def cmd_gerar(args) -> int:
    todo = []
    for sheet, cfg in SHEETS.items():
        if args.folha and sheet not in args.folha:
            continue
        for item in cfg["items"]:
            if args.id and item[0] not in args.id:
                continue
            if (SRC / sheet / f"{item[0]}.png").exists() and not args.refazer:
                continue
            todo.append((sheet, item))
    print(f"{len(todo)} imagens para gerar")
    fails = 0
    with ThreadPoolExecutor(max_workers=max(1, args.paralelo)) as pool:
        futs = {pool.submit(generate_one, s, it): (s, it[0]) for s, it in todo}
        for f in as_completed(futs):
            s, iid = futs[f]
            try:
                print("ok", f.result(), flush=True)
            except Exception as exc:  # noqa: BLE001 — segue com as outras
                fails += 1
                print(f"FALHOU {s}/{iid}: {exc}", flush=True)
    print(f"falhas: {fails}")
    return 1 if fails else 0


def cmd_status(_args) -> int:
    for sheet, cfg in SHEETS.items():
        have = [it[0] for it in cfg["items"] if (SRC / sheet / f"{it[0]}.png").exists()]
        miss = [it[0] for it in cfg["items"] if it[0] not in have]
        print(f"{sheet}: {len(have)}/{len(cfg['items'])}" + (f"  faltam: {', '.join(miss)}" if miss else ""))
    return 0


# ─────────────────────────────────────────────────────────────── folhas

def _fit_icon(img: Image.Image, cell: tuple[int, int], fill: float) -> Image.Image:
    a = img.getchannel("A").point(lambda v: 255 if v > 10 else 0)
    box = a.getbbox() or (0, 0, img.width, img.height)
    img = img.crop(box)
    cw, ch = cell
    scale = min(cw * fill / img.width, ch * fill / img.height)
    img = img.resize((max(1, round(img.width * scale)), max(1, round(img.height * scale))), Image.LANCZOS)
    out = Image.new("RGBA", cell, (0, 0, 0, 0))
    out.alpha_composite(img, ((cw - img.width) // 2, (ch - img.height) // 2))
    return out


def _glyph(img: Image.Image, cell: tuple[int, int]) -> Image.Image:
    # só a forma: branco puro, alfa = alfa × claridade (sombras cinzas somem, bordas suaves ficam)
    r, g, b, a = img.split()
    lum = Image.merge("RGB", (r, g, b)).convert("L").point(lambda v: min(255, int(v * 255 / 170)))
    from PIL import ImageChops
    alpha = ImageChops.multiply(a, lum)
    white = Image.new("RGBA", img.size, (255, 255, 255, 0))
    white.putalpha(alpha)
    return _fit_icon(white, cell, 0.86)


def _banner(img: Image.Image, cell: tuple[int, int]) -> Image.Image:
    img = img.convert("RGBA")
    cw, ch = cell
    h = round(img.width * ch / cw)
    top = max(0, (img.height - h) // 2)
    return img.crop((0, top, img.width, top + h)).resize(cell, Image.LANCZOS)


def _cell_image(sheet: str, item: tuple) -> Image.Image | None:
    p = SRC / sheet / f"{item[0]}.png"
    if not p.exists():
        return None
    img = Image.open(p).convert("RGBA")
    cell = SHEETS[sheet]["cell"]
    kind = item[3]
    if kind == "banner":
        return _banner(img, cell)
    if kind == "glyph":
        return _glyph(img, cell)
    return _fit_icon(img, cell, 0.9)


def _extend_edges(sheet_img: Image.Image, x: int, y: int, w: int, h: int, gap: int) -> None:
    """Copia a borda da célula para a vala ao redor (banners opacos: sem fio escuro no mipmap)."""
    src = sheet_img.crop((x, y, x + w, y + h))
    for dx in range(1, gap // 2 + 1):
        sheet_img.paste(src.crop((0, 0, 1, h)), (x - dx, y))
        sheet_img.paste(src.crop((w - 1, 0, w, h)), (x + w - 1 + dx, y))
    for dy in range(1, gap // 2 + 1):
        sheet_img.paste(sheet_img.crop((x - gap // 2, y, x + w + gap // 2, y + 1)), (x - gap // 2, y - dy))
        sheet_img.paste(sheet_img.crop((x - gap // 2, y + h - 1, x + w + gap // 2, y + h)), (x - gap // 2, y + h - 1 + dy))


IMPORT_TEMPLATE = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/ui/icons/{name}.png"

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
"""


def cmd_folhas(_args) -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    index = {}
    for sheet, cfg in SHEETS.items():
        cells = [(it[0], _cell_image(sheet, it)) for it in cfg["items"]]
        cells = [(i, im) for i, im in cells if im is not None]
        if not cells:
            print(f"{sheet}: sem imagens")
            continue
        cw, ch = cfg["cell"]
        cols = min(cfg["cols"], len(cells))
        rows = (len(cells) + cols - 1) // cols
        W, H = cols * (cw + GAP) + GAP, rows * (ch + GAP) + GAP
        img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ids = []
        for k, (iid, im) in enumerate(cells):
            x = GAP + (k % cols) * (cw + GAP)
            y = GAP + (k // cols) * (ch + GAP)
            img.paste(im, (x, y))
            if cfg["kind"] == "banner":
                _extend_edges(img, x, y, cw, ch, GAP)
            ids.append(iid)
        img.save(OUT / f"{sheet}.png", optimize=True)
        imp = OUT / f"{sheet}.png.import"
        if not imp.exists():  # o Godot completa (uid, caminho importado) na primeira importação
            imp.write_text(IMPORT_TEMPLATE.format(name=sheet), encoding="utf-8")
        index[sheet] = {"cell": (cw, ch), "cols": cols, "ids": ids, "size": (W, H)}
        print(f"{sheet}: {len(ids)} em {W}x{H} ({(OUT / f'{sheet}.png').stat().st_size // 1024} KB)")
    lines = [
        "extends RefCounted",
        "## GERADO por tools/build_icons.py (passo `folhas`): não edite à mão.",
        "## Cada folha: textura, tamanho da célula, vala entre células, colunas e os ids em ordem.",
        "",
        f"const GAP := {GAP}",
        "const DATA := {",
    ]
    for sheet, d in index.items():
        ids = ", ".join(f'"{i}"' for i in d["ids"])
        lines.append(f'\t"{sheet}": {{"path": "res://assets/ui/icons/{sheet}.png", '
                     f'"cell": Vector2i({d["cell"][0]}, {d["cell"][1]}), "cols": {d["cols"]}, '
                     f'"ids": [{ids}]}},')
    lines.append("}")
    INDEX.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"índice: {INDEX.relative_to(ROOT)}")
    return 0


def cmd_contato(_args) -> int:
    CONTACT.mkdir(parents=True, exist_ok=True)
    try:
        font = ImageFont.truetype(str(next((ROOT / "assets" / "fonts").rglob("*.ttf"))), 18)
    except OSError:
        font = ImageFont.load_default()
    for sheet, cfg in SHEETS.items():
        cells = [(it[0], _cell_image(sheet, it)) for it in cfg["items"]]
        cells = [(i, im) for i, im in cells if im is not None]
        if not cells:
            continue
        cw, ch = cfg["cell"]
        scale = 1.0 if cw <= 512 else 0.5
        tw, th = int(cw * scale), int(ch * scale)
        cols = min(cfg["cols"], len(cells))
        rows = (len(cells) + cols - 1) // cols
        sheet_img = Image.new("RGB", (cols * (tw + 16) + 16, rows * (th + 44) + 16), (18, 20, 34))
        d = ImageDraw.Draw(sheet_img)
        for k, (iid, im) in enumerate(cells):
            x = 16 + (k % cols) * (tw + 16)
            y = 16 + (k // cols) * (th + 44)
            bg = Image.new("RGBA", (tw, th), (40, 44, 70, 255))
            bg.alpha_composite(im.resize((tw, th), Image.LANCZOS))
            sheet_img.paste(bg.convert("RGB"), (x, y))
            d.text((x, y + th + 6), iid, fill=(230, 235, 255), font=font)
        p = CONTACT / f"contato_{sheet}.png"
        sheet_img.save(p)
        print(p)
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("passo", choices=["status", "gerar", "folhas", "contato"])
    ap.add_argument("--folha", nargs="*")
    ap.add_argument("--id", nargs="*")
    ap.add_argument("--refazer", action="store_true")
    ap.add_argument("--paralelo", type=int, default=4)
    args = ap.parse_args()
    try:
        return {"status": cmd_status, "gerar": cmd_gerar, "folhas": cmd_folhas, "contato": cmd_contato}[args.passo](args)
    except be.ToolError as exc:
        print(f"erro: {exc}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
