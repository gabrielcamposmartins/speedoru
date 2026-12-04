"""Cria um engenheiro de corrida do Speedoru: o parceiro que fala com o piloto pelo rádio.

Um engenheiro é: um retrato 2D em estilo anime com várias expressões (o MESMO personagem em
todas), falas por categoria (instrução, informação, parabenização, repreensão, cômico) e a voz
de cada fala. É a versão do Speedoru da pipeline de personagens do Pokeru (assets-pipeline →
página /personagens) e da instrutora do Code Interview Quest (sprites por expressão, com as
cores harmonizadas pelo retrato neutro).

    python tools/build_engineer.py status                      o que está disponível e o que falta
    python tools/build_engineer.py ficha --id bento --direcao "mecânico veterano, engraçado"
    python tools/build_engineer.py importar --id kaede          traz as falas de resources/dialogue
    python tools/build_engineer.py faladas --id kaede           versão falada das falas com {variáveis}
    python tools/build_engineer.py retratos --id kaede          neutro + expressões (API de imagens)
    python tools/build_engineer.py harmonizar --id kaede        refaz só o pós-processamento
    python tools/build_engineer.py voz --id kaede --amostras    uma fala por tom (e a mesma no tom calmo), medida
    python tools/build_engineer.py voz --id kaede               um .wav por fala: a voz do personagem, no tom da fala
    python tools/build_engineer.py medir --id kaede             mede a emoção das falas já geradas
    python tools/build_engineer.py exportar --id kaede          assets/engineers/<id>/engineer.json
    python tools/build_engineer.py conferir --id kaede          confere imagens, áudios, timbre e dados
    python tools/build_engineer.py tudo --id kaede              retratos → voz → exportar → conferir

A página tools/engineer_studio.py faz tudo isto com cliques (e mostra o custo antes de gerar).

Retrato inteiro: a figura cabe toda no quadro, com folga dos lados e em cima, em todas as
expressões; só a borda de baixo corta, no quadril. O neutro é reduzido para sobrar espaço para os
gestos, um teste olha o alfa nas bordas e reprova o retrato cortado, e o "conferir" acusa.

Voz: UMA voz por personagem (a identidade: o mesmo timbre em todas as falas, tons e idiomas) e a
emoção de cada fala dada por instrução (firme, eufórico, bravo, tenso, debochado, sem graça), no
tom que a expressão do retrato pede. Cada fala gerada tem o timbre conferido contra a identidade.
Veja a seção "voz" mais abaixo.

Serviços (nenhuma chave nova):
  texto   Claude Code local (`claude -p`, sem ferramentas, com o seu login).
  imagem  OpenAI gpt-image (OPENAI_API_KEY) ou Gemini (GEMINI_API_KEY). As chaves são lidas de
          onde já estão: variável de ambiente → variável de usuário do Windows →
          assets-pipeline/local-server/.env. Nunca são gravadas nem impressas.
  voz     tools/engineer_voice_server.py (Qwen3-TTS na GPU local, porta 8766):
          `tools\\engineer_voice.bat`. Sem ele, o passo "voz" para. O servidor de modelos do
          assets-pipeline (porta 8765) só é preciso para criar a voz de um engenheiro NOVO a
          partir da descrição.

Arquivos:
  tools/data/engineers/<id>.json            a ficha (edite à vontade e rode o passo de novo)
  tools/data/engineers/<id>/source/*.png    as imagens como a API devolveu (o Godot ignora)
  assets/engineers/<id>/portraits/*.png     retratos prontos (mesma tela, cores harmonizadas)
  tools/data/engineers/<id>/voice_identity.wav|.npy  a identidade de voz (referência e vetor)
  assets/engineers/<id>/voice/<idioma>/     um .wav por fala + manifest.json
  assets/engineers/<id>/engineer.json       o que o jogo lê (JSON estrito)
  assets/engineers/index.json               lista dos engenheiros exportados

Só a biblioteca padrão do Python, mais numpy e Pillow.
"""
import argparse
import base64
import hashlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
import uuid
import wave
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import engineer_voice_servers as vs  # noqa: E402  (servidores de voz cadastrados)

ROOT = Path(__file__).resolve().parent.parent
PIPELINE = Path(os.environ.get("SPEEDORU_ASSETS_PIPELINE") or ROOT.parent / "assets-pipeline")
# o servidor de voz dos engenheiros (tools/engineer_voice_server.py; qual deles — esta máquina ou o
# laptop — vem do cadastro em tools/voice_servers.local.json, veja engineer_voice_servers.py) e o
# servidor de modelos do assets-pipeline (só para criar, por descrição, a referência de uma
# identidade de voz nova)
SERVER = (os.environ.get("SPEEDORU_VOICE_SERVER") or "http://127.0.0.1:8766").rstrip("/")
DESIGN_SERVER = (os.environ.get("SPEEDORU_MODEL_SERVER") or "http://127.0.0.1:8765").rstrip("/")

# ─────────────────────────────────────────────────────────────── o que o jogo espera

CATEGORIES = {
    "instrucao": "instrução: o que a equipe faz agora (box, segurar a posição, poupar os pneus…)",
    "informacao": "informação: o que está acontecendo (voltas, diferenças, pneus, bandeiras, danos)",
    "parabenizacao": "parabenização: elogio por algo bem feito (ultrapassagem, volta rápida, vitória)",
    "repreensao": "repreensão: bronca por um erro (queima de largada, batida, punição)",
    "comico": "cômico: piada, provocação leve ou exagero para aliviar a corrida",
}

# Expressões do retrato. A primeira é a base: as outras são redesenhadas a partir dela.
EXPRESSIONS = {
    "neutral": "calm and attentive, relaxed face, mouth closed with a slight confident smile, looking at the "
               "viewer, arms relaxed",
    "talking": "speaking over the team radio, mouth open mid-sentence, focused eyes, index finger raised as if "
               "giving an instruction",
    "happy": "overjoyed and celebrating, huge open smile, eyes closed in happy arcs, one fist raised beside the "
             "head in a fist pump, the whole fist and elbow inside the frame",
    "angry": "furious and scolding, shouting with the mouth wide open, eyebrows sharply drawn down, anime anger "
             "vein mark near the forehead, clenched fist raised in front of the chest",
    "worried": "worried and alarmed, eyebrows raised and tilted, small open mouth, one sweat drop on the temple, "
               "one hand pressing the headset to hear better",
    "laughing": "laughing out loud at a joke, eyes squeezed shut, mouth wide open, a small tear of laughter, one "
                "hand near the mouth, playful and teasing",
    "flustered": "embarrassed tsundere pout, blushing cheeks, looking away to the side with a small frown, arms "
                 "crossed",
}
BASE = "neutral"
REQUIRED = ["neutral", "talking", "happy", "angry", "worried", "laughing"]
CATEGORY_EXPRESSION = {"instrucao": "talking", "informacao": "neutral", "parabenizacao": "happy",
                       "repreensao": "angry", "comico": "laughing"}
# Como no Code Interview Quest: enquanto fala, o jogo pode alternar estes dois retratos; nas
# expressões fortes (feliz, brava…) o retrato fica fixo.
TALK_CYCLE = ["neutral", "talking"]

# Gatilhos do jogo (os mesmos de resources/dialogue/engineer_lines_*.jsonc) e a categoria de cada um.
EVENT_CATEGORY = {
    "grid": "informacao", "grid_pole": "informacao", "track_monaco": "informacao", "track_monza": "informacao",
    "track_suzuka": "informacao", "lights_out": "instrucao", "jump_start": "repreensao",
    "start_gain": "parabenizacao", "start_loss": "informacao", "overtake_made": "parabenizacao",
    "overtaken": "repreensao", "drs_available": "instrucao", "slipstream": "instrucao",
    "personal_best": "parabenizacao", "fastest_lap": "parabenizacao", "lap_complete": "informacao",
    "gap_closing": "informacao", "being_chased": "instrucao", "took_lead": "parabenizacao",
    "final_lap": "instrucao", "pit_call": "instrucao", "pit_mandatory_reminder": "instrucao",
    "pit_speeding": "repreensao", "pit_stop_fast": "parabenizacao", "pit_stop_slow": "informacao",
    "pit_repair": "informacao", "tyre_soft": "informacao", "tyre_medium": "informacao", "tyre_hard": "informacao",
    "tyres_worn": "instrucao", "track_limits_warning": "repreensao", "track_limits_last_warning": "repreensao",
    "track_limits_penalty": "repreensao", "cut_penalty": "repreensao", "collision_penalty": "repreensao",
    "contact_light": "informacao", "crash_heavy": "repreensao", "part_lost": "informacao",
    "part_lost_front_wing": "informacao", "damage_report": "informacao", "spin": "repreensao",
    "yellow_flag": "instrucao", "yellow_flag_ignored": "repreensao", "safety_car_out": "informacao",
    "safety_car_in": "instrucao", "retired": "informacao", "disqualified": "repreensao",
    "finish_win": "parabenizacao", "finish_podium": "parabenizacao", "finish_mid": "informacao",
    "finish_last": "repreensao", "quali_start": "instrucao", "quali_pole": "parabenizacao",
    "quali_bad": "informacao", "practice_start": "instrucao", "idle": "instrucao",
}
# Gatilhos em que uma fala calma pede o retrato preocupado.
ALERT_EVENTS = {"crash_heavy", "contact_light", "part_lost", "part_lost_front_wing", "damage_report", "spin",
                "retired", "tyres_worn", "being_chased", "yellow_flag", "safety_car_out", "pit_stop_slow",
                "start_loss", "pit_mandatory_reminder"}
MOOD_EXPRESSION = {"angry": "angry", "fun": "laughing", "tsundere": "flustered"}
MOOD_CATEGORY = {"angry": "repreensao", "fun": "comico"}
TTS_LANGUAGE = {"en": "English", "ja": "Japanese", "pt": "Portuguese", "es": "Spanish", "fr": "French",
                "it": "Italian", "de": "German", "ko": "Korean", "zh": "Chinese", "ru": "Russian"}
PLACEHOLDER = re.compile(r"\{\w+\}")

STYLE = ("Anime character portrait illustration, front view, facing the viewer, centered. Framing: an "
         "upper-body portrait cropped ONLY by the bottom edge of the image, at the hips. The whole head, both "
         "shoulders, both arms, both elbows and both hands are completely inside the image, with clear empty "
         "space between the figure and the left, right and top edges (leave room at the sides and above the "
         "head for arm gestures); nothing touches or is cut by the left, right or top edge. High-quality "
         "Japanese gacha game art, crisp lineart, cel shading with soft gradients, vibrant saturated colors. "
         "Original character design. The outfit is the uniform of a fictional racing team: no real brands, no "
         "logos, no letters, no numbers, no text anywhere in the image. Tasteful, suitable for all ages.")
SAME = ("Use the attached image as the character reference sheet. Redraw the SAME character in the same art "
        "style: identical face shape, eye shape and eye color, identical hairstyle and hair color, identical "
        "headset, identical uniform with the same colors and details, same body proportions, same framing, "
        "same scale and same position in the frame. Change ONLY the facial expression and the pose of the arms "
        "and hands. The entire figure — head, hair, shoulders, elbows, raised arms, fists and fingers — must "
        "stay completely inside the image, with empty space at the left, right and top edges; only the bottom "
        "edge crops the figure. If a gesture would not fit, keep the arm closer to the body instead of letting "
        "it leave the frame. No text, no logos.")
CHROMA = ("Background: a perfectly flat, uniform, pure chroma-key green (#00FF00) backdrop filling the whole "
          "canvas — no gradient, no floor, no shadow, no vignette, no scenery, no text, no frame. The character "
          "must not touch the top or side edges of the image and must not contain that exact green.")
OPENAI_MODEL = "gpt-image-2.5-flare"     # os mesmos padrões de assets-pipeline/local-server/backends/imagem.py
GEMINI_MODEL = "gemini-3-pro-image"

SYSTEM = (
    "Você é o diretor de criação do Speedoru, um jogo de corrida de fórmula em estilo anime. Você cria o "
    "ENGENHEIRO DE CORRIDA: o parceiro que fala com o piloto pelo rádio durante a prova, mostrado num retrato "
    "2D expressivo. Cada engenheiro tem aparência, personalidade e jeito de falar próprios e reconhecíveis em "
    "uma fala curta. Personagens ORIGINAIS: nada de pessoas reais, personagens, equipes, marcas ou logotipos "
    "existentes; a equipe é fictícia. Nada de conteúdo sexualizado: adequado a todas as idades. "
    "Responda só com o JSON pedido."
)


class ToolError(Exception):
    """Erro com mensagem em português para quem está rodando a ferramenta."""


def say(*parts):
    print(*parts, flush=True)


# ─────────────────────────────────────────────────────────────── caminhos e ficha

class Paths:
    def __init__(self, root: Path, eid: str):
        if not re.fullmatch(r"[a-z][a-z0-9_]{1,31}", eid):
            raise ToolError("O id do engenheiro deve ter letras minúsculas, números ou _ (ex.: kaede).")
        self.root, self.id = root, eid
        self.sheet = root / "tools" / "data" / "engineers" / f"{eid}.json"
        self.work = root / "tools" / "data" / "engineers" / eid
        self.source = self.work / "source"
        self.out = root / "assets" / "engineers" / eid
        self.portraits = self.out / "portraits"
        self.voice = self.out / "voice"
        self.data = self.out / "engineer.json"
        self.index = root / "assets" / "engineers" / "index.json"

    def res(self, path: Path) -> str:
        return "res://" + path.relative_to(self.root).as_posix()


def read_json(path: Path, default=None):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return default


def write_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    tmp.replace(path)


def load_sheet(p: Paths) -> dict:
    sheet = read_json(p.sheet)
    if not isinstance(sheet, dict):
        raise ToolError(f"Ficha não encontrada: {p.sheet}\nCrie com:  python tools/build_engineer.py ficha "
                        f"--id {p.id} --direcao \"...\"   (ou escreva o arquivo à mão; veja as outras fichas).")
    sheet.setdefault("languages", ["en", "ja"])
    sheet.setdefault("lines", [])
    return sheet


def expressions_of(sheet: dict) -> dict:
    """Expressões do engenheiro: as obrigatórias, mais as extras usadas nas falas ou pedidas na ficha."""
    custom = sheet.get("expressions") or {}
    wanted = list(REQUIRED)
    for name in list(custom) + [ln.get("expression") for ln in sheet["lines"]]:
        if name and name not in wanted:
            wanted.append(name)
    out = {}
    for name in wanted:
        desc = custom.get(name) or EXPRESSIONS.get(name)
        if not desc:
            raise ToolError(f"A expressão “{name}” é usada nas falas mas não tem descrição: acrescente-a em "
                            f"\"expressions\" na ficha.")
        out[name] = desc
    return out


def spoken_text(line: dict, lang: str) -> str | None:
    """O texto que a voz diz: a versão falada, ou a própria fala quando ela não tem {variáveis}."""
    spoken = (line.get("spoken") or {}).get(lang)
    if spoken:
        return spoken
    text = (line.get("text") or {}).get(lang)
    if text and not PLACEHOLDER.search(text):
        return text
    return None


# ─────────────────────────────────────────────────────────────── chaves (nunca impressas)

KEY_NAMES = {"openai": ("OPENAI_API_KEY",), "gemini": ("GEMINI_API_KEY", "GOOGLE_API_KEY")}


def _env_file() -> dict:
    values = {}
    try:
        text = (PIPELINE / "local-server" / ".env").read_text(encoding="utf-8")
    except OSError:
        return values
    for raw in text.splitlines():
        raw = raw.strip()
        if raw and not raw.startswith("#") and "=" in raw:
            name, value = raw.split("=", 1)
            values[name.strip().removeprefix("export ").strip()] = value.strip().strip('"').strip("'")
    return values


def _user_env(name: str) -> str:
    if os.name != "nt":
        return ""
    try:
        import winreg
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as key:
            return str(winreg.QueryValueEx(key, name)[0] or "")
    except OSError:
        return ""


def find_key(provider: str) -> tuple[str, str]:
    """(valor, origem) — a mesma ordem de busca de assets-pipeline/local-server/chaves.py."""
    stored = _env_file()
    for name in KEY_NAMES[provider]:
        if os.environ.get(name):
            return os.environ[name], f"variável de ambiente {name}"
        if _user_env(name):
            return _user_env(name), f"variável de usuário {name}"
        if stored.get(name):
            return stored[name], f"assets-pipeline/local-server/.env ({name})"
    return "", ""


# ─────────────────────────────────────────────────────────────── HTTP

def _request(url: str, data: bytes | None, headers: dict, timeout: int, method: str | None = None):
    """(status, corpo) — 0 quando não houve conexão."""
    req = urllib.request.Request(url, data=data, headers=headers, method=method or ("POST" if data else "GET"))
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.status, resp.read()
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read()
    except (urllib.error.URLError, OSError) as exc:
        return 0, str(getattr(exc, "reason", exc)).encode("utf-8", "replace")


def _api_message(body: bytes) -> str:
    try:
        data = json.loads(body.decode("utf-8", "replace"))
    except ValueError:
        return body.decode("utf-8", "replace")[:400]
    if isinstance(data, dict):
        err = data.get("error") or data.get("detail") or data
        if isinstance(err, dict):
            return str(err.get("message") or err)[:400]
        return str(err)[:400]
    return str(data)[:400]


def _with_retry(send, name: str):
    for attempt in range(3):
        status, body = send()
        if status in (0, 429, 500, 502, 503, 504) and attempt < 2:
            time.sleep(5 * (attempt + 1))
            continue
        break
    if status == 0:
        raise ToolError(f"Não consegui falar com {name}: {body.decode('utf-8', 'replace')[:200]}")
    return status, body


def _multipart(fields: dict, files: list[tuple[str, str, bytes]]) -> tuple[bytes, str]:
    boundary = "speedoru" + uuid.uuid4().hex
    out = io.BytesIO()
    for name, value in fields.items():
        out.write(f"--{boundary}\r\nContent-Disposition: form-data; name=\"{name}\"\r\n\r\n{value}\r\n".encode())
    for name, filename, content in files:
        out.write(f"--{boundary}\r\nContent-Disposition: form-data; name=\"{name}\"; filename=\"{filename}\"\r\n"
                  f"Content-Type: image/png\r\n\r\n".encode())
        out.write(content)
        out.write(b"\r\n")
    out.write(f"--{boundary}--\r\n".encode())
    return out.getvalue(), f"multipart/form-data; boundary={boundary}"


# ─────────────────────────────────────────────────────────────── imagem

def pick_provider(wanted: str) -> str:
    if wanted in ("openai", "gemini"):
        return wanted
    # como no assets-pipeline: a OpenAI (o que gerou o elenco do Pokeru) se houver chave; senão o Gemini
    return "openai" if find_key("openai")[0] else "gemini"


def generate_image(prompt: str, refs: list[bytes], provider: str, model: str) -> tuple[Image.Image, dict]:
    """Uma imagem RGBA com fundo transparente. `refs` são imagens de referência (o retrato base)."""
    provider = pick_provider(provider)
    t0 = time.time()
    if provider == "openai":
        model = model or OPENAI_MODEL
        img = _openai_image(prompt + " Transparent background.", refs, model)
        note = None
    else:
        model = model or GEMINI_MODEL
        img, note = cut_background(_gemini_image(f"{prompt}\n\n{CHROMA}", refs, model))
    return img, {"provider": provider, "model": model, "seconds": round(time.time() - t0, 1), "note": note,
                 "prompt": prompt, "created": time.strftime("%Y-%m-%dT%H:%M:%S")}


def _openai_image(prompt: str, refs: list[bytes], model: str) -> Image.Image:
    key, _ = find_key("openai")
    if not key:
        raise ToolError("Sem chave da OpenAI (OPENAI_API_KEY): ela é procurada na variável de ambiente, na "
                        "variável de usuário do Windows e em assets-pipeline/local-server/.env.")
    fields = {"model": model, "prompt": prompt, "size": "1024x1536", "quality": "medium", "n": 1,
              "background": "transparent", "output_format": "png"}
    optional = ["quality"]
    if refs:
        fields["input_fidelity"] = "high"   # preserva o rosto da referência nos modelos que aceitam
        optional.insert(0, "input_fidelity")
    while True:
        if refs:
            field = "image[]" if len(refs) > 1 else "image"
            body, ctype = _multipart(fields, [(field, f"ref{i}.png", r) for i, r in enumerate(refs)])
            url = "https://api.openai.com/v1/images/edits"
        else:
            body, ctype = json.dumps(fields).encode("utf-8"), "application/json"
            url = "https://api.openai.com/v1/images/generations"
        status, raw = _with_retry(lambda: _request(url, body, {"Authorization": f"Bearer {key}",
                                                               "Content-Type": ctype}, 600), "a OpenAI")
        if status == 200:
            break
        message = _api_message(raw)
        rejected = next((name for name in optional if status == 400 and name in message and name in fields), None)
        if rejected:      # parâmetro que este modelo não aceita: tenta de novo sem ele
            fields.pop(rejected)
            continue
        raise ToolError(f"A OpenAI recusou o pedido (HTTP {status}): {message}")
    item = (json.loads(raw).get("data") or [{}])[0]
    if not item.get("b64_json"):
        raise ToolError("A OpenAI não devolveu imagem.")
    return Image.open(io.BytesIO(base64.b64decode(item["b64_json"]))).convert("RGBA")


def _gemini_image(prompt: str, refs: list[bytes], model: str) -> Image.Image:
    key, _ = find_key("gemini")
    if not key:
        raise ToolError("Sem chave do Gemini (GEMINI_API_KEY): ela é procurada na variável de ambiente, na "
                        "variável de usuário do Windows e em assets-pipeline/local-server/.env.")
    parts = [{"inlineData": {"mimeType": "image/png", "data": base64.b64encode(r).decode("ascii")}} for r in refs]
    parts.append({"text": prompt})
    config = {"responseModalities": ["IMAGE"], "imageConfig": {"aspectRatio": "2:3"}}
    if "pro" in model:
        config["imageConfig"]["imageSize"] = "2K"
    url = f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
    headers = {"x-goog-api-key": key, "Content-Type": "application/json"}

    def send():
        body = json.dumps({"contents": [{"role": "user", "parts": parts}], "generationConfig": config})
        return _request(url, body.encode("utf-8"), headers, 600)

    status, raw = _with_retry(send, "o Gemini")
    if status == 400 and "imageSize" in config["imageConfig"]:
        config["imageConfig"].pop("imageSize")
        status, raw = _with_retry(send, "o Gemini")
    if status != 200:
        raise ToolError(f"O Gemini recusou o pedido (HTTP {status}): {_api_message(raw)}")
    data = json.loads(raw)
    for cand in data.get("candidates") or []:
        for part in (cand.get("content") or {}).get("parts") or []:
            inline = part.get("inlineData") or part.get("inline_data")
            if inline and inline.get("data"):
                return Image.open(io.BytesIO(base64.b64decode(inline["data"]))).convert("RGB")
    reason = ((data.get("candidates") or [{}])[0].get("finishReason")
              or (data.get("promptFeedback") or {}).get("blockReason") or "sem imagem na resposta")
    raise ToolError(f"O Gemini não devolveu imagem ({reason}).")


def _grow(mask: np.ndarray, pixels: int) -> np.ndarray:
    im = Image.fromarray(mask.astype(np.uint8) * 255).filter(ImageFilter.MaxFilter(2 * pixels + 1))
    return np.asarray(im) > 0


def _shrink(mask: np.ndarray, pixels: int) -> np.ndarray:
    im = Image.fromarray(mask.astype(np.uint8) * 255).filter(ImageFilter.MinFilter(2 * pixels + 1))
    return np.asarray(im) > 0


def _touching_border(mask: np.ndarray) -> np.ndarray:
    """A parte de `mask` ligada à borda da imagem (preenchimento a partir de uma moldura de 1 px)."""
    framed = Image.fromarray(np.pad(mask, 1, constant_values=True).astype(np.uint8) * 255)
    ImageDraw.floodfill(framed, (0, 0), 128)
    return np.asarray(framed)[1:-1, 1:-1] == 128


def cut_background(img: Image.Image) -> tuple[Image.Image, str | None]:
    """Recorta o fundo de chroma (o Gemini não faz PNG transparente). Mesma ideia do `recortar_fundo`
    do assets-pipeline, sem scipy: o verde ligado à borda e os buracos fechados bem verdes viram alfa;
    nas beiradas o alfa é parcial e o verde é descontado da cor (sem halo)."""
    rgb = np.asarray(img.convert("RGB")).astype(np.float32)
    h, w, _ = rgb.shape
    m = max(4, int(min(h, w) * 0.02))
    frame = np.concatenate([rgb[:m].reshape(-1, 3), rgb[-m:].reshape(-1, 3),
                            rgb[:, :m].reshape(-1, 3), rgb[:, -m:].reshape(-1, 3)])
    back = np.median(frame, axis=0)
    dom = int(np.argmax(back))
    others = [c for c in range(3) if c != dom]
    back_excess = back[dom] - max(back[others[0]], back[others[1]])
    if back_excess < 80:
        return img.convert("RGBA"), "O fundo não veio em verde de chroma: a imagem ficou sem recorte. Gere outra."
    excess = rgb[..., dom] - np.maximum(rgb[..., others[0]], rgb[..., others[1]])
    k = np.clip(excess / back_excess, 0, 1)

    is_back = _touching_border(k > 0.5)
    holes = _grow(_shrink((k > 0.6) & ~is_back, 2), 2) & (k > 0.35) & ~is_back
    is_back |= holes
    zone = _grow(is_back, 2)
    alpha = np.ones_like(k)
    alpha[zone] = np.clip(1 - (k[zone] - 0.12) / 0.76, 0, 1)
    a = np.clip(alpha, 0.04, 1)[..., None]
    partial = (zone & (alpha < 0.999))[..., None]
    clean = np.where(partial, np.clip((rgb - (1 - a) * back) / a, 0, 255), rgb)
    edge = _grow(is_back, 4)
    ceiling = np.maximum(clean[..., others[0]], clean[..., others[1]])
    clean[..., dom] = np.where(edge, np.minimum(clean[..., dom], ceiling), clean[..., dom])
    rgba = np.dstack([clean, alpha * 255]).round().clip(0, 255).astype(np.uint8)
    cleared = float((alpha < 0.5).mean())
    note = None
    if cleared < 0.15:
        note = f"Só {cleared:.0%} da imagem ficou transparente: o fundo provavelmente não veio chapado."
    elif cleared > 0.95:
        note = "Quase a imagem inteira foi tomada como fundo — confira se o personagem não sumiu."
    return Image.fromarray(rgba, "RGBA"), note


# ─────────────────────────────────────────────────────────────── cores iguais entre as expressões
# O método do tools/harmonize_sprites.py do Code Interview Quest (transferência de cor por regiões,
# com agrupamento conjunto em CIELAB), aqui só sobre os pixels opacos: o fundo é transparente.

_M = np.array([[0.4124564, 0.3575761, 0.1804375], [0.2126729, 0.7151522, 0.0721750],
               [0.0193339, 0.1191920, 0.9503041]])
_MI = np.linalg.inv(_M)
_WHITE = np.array([0.95047, 1.0, 1.08883])
_EPS, _KAPPA = 216 / 24389, 24389 / 27
K_GROUPS, SIGMA = 10, 9.0


def to_lab(rgb: np.ndarray) -> np.ndarray:
    c = rgb / 255.0
    lin = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    t = (lin @ _M.T) / _WHITE
    f = np.where(t > _EPS, np.cbrt(t), (_KAPPA * t + 16) / 116)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


def to_rgb(lab: np.ndarray) -> np.ndarray:
    fy = (lab[..., 0] + 16) / 116
    f = np.stack([fy + lab[..., 1] / 500, fy, fy - lab[..., 2] / 200], -1)
    t = np.where(f ** 3 > _EPS, f ** 3, (116 * f - 16) / _KAPPA)
    lin = np.clip((t * _WHITE) @ _MI.T, 0, 1)
    c = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * lin ** (1 / 2.4) - 0.055)
    return np.clip(c * 255 + 0.5, 0, 255).astype(np.uint8)


def _kmeans(x: np.ndarray, k: int, iters: int = 40, seed: int = 7) -> np.ndarray:
    rng = np.random.default_rng(seed)
    centers = [x[rng.integers(len(x))]]
    for _ in range(1, k):  # k-means++
        d2 = np.min(((x[:, None, :] - np.array(centers)[None]) ** 2).sum(-1), 1)
        centers.append(x[rng.choice(len(x), p=d2 / d2.sum())])
    c = np.array(centers)
    for _ in range(iters):
        label = np.argmin(((x[:, None, :] - c[None]) ** 2).sum(-1), 1)
        c = np.array([x[label == j].mean(0) if np.any(label == j) else c[j] for j in range(k)])
    return c


def _weights(lab: np.ndarray, centers: np.ndarray) -> np.ndarray:
    d2 = ((lab[:, None, :] - centers[None]) ** 2).sum(-1)
    d2 -= d2.min(1, keepdims=True)
    w = np.exp(-d2 / (2 * SIGMA ** 2))
    return w / w.sum(1, keepdims=True)


def _group_stats(lab: np.ndarray, centers: np.ndarray):
    mu = np.zeros((len(centers), 3))
    sq = np.zeros((len(centers), 3))
    total = np.zeros(len(centers))
    for i in range(0, len(lab), 200_000):
        chunk = lab[i:i + 200_000]
        w = _weights(chunk, centers)
        total += w.sum(0)
        mu += w.T @ chunk
        sq += w.T @ (chunk ** 2)
    total += 1e-6
    mu /= total[:, None]
    sd = np.sqrt(np.maximum(sq / total[:, None] - mu ** 2, 1e-6))
    return mu, sd, total / max(len(lab), 1)


def harmonize(images: dict[str, Image.Image], ref: str) -> tuple[dict[str, Image.Image], dict[str, float]]:
    """Leva as cores de cada expressão para as do retrato de referência. Devolve as imagens e, por
    expressão, a diferença média de cor (ΔE) que restou em relação à referência."""
    labs, masks = {}, {}
    for name, im in images.items():
        arr = np.asarray(im.convert("RGBA"))
        masks[name] = arr[..., 3] > 200
        labs[name] = to_lab(arr[..., :3].astype(np.float64))
    rng = np.random.default_rng(1)
    samples = []
    for name in images:
        opaque = labs[name][masks[name]]
        samples.append(opaque[rng.choice(len(opaque), min(12000, len(opaque)), replace=False)])
    centers = _kmeans(np.concatenate(samples), K_GROUPS)
    stats = {name: _group_stats(labs[name][masks[name]], centers) for name in images}
    mu_r, sd_r, share_r = stats[ref]

    out, left = {}, {}
    for name, im in images.items():
        if name == ref:
            out[name], left[name] = im, 0.0
            continue
        mu, sd, share = stats[name]
        # Grupos que quase só existem numa das imagens (o rubor, a veia de raiva) não têm par
        # confiável na referência: ficam como estão.
        g = np.clip(2 * np.minimum(share, share_r) / np.maximum(np.maximum(share, share_r), 1e-9), 0, 1)
        ratio = 1 + g[:, None] * (np.clip(sd_r / sd, 0.7, 1.4) - 1)
        target = mu + g[:, None] * (mu_r - mu)
        arr = np.asarray(im.convert("RGBA")).copy()
        visible = arr[..., 3] > 0
        x = labs[name][visible]
        res = np.zeros_like(x)
        for i in range(0, len(x), 200_000):
            chunk = x[i:i + 200_000]
            w = _weights(chunk, centers)
            acc = np.zeros_like(chunk)
            for j in range(K_GROUPS):
                acc += w[:, j:j + 1] * ((chunk - mu[j]) * ratio[j] + target[j])
            res[i:i + 200_000] = acc
        arr[..., :3][visible] = to_rgb(res)
        out[name] = Image.fromarray(arr, "RGBA")
        after = _group_stats(to_lab(arr[..., :3].astype(np.float64))[masks[name]], centers)
        weight = np.minimum(after[2], share_r)
        left[name] = float((np.linalg.norm(after[0] - mu_r, axis=1) * weight).sum() / max(weight.sum(), 1e-9))
    return out, left


# ─────────────────────────────────────────────────────────────── enquadramento

def figure_box(im: Image.Image) -> tuple[int, int, int, int]:
    box = im.getchannel("A").point(lambda v: 255 if v > 40 else 0).getbbox()
    return box or (0, 0, im.width, im.height)


def head_anchor(im: Image.Image, near_x: float | None = None) -> tuple[float, float]:
    """(x do centro, y do topo) da cabeça: o topo da figura e o centro do cocuruto (a faixa de 6% logo
    abaixo do topo — mais abaixo, uma mão no headset ou um punho erguido deslocariam o centro)."""
    alpha = np.asarray(im.getchannel("A")) > 40
    if near_x is not None:      # só a coluna da cabeça: um punho erguido ao lado não é o topo da cabeça
        r = max(4, int(im.width * 0.08))
        window = alpha[:, max(0, int(near_x) - r):int(near_x) + r]
    else:
        window = alpha
    rows = np.flatnonzero(window.any(axis=1))
    if not len(rows):
        return im.width / 2, 0.0
    top = int(rows[0])
    filled = alpha[top:top + max(8, int(im.height * 0.06))].any(axis=0)
    padded = np.concatenate([[False], filled, [False]]).astype(np.int8)
    change = np.flatnonzero(np.diff(padded))
    starts, ends = change[0::2], change[1::2] - 1
    if not len(starts):
        return im.width / 2, float(top)
    # o trecho contínuo que é a cabeça: o mais largo, ou o mais perto de onde ela está no neutro
    if near_x is None:
        i = int(np.argmax(ends - starts))
    else:
        i = int(np.argmin(np.where((starts <= near_x) & (ends >= near_x), 0,
                                   np.minimum(np.abs(starts - near_x), np.abs(ends - near_x)))))
    return (float(starts[i]) + float(ends[i])) / 2, float(top)


def align_to(im: Image.Image, base: Image.Image, limit: float = 0.02) -> tuple[Image.Image, tuple[int, int]]:
    """Desloca a expressão para a cabeça cair no mesmo lugar do retrato base (o retrato não “pula” ao
    trocar de expressão). Só corrige deslocamentos pequenos (até 2% da tela): acima disso é pose — a
    cabeça inclinada numa risada, um punho erguido acima dela — e a imagem fica onde está."""
    bx, by = head_anchor(base)
    x, y = head_anchor(im)
    dx, dy = round(bx - x), round(by - y)
    if abs(dx) > im.width * limit or abs(dy) > im.height * limit or (dx == 0 and dy == 0):
        return im, (0, 0)
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    out.paste(im, (dx, dy))
    return out, (dx, dy)


def fit_canvas(im: Image.Image, size: tuple[int, int]) -> Image.Image:
    """Mesma tela para todas as expressões: ajusta pela altura e centraliza na largura."""
    if im.size == size:
        return im
    scale = size[1] / im.height
    resized = im.resize((max(1, round(im.width * scale)), size[1]), Image.LANCZOS)
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    out.paste(resized, ((size[0] - resized.width) // 2, 0))
    return out


def face_rect(base: Image.Image, sheet: dict) -> list[int]:
    """Quadrado do rosto no retrato exportado (para um retrato pequeno no HUD). A ficha pode fixar
    "face_rect": [x, y, lado, lado]; sem isso, é estimado pelo topo da cabeça."""
    if sheet.get("face_rect"):
        return [int(v) for v in sheet["face_rect"]]
    cx, top = head_anchor(base)
    top = int(top)
    # do topo da cabeça até os ombros: a linha em que a figura fica bem mais larga que a cabeça
    widths = (np.asarray(base.getchannel("A")) > 40).sum(axis=1)
    crown = top + max(4, int(base.height * 0.12))
    head = int(widths[top:crown].max()) if crown > top else 0
    wide = np.flatnonzero(widths[crown:] >= head * 1.6)
    side = round((crown + int(wide[0]) - top) * 1.08) if head and len(wide) else round(base.width * 0.66)
    side = int(min(max(side, base.width * 0.25), base.width, base.height))
    x = int(min(max(cx - side / 2, 0), base.width - side))
    y = int(min(max(top - base.height * 0.02, 0), base.height - side))
    return [x, y, side, side]


# ─────────────────────────────────────────────────────────────── texto (Claude Code local)

def find_claude() -> str | None:
    found = shutil.which("claude")
    if found:
        return found
    home = Path.home()
    for cand in (home / ".local" / "bin" / "claude.exe", home / ".local" / "bin" / "claude",
                 home / "AppData" / "Roaming" / "npm" / "claude.cmd"):
        if cand.exists():
            return str(cand)
    return None


def ask_claude(prompt: str, schema: dict, model: str = "", effort: str = "medium") -> dict:
    """`claude -p` como no assets-pipeline: sem ferramentas, sem customizações, numa pasta vazia."""
    exe = find_claude()
    if not exe:
        raise ToolError("O Claude Code (`claude`) não foi encontrado. Instale, rode `claude` uma vez para "
                        "fazer login e tente de novo — ou escreva as falas na ficha à mão.")
    cmd = [exe, "-p", "--output-format", "json", "--tools", "", "--no-session-persistence", "--safe-mode",
           "--system-prompt", SYSTEM, "--json-schema", json.dumps(schema, ensure_ascii=False)]
    if model:
        cmd += ["--model", model]
    if effort:
        cmd += ["--effort", effort]
    # sem as variáveis de sessão: a ferramenta pode ter sido aberta de dentro de um Claude Code
    env = {k: v for k, v in os.environ.items() if not k.startswith("CLAUDE")}
    workdir = Path(tempfile.gettempdir()) / "speedoru-engineer-claude"
    workdir.mkdir(exist_ok=True)
    try:
        proc = subprocess.run(cmd, input=prompt, capture_output=True, text=True, encoding="utf-8",
                              errors="replace", timeout=900, cwd=workdir, env=env)
    except subprocess.TimeoutExpired as exc:
        raise ToolError("`claude -p` não respondeu em 15 minutos.") from exc
    lines = proc.stdout.strip().splitlines()
    try:
        data = json.loads(lines[-1]) if lines else None
    except ValueError:
        data = None
    if not isinstance(data, dict):
        raise ToolError(f"`claude -p` falhou (código {proc.returncode}): "
                        f"{(proc.stderr or proc.stdout or 'sem saída').strip()[-400:]}")
    if data.get("is_error") or data.get("subtype") != "success":
        raise ToolError(f"Claude Code: {data.get('result') or data.get('subtype') or 'erro desconhecido'}")
    out = data.get("structured_output")
    if not isinstance(out, dict):
        try:
            out = json.loads(data.get("result") or "")
        except ValueError as exc:
            raise ToolError("O Claude Code não devolveu o JSON pedido. Tente de novo.") from exc
    return out


def strip_comments(text: str) -> str:
    """Tira os comentários de linha de um .jsonc (as falas do jogo não têm // dentro de strings)."""
    return "\n".join(line for line in text.splitlines() if not line.strip().startswith("//"))


def read_dialogue(root: Path, lang: str) -> list[dict]:
    path = root / "resources" / "dialogue" / f"engineer_lines_{lang}.jsonc"
    try:
        return json.loads(strip_comments(path.read_text(encoding="utf-8")))
    except OSError:
        return []


def event_notes(root: Path) -> dict[str, str]:
    """Quando cada gatilho acontece, lido dos comentários de engineer_lines_en.jsonc."""
    notes, last = {}, ""
    try:
        text = (root / "resources" / "dialogue" / "engineer_lines_en.jsonc").read_text(encoding="utf-8")
    except OSError:
        return notes
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("// Quando:"):
            last = line[2:].strip()
        elif line.startswith("{") and last:
            found = re.search(r'"event":\s*"(\w+)"', line)
            if found:
                notes.setdefault(found.group(1), last)
    return notes


def other_engineers(root: Path, skip: str) -> str:
    out = []
    for path in sorted((root / "tools" / "data" / "engineers").glob("*.json")):
        sheet = read_json(path) or {}
        if sheet.get("id") and sheet["id"] != skip:
            out.append(f"- {sheet.get('name')}: {sheet.get('concept', '')}")
    return "\n".join(out) or "(nenhum ainda)"


def _line_schema() -> dict:
    text = {"type": "string"}
    return {"type": "object", "properties": {
        "category": {"type": "string", "enum": list(CATEGORIES)},
        "event": {"type": "string", "enum": list(EVENT_CATEGORY)},
        "expression": {"type": "string", "enum": list(REQUIRED)},
        "en": text, "ja": text, "pt": text,
    }, "required": ["category", "event", "expression", "en", "ja", "pt"]}


# Como o engenheiro de F1 de verdade fala no rádio (pesquisa de 2026-12-03: glossários da F1, a
# lista de mensagens permitidas da FIA e o que os engenheiros contam do trabalho): curto, calmo e
# operacional, a informação primeiro, e nada de falar à toa.
RADIO_RULES = (
    "Regras das falas — rádio de equipe de F1 de verdade: CURTAS e OBJETIVAS (1 ou 2 frases, de 3 a 12 palavras "
    "em inglês; as de grid podem ter um teste de rádio e uma instrução); a INFORMAÇÃO primeiro (o que aconteceu, "
    "o que fazer) e a personalidade depois, numa pitada só (uma palavra, um elogio seco, um apelido); nada de "
    "piada longa, bordão, monólogo nem quebrar a quarta parede. O engenheiro INSINUA para o piloto, SEM PRONOMES: "
    "em inglês, nada de we, us, our, you, your nem apelidos (kiddo); o estado dito seco (P1. Damage on the car. "
    "Position lost.) e a instrução no imperativo (Box this lap. Hold position. Keep this rhythm.), em conjuntos de "
    "frases curtas e AFIRMATIVAS (nada de pergunta, sermão ou hesitação); em português, sem nós nem você "
    "(infinitivo ou frase nominal: Manter a posição. Posição perdida.); em japonês, sem 私たち/俺たち/君, curto. "
    "Só o ESTADO DO CARRO E DA CORRIDA (posição, ritmo, "
    "pneus, danos, paradas, punições, bandeiras, resultado): nada de avisar o que o painel já mostra ao piloto "
    "(DRS liberado, bateria cheia, vácuo) — não escreva falas para drs_available nem slipstream. Vocabulário de "
    "rádio: box, gap, pace, delta, safety car, track limits, tyres/deg, copy. O áudio é gravado antes e é o mesmo toda "
    "vez, então SEM variáveis, chaves, emojis ou símbolos, e sem citar o que o gatilho não garante (nomes de "
    "pilotos, gaps, curva, volta ou posição exata; pode citar pole, P1/liderança, última volta, vitória e "
    "pódio quando o gatilho garante). en = como é dita no rádio; ja = japonês natural de rádio de equipe, curto; "
    "pt = a LEGENDA que aparece no jogo, em português do Brasil natural e curto (box, pneus, safety car, limites "
    "de pista, DRS, volta, bandeirada). Cada fala deve soar como ESTE personagem."
)


def _lines_brief(root: Path, per_category: int) -> str:
    notes = event_notes(root)
    events = "\n".join(f"- {ev} [{cat}]: {notes.get(ev, '')}" for ev, cat in EVENT_CATEGORY.items())
    # (sem a categoria cômica: o rádio de equipe só fala do estado do carro e da corrida)
    wanted = {key: desc for key, desc in CATEGORIES.items() if key != "comico"}
    cats = "\n".join(f"- {key} — {desc}" for key, desc in wanted.items())
    return (
        f"FALAS: escreva exatamente {per_category} falas para CADA uma das {len(wanted)} categorias:\n{cats}\n\n"
        "Cada fala tem: category; event (o gatilho do jogo em que ela toca — use gatilhos variados e coerentes "
        "com a categoria); expression (o retrato que acompanha a "
        "fala: neutral, talking, happy, angry, worried ou laughing); en (inglês, como é dita no rádio); ja "
        "(japonês natural, a mesma fala, no jeito de falar do personagem); pt (tradução em português do "
        "Brasil).\n"
        f"{RADIO_RULES}\n\n"
        f"Gatilhos do jogo [categoria usual]: quando acontecem\n{events}"
    )


def step_sheet(p: Paths, args) -> None:
    """Cria a ficha com o Claude Code: identidade, aparência, voz e falas."""
    if p.sheet.exists() and not args.refazer:
        raise ToolError(f"A ficha {p.sheet.name} já existe. Edite o arquivo, ou use --refazer para recriá-la.")
    text = {"type": "string"}
    voice = {"type": "object", "properties": {"instruct": text, "ref_text": text}, "required": ["instruct", "ref_text"]}
    schema = {"type": "object", "properties": {
        "name": text, "gender": {"type": "string", "enum": ["feminino", "masculino", "outro"]},
        "age": {"type": "integer"}, "role": text, "team": text, "concept": text, "personality": text,
        "speech_style": text, "look": text,
        "palette": {"type": "array", "items": text, "minItems": 3, "maxItems": 4},
        "voice_en": voice, "voice_ja": voice,
        "lines": {"type": "array", "items": _line_schema(), "minItems": (len(CATEGORIES) - 1) * args.por_categoria},
    }, "required": ["name", "gender", "age", "role", "team", "concept", "personality", "speech_style", "look",
                    "palette", "voice_en", "voice_ja", "lines"]}
    prompt = (
        "Crie UM engenheiro de corrida novo para o Speedoru.\n"
        f"Direção pedida: {args.direcao or 'livre'}\n\n"
        f"Engenheiros que já existem (o novo tem de ser bem diferente deles):\n{other_engineers(p.root, p.id)}\n\n"
        "Campos:\n"
        "- name: só o primeiro nome. role: o cargo, em português. team: nome de uma equipe FICTÍCIA.\n"
        "- concept: uma frase em português. personality e speech_style: em português, 2–3 frases cada.\n"
        "- look: EM INGLÊS, a descrição visual para o gerador de imagens — idade aparente, cabelo (cor, corte), "
        "olhos, traços marcantes, o headset de rádio da equipe e o uniforme (cores, corte, detalhes). Sem nomes "
        "de marcas, sem texto nem logotipo no uniforme. Só a aparência; pose e expressão são definidas depois.\n"
        "- palette: 3 ou 4 cores em hexadecimal (cabelo, uniforme, detalhe).\n"
        "- voice_en e voice_ja: instruct = descrição da voz EM INGLÊS para um modelo de voice design (idade, "
        "gênero, timbre, ritmo, atitude); ref_text = uma frase de referência de 150 a 220 caracteres em inglês "
        "(voice_en) e de 40 a 60 caracteres em japonês (voice_ja), no jeito de falar do personagem, sobre "
        "corrida, que NÃO seja nenhuma das falas.\n\n" + _lines_brief(p.root, args.por_categoria))
    say("Pedindo a ficha ao Claude Code (claude -p)…")
    data = ask_claude(prompt, schema, args.modelo_texto)
    sheet = {
        "id": p.id, "name": data["name"], "gender": data["gender"], "age": data["age"], "role": data["role"],
        "team": data["team"], "concept": data["concept"], "personality": data["personality"],
        "speech_style": data["speech_style"], "look": data["look"], "palette": data["palette"],
        "languages": ["en", "ja"],
        # a identidade de voz (a mesma em todos os idiomas) sai da descrição em inglês: a referência é
        # criada por VoiceDesign no primeiro "voz"
        "voice": {"identity": {"lang": "en", "language": "English", "seed": 42, **data["voice_en"]},
                  "seed": 42, "sampling": "equilibrado", "radio": dict(RADIO_DEFAULT)},
        "lines_source": "ficha",
        "image": {"provider": "auto", "model": ""},
        "lines": number_lines(data["lines"]),
    }
    write_json(p.sheet, sheet)
    say(f"Ficha gravada: {p.sheet.relative_to(p.root)} — {sheet['name']}, {sheet['role']} "
        f"({len(sheet['lines'])} falas).")


def number_lines(raw: list[dict]) -> list[dict]:
    count, out = {}, []
    for ln in raw:
        count[ln["event"]] = count.get(ln["event"], 0) + 1
        out.append({"id": f"{ln['event']}_{count[ln['event']]:02d}", "category": ln["category"],
                    "event": ln["event"], "expression": ln["expression"],
                    "text": {"en": ln["en"].strip(), "ja": ln["ja"].strip(), "pt": ln["pt"].strip()}})
    return out


def step_import(p: Paths, args) -> None:
    """Traz as falas de resources/dialogue/engineer_lines_<idioma>.jsonc para a ficha, com a categoria
    e a expressão de cada uma (pelo gatilho e pelo tom). Os arquivos de origem não são alterados.

    Uma ficha com "lines_source": "ficha" tem as falas escritas nela mesma (reescritas à mão): aí o
    importar recusa, para não apagar o trabalho, a não ser com --forcar."""
    sheet = load_sheet(p)
    if sheet.get("lines_source") == "ficha" and not getattr(args, "forcar", False):
        raise ToolError(f"As falas de {p.id} são escritas na própria ficha (\"lines_source\": \"ficha\"): o importar "
                        f"as trocaria pelas de resources/dialogue. Para importar mesmo assim, use --forcar.")
    by_lang = {lang: {ln["id"]: ln for ln in read_dialogue(p.root, lang)} for lang in sheet["languages"]}
    first = sheet["languages"][0]
    if not by_lang[first]:
        raise ToolError(f"Não achei resources/dialogue/engineer_lines_{first}.jsonc.")
    pt = translations(p.root)
    old = {ln["id"]: ln for ln in sheet["lines"]}
    lines = []
    for lid, src in by_lang[first].items():
        mood, event = src.get("mood", "neutral"), src["event"]
        category = MOOD_CATEGORY.get(mood) or EVENT_CATEGORY.get(event, "informacao")
        expression = MOOD_EXPRESSION.get(mood) or ("worried" if event in ALERT_EVENTS and category != "parabenizacao"
                                                   else CATEGORY_EXPRESSION[category])
        text = {lang: by_lang[lang][lid]["text"] for lang in sheet["languages"] if lid in by_lang[lang]}
        if lid in pt:
            text["pt"] = pt[lid]
        line = {"id": lid, "category": category, "event": event, "mood": mood, "expression": expression, "text": text}
        # o que já foi escrito à mão na ficha (versão falada, expressão trocada) continua valendo
        if lid in old:
            for key in ("spoken", "expression", "category"):
                if key in old[lid] and (key == "spoken" or args.manter):
                    line[key] = old[lid][key]
        lines.append(line)
    sheet["lines"] = lines
    write_json(p.sheet, sheet)
    tally = {}
    for ln in lines:
        tally[ln["category"]] = tally.get(ln["category"], 0) + 1
    say(f"{len(lines)} falas importadas para {p.sheet.relative_to(p.root)}: "
        + ", ".join(f"{k} {v}" for k, v in sorted(tally.items())))
    pending = [ln["id"] for ln in lines if any(spoken_text(ln, lang) is None for lang in sheet["languages"])]
    if pending:
        say(f"{len(pending)} falas têm {{variáveis}} e ainda não têm versão falada: rode o passo “faladas”.")


def translations(root: Path) -> dict[str, str]:
    """As traduções em português que estão nos comentários do arquivo japonês."""
    out, last = {}, ""
    try:
        text = (root / "resources" / "dialogue" / "engineer_lines_ja.jsonc").read_text(encoding="utf-8")
    except OSError:
        return out
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("// Tradução:"):
            last = line[len("// Tradução:"):].strip()
        elif line.startswith("{"):
            found = re.search(r'"id":\s*"(\w+)"', line)
            if found and last:
                out[found.group(1)] = last
            last = ""
    return out


def step_spoken(p: Paths, args) -> None:
    """Versão falada das falas com {variáveis}: a voz não sabe dizer “{driver}”, então o áudio diz uma
    versão sem a variável e o texto do rádio mostra a fala completa, com o valor."""
    sheet = load_sheet(p)
    langs = sheet["languages"]
    todo = [ln for ln in sheet["lines"] if any(spoken_text(ln, lang) is None for lang in langs)]
    if not todo:
        say("Todas as falas já podem ser ditas como estão.")
        return
    text = {"type": "string"}
    schema = {"type": "object", "properties": {"faladas": {"type": "array", "minItems": len(todo), "items": {
        "type": "object", "properties": {"id": text, **{lang: text for lang in langs}}, "required": ["id", *langs]}}},
        "required": ["faladas"]}
    listing = "\n".join(json.dumps({"id": ln["id"], **{lang: ln["text"].get(lang, "") for lang in langs}},
                                   ensure_ascii=False) for ln in todo)
    prompt = (
        f"Personagem: {sheet.get('name')}, {sheet.get('role', 'engenheiro de corrida')}. "
        f"{sheet.get('personality', '')} {sheet.get('speech_style', '')}\n\n"
        "As falas abaixo têm variáveis entre chaves ({driver}, {position}, {gap}, {laps_left}, {lap_time}, "
        "{seconds}, {piece}) que o jogo preenche no TEXTO do rádio. O ÁUDIO é gravado antes e não conhece o "
        "valor. Para cada fala, escreva a VERSÃO FALADA em cada idioma: a mesma fala, com o mesmo tom, a mesma "
        "piada e o mesmo tamanho aproximado, reescrita sem a variável (“Past {driver}, now P{position}.” → "
        "“You got past them, one place up.”; “{laps_left} laps left.” → “A few laps left.”). Não invente "
        "nomes, números nem posições. Mantenha o resto da fala o mais igual possível ao original. Sem chaves "
        "e sem símbolos.\n\n" + listing)
    say(f"Pedindo ao Claude Code a versão falada de {len(todo)} falas…")
    data = ask_claude(prompt, schema, args.modelo_texto)
    got = {item["id"]: item for item in data.get("faladas") or []}
    done = 0
    for ln in todo:
        item = got.get(ln["id"])
        if not item:
            continue
        spoken = {lang: item[lang].strip() for lang in langs if item.get(lang) and not PLACEHOLDER.search(item[lang])}
        if spoken:
            ln["spoken"] = {**(ln.get("spoken") or {}), **spoken}
            done += 1
    write_json(p.sheet, sheet)
    say(f"{done} de {len(todo)} falas ganharam versão falada (campo \"spoken\" na ficha).")


# ─────────────────────────────────────────────────────────────── retratos

EDGE_LABEL = {"left": "esquerda", "right": "direita", "top": "de cima"}
MARGIN = 0.025      # folga mínima entre a figura e as bordas esquerda, direita e de cima (fração da largura)


def cut_edges(im: Image.Image) -> list[str]:
    """As bordas (left, right, top) em que a figura está CORTADA: um trecho opaco contínuo encostado
    na borda. A de baixo não conta — é ali que o retrato termina, no quadril. Um fio de cabelo solto
    encostando não reprova; um ombro, um braço ou um punho, sim."""
    alpha = np.asarray(im.getchannel("A")) > 128
    h, w = alpha.shape
    band = max(2, round(min(w, h) * 0.003))
    need = max(6, round(min(w, h) * 0.012))
    rows = slice(0, h - round(h * 0.03))        # o cantinho de baixo é o corte do quadril
    lines = {"left": alpha[rows, :band].any(axis=1), "right": alpha[rows, -band:].any(axis=1),
             "top": alpha[:band].any(axis=0)}
    out = []
    for name, line in lines.items():
        padded = np.concatenate([[False], line, [False]]).astype(np.int8)
        change = np.flatnonzero(np.diff(padded))
        runs = change[1::2] - change[0::2]
        if len(runs) and runs.max() >= need:
            out.append(name)
    return out


def cut_text(cut: list[str]) -> str:
    return "cortado na borda " + " e ".join(EDGE_LABEL[c] for c in cut)


def placed(im: Image.Image, scale: float, dx: int, dy: int) -> Image.Image:
    """A figura reduzida por `scale` (presa embaixo, no centro) e deslocada por (dx, dy)."""
    if scale == 1.0 and dx == 0 and dy == 0:
        return im
    w, h = im.size
    small = im if scale == 1.0 else im.resize((max(1, round(w * scale)), max(1, round(h * scale))), Image.LANCZOS)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    out.paste(small, (round((w - small.width) / 2 + dx * scale), h - small.height + round(dy * scale)))
    return out


def frame_scale(images: dict, shifts: dict, cut: dict) -> float:
    """A redução (uma só, para todas as expressões ficarem na mesma escala) que deixa a folga mínima
    nas bordas esquerda, direita e de cima. Imagem cortada não entra na conta: reduzir não devolve o
    que a borda comeu, só mostraria o corte no meio da tela — ela tem de ser gerada de novo."""
    scale = 1.0
    for name, im in images.items():
        if cut.get(name):
            continue
        w, h = im.size
        dx, dy = shifts.get(name, (0, 0))
        x0, y0, x1, _ = figure_box(im)
        need = MARGIN * w
        for gap in (x0 + dx, w - x1 - dx):
            if gap < w / 2:
                scale = min(scale, (w / 2 - need) / max(w / 2 - gap, 1))
        scale = min(scale, (h - need) / max(h - (y0 + dy), 1))
    return max(0.8, min(1.0, scale))


ROOM = 0.10         # espaço que o neutro deixa de cada lado para os gestos das outras expressões


def give_room(base_path: Path, meta: dict) -> bool:
    """Reduz a figura do retrato neutro (presa embaixo, no centro) até sobrar espaço dos lados e em
    cima para os gestos: as outras expressões são redesenhadas na mesma escala e posição do neutro,
    então um neutro que enche a tela obriga o punho erguido a sair dela. Só reenquadra o que é
    questão de escala; um neutro CORTADO pela borda tem de ser gerado de novo. Devolve True se mudou."""
    im = Image.open(base_path).convert("RGBA")
    if cut_edges(im):
        return False
    w, h = im.size
    x0, y0, x1, _ = figure_box(im)
    scale = 1.0
    for gap in (x0, w - x1):
        if gap < w / 2:
            scale = min(scale, (w / 2 - ROOM * w) / max(w / 2 - gap, 1))
    scale = min(scale, (h - ROOM * w) / max(h - y0, 1))
    scale = max(0.7, scale)
    if scale > 0.985:
        return False
    original = base_path.with_name(f"{BASE}_original.png")
    if not original.exists():
        im.save(original)
    placed(im, scale, 0, 0).save(base_path)
    info = meta.setdefault(BASE, {})
    info["reframed"] = round(scale * float(info.get("reframed") or 1.0), 4)
    info["created"] = time.strftime("%Y-%m-%dT%H:%M:%S")
    say(f"  {BASE}: figura reduzida a {scale:.0%} para deixar espaço para os gestos")
    return True


def step_portraits(p: Paths, args) -> None:
    sheet = load_sheet(p)
    if not sheet.get("look"):
        raise ToolError("A ficha não tem \"look\" (a descrição visual em inglês).")
    wanted = expressions_of(sheet)
    only = set(args.so.split(",")) if args.so else None
    image_cfg = sheet.get("image") or {}
    provider = args.provedor or image_cfg.get("provider") or "auto"
    model = args.modelo_imagem or image_cfg.get("model") or ""
    attempts = max(1, int(getattr(args, "tentativas", 2) or 1))
    meta = read_json(p.source / "meta.json", {})
    p.source.mkdir(parents=True, exist_ok=True)

    def make(name: str, prompt: str, refs: list[bytes]) -> None:
        cut = []
        for attempt in range(1, attempts + 1):
            hint = ""
            if cut:     # a tentativa anterior saiu cortada: pede a figura menor
                hint = ("\n\nIMPORTANT: the previous attempt was cropped by the " + " and ".join(cut) + " edge of "
                        "the image. Zoom out and draw the figure smaller, so that the whole head, both arms and "
                        "both hands are inside the image with empty space at the left, right and top edges.")
            say(f"  {name}: gerando ({pick_provider(provider)})" + (f", tentativa {attempt} de {attempts}" if attempt > 1 else "") + "…")
            img, info = generate_image(prompt + hint, refs, provider, model)
            cut = cut_edges(img)
            info.update(cut=cut, attempts=attempt)
            img.save(p.source / f"{name}.png")
            meta[name] = info
            write_json(p.source / "meta.json", meta)
            say(f"  {name}: pronto em {info['seconds']} s ({info['model']})"
                + (f" — ⚠ {info['note']}" if info["note"] else "") + (f" — ✗ {cut_text(cut)}" if cut else ""))
            if not cut:
                break

    base_path = p.source / f"{BASE}.png"
    redo_base = args.refazer and (only is None or BASE in only)
    reframe = bool(getattr(args, "reenquadrar", False))
    if redo_base or not base_path.exists():
        make(BASE, f"{STYLE}\n\nCharacter: {sheet['look']}\n\nExpression and pose: {wanted[BASE]}.", [])
        reframe = True
    reframed = reframe and give_room(base_path, meta)
    if reframed:
        write_json(p.source / "meta.json", meta)
    base_bytes = base_path.read_bytes()
    for name, desc in wanted.items():
        if name == BASE or (only is not None and name not in only):
            continue
        # um neutro reenquadrado muda a escala: as expressões antigas não servem mais
        if (p.source / f"{name}.png").exists() and not args.refazer and not reframed:
            continue
        make(name, f"{SAME}\n\nNew expression and pose: {desc}.\n\nCharacter (for reference): {sheet['look']}",
             [base_bytes])
    step_harmonize(p, args)


def step_harmonize(p: Paths, args) -> None:
    """Das imagens de origem aos retratos do jogo: mesma tela, mesma escala, a figura inteira dentro
    do quadro com folga, cabeça no mesmo lugar e cores iguais às do retrato neutro. Lê sempre das
    origens, para os ajustes não se acumularem."""
    sheet = load_sheet(p)
    wanted = expressions_of(sheet)
    missing = [n for n in wanted if not (p.source / f"{n}.png").exists()]
    if BASE in missing:
        raise ToolError("Ainda não há retrato neutro: rode o passo “retratos”.")
    if missing:
        say(f"⚠ Expressões ainda sem imagem: {', '.join(missing)}")
    images = {n: Image.open(p.source / f"{n}.png").convert("RGBA") for n in wanted if n not in missing}
    size = images[BASE].size
    images = {n: fit_canvas(im, size) for n, im in images.items()}
    cut = {n: cut_edges(im) for n, im in images.items()}
    shifts = {}
    if not args.sem_alinhar:
        bx, by = head_anchor(images[BASE])
        for name, im in images.items():
            x, y = head_anchor(im, near_x=bx)
            dx, dy = round(bx - x), max(0, round(by - y))      # para cima não: abriria um vão embaixo
            # só deslocamentos pequenos (até 2% da tela): acima disso é pose, não enquadramento
            if name != BASE and abs(dx) <= size[0] * 0.02 and dy <= size[1] * 0.02:
                shifts[name] = (dx, dy)
    scale = frame_scale(images, shifts, cut)
    images = {n: placed(im, scale, *shifts.get(n, (0, 0))) for n, im in images.items()}
    left = {n: 0.0 for n in images}
    if not args.sem_harmonizar and len(images) > 1:
        images, left = harmonize(images, BASE)
    # O vazio que sobra em cima (o neutro foi reduzido para caber os gestos) sai, igual em todas as
    # expressões: a tela termina logo acima do ponto mais alto de qualquer uma delas, com a folga.
    tops = [figure_box(im)[1] for n, im in images.items() if not cut[n]] or [0]
    crop_top = max(0, min(tops) - round(MARGIN * size[0]))
    if crop_top:
        images = {n: im.crop((0, crop_top, size[0], size[1])) for n, im in images.items()}
    width = round(size[0] * args.altura / size[1])      # --altura é a da tela 2:3 inteira; a largura não muda
    out_size = (width, round((size[1] - crop_top) * width / size[0]))
    p.portraits.mkdir(parents=True, exist_ok=True)
    for name, im in images.items():
        im.resize(out_size, Image.LANCZOS).save(p.portraits / f"{name}.png", optimize=True)
    report = {"size": list(out_size), "source_size": list(size), "harmonized": not args.sem_harmonizar,
              "scale": round(scale, 4), "crop_top": crop_top,
              "expressions": {n: {"shift": list(shifts.get(n, (0, 0))), "delta_e": round(left[n], 2), "cut": cut[n]}
                              for n in images}}
    write_json(p.work / "portraits.json", report)
    say(f"Retratos em {p.portraits.relative_to(p.root)} ({out_size[0]}×{out_size[1]}"
        + (f", figura reduzida a {scale:.0%} para caber com folga" if scale < 0.999 else "") + "): " + ", ".join(
        f"{n} (ΔE {left[n]:.1f}" + (f", deslocado {shifts[n]}" if shifts.get(n, (0, 0)) != (0, 0) else "") + ")"
        for n in images))
    for name, sides in cut.items():
        if sides:
            say(f"  ✗ {name}: {cut_text(sides)} — gere de novo (retratos --so {name} --refazer)")
    contact_sheet(p, sheet)


def contact_sheet(p: Paths, sheet: dict) -> Path | None:
    """Folha de contato para conferir a olho: todas as expressões lado a lado e, embaixo, o rosto."""
    names = [n for n in expressions_of(sheet) if (p.portraits / f"{n}.png").exists()]
    if not names:
        return None
    ims = [Image.open(p.portraits / f"{n}.png").convert("RGBA") for n in names]
    w, h = ims[0].size
    th = 480
    tw = round(w * th / h)
    fx, fy, fs, _ = face_rect(ims[0], sheet)
    sheet_im = Image.new("RGB", (tw * len(ims), th + tw + 26), (38, 26, 60))
    draw = ImageDraw.Draw(sheet_im)
    for i, (name, im) in enumerate(zip(names, ims)):
        thumb = im.resize((tw, th), Image.LANCZOS)
        sheet_im.paste(thumb, (i * tw, 0), thumb)
        face = im.crop((fx, fy, fx + fs, fy + fs)).resize((tw, tw), Image.LANCZOS)
        sheet_im.paste(face, (i * tw, th), face)
        draw.text((i * tw + 6, th + tw + 6), name, fill=(235, 235, 245))
    out = p.work / "contact_sheet.png"
    sheet_im.save(out)
    say(f"Folha de contato: {out.relative_to(p.root)}")
    return out


# ─────────────────────────────────────────────────────────────── voz (servidor de voz dos engenheiros)
#
# UMA voz por personagem, com emoção. Antes, cada tom tinha um perfil de voz próprio (a descrição
# dita naquele tom, por VoiceDesign) e cada fala era clonada do perfil do seu tom: cada perfil saía
# com um timbre diferente, e parecia uma pessoa diferente a cada fala. Agora timbre e emoção vêm de
# lugares separados:
#
#   identidade   um áudio calmo do personagem (tools/data/engineers/<id>/voice_identity.wav) vira um
#                vetor de locutor (voice_identity.npy). É o MESMO em todas as falas, em todos os tons
#                e em todos os idiomas.
#   emoção       uma instrução por fala, a do tom da fala ("furiosa, gritando…"), que o
#                Qwen3-TTS-CustomVoice segue mantendo o timbre do vetor.
#   conferência  cada fala gerada é comparada com a referência da identidade por um verificador de
#                locutor independente; a que fica abaixo do limiar é refeita com a seed seguinte e, se
#                ainda assim fugir, fica marcada ("conferir" acusa).
#
# Quem gera é tools/engineer_voice_server.py (porta 8766). O servidor de modelos do assets-pipeline
# (porta 8765) só é usado para CRIAR a referência de uma identidade nova a partir de uma descrição.

# As instruções (em inglês, valem para todos os idiomas). Rádio de equipe de verdade é curto e
# controlado: o engenheiro não grita nem faz piada longa. Por isso o bravo é "seco e duro" (não
# berrando), o debochado é humor seco, e a alegria comum (ultrapassagem, pódio) é "satisfeito"; o
# eufórico (exultante) fica para vitória, liderança e volta mais rápida, pelo campo "tone" da fala.
TONES = {
    "calm": {"label": "calmo", "gain_db": 0.0,
             "instruct": "Speak in a calm, steady, matter-of-fact tone over the team radio, relaxed and clear."},
    "firm": {"label": "firme", "gain_db": 1.0,
             "instruct": "Speak firmly and urgently over the team radio: clear, clipped and commanding, emphasis on "
                         "the key words, brisk pace, no hesitation."},
    "pleased": {"label": "satisfeito", "gain_db": 1.0,
                "instruct": "Speak with warm, upbeat satisfaction over the team radio: pleased and encouraging, "
                            "energetic but controlled."},
    "excited": {"label": "eufórico", "gain_db": 2.5,
                "instruct": "Shout with pure joy over the team radio: ecstatic and cheering, laughing, very high "
                            "energy and loud."},
    "angry": {"label": "bravo", "gain_db": 2.0,
              "instruct": "Speak sharply and sternly over the team radio: clearly annoyed, clipped and forceful, "
                          "raised voice, but in control."},
    "tense": {"label": "tenso", "gain_db": 0.5,
              "instruct": "Speak tense and urgent over the team radio: alarmed and focused, quick, a little "
                          "breathless."},
    "playful": {"label": "debochado", "gain_db": 0.5,
                "instruct": "Speak with dry, amused humour over the team radio: a light chuckle, teasing but brief."},
    "flustered": {"label": "sem graça", "gain_db": 0.5,
                  "instruct": "Speak a little flustered and embarrassed: a short hesitation, defensive, trying to hide "
                              "being pleased."},
}
EXPRESSION_TONE = {"neutral": "calm", "talking": "firm", "happy": "pleased", "angry": "angry",
                   "worried": "tense", "laughing": "playful", "flustered": "flustered"}
# Limiar de timbre: similaridade (cosseno) mínima entre a fala e a referência da identidade (ou a
# âncora do idioma), por verificador. Calibrado em 2026-12-03: Kaede × Genzo fica entre 0,1 e 0,3 no
# ECAPA, e os perfis antigos por tom — o "parece outra pessoa" — tinham médias de 0,1 a 0,46 nos tons
# mais afastados; com a identidade fixa, as falas ficam entre 0,5 e 0,8.
TIMBRE_MIN = {"ecapa": 0.45, "wavlm": 0.85}
TIMBRE_TRIES = 3


def line_tone(line: dict) -> str:
    """O tom em que a fala é dita: o campo "tone" da fala, ou o que a expressão do retrato pede."""
    tone = line.get("tone") or EXPRESSION_TONE.get(line.get("expression") or CATEGORY_EXPRESSION.get(
        line.get("category"), BASE), "calm")
    return tone if tone in TONES else "calm"


def identity_files(work: Path) -> tuple[Path, Path]:
    """(referência .wav, vetor .npy) da identidade de voz de um engenheiro."""
    return work / "voice_identity.wav", work / "voice_identity.npy"


def identity_cfg(sheet: dict) -> dict:
    return (sheet.get("voice") or {}).get("identity") or {}


def identity_lang(sheet: dict) -> str:
    """O idioma em que a referência da identidade foi falada (código: en, ja…)."""
    ident = identity_cfg(sheet)
    if ident.get("lang"):
        return ident["lang"]
    by_name = {v: k for k, v in TTS_LANGUAGE.items()}
    return by_name.get(ident.get("language") or "", (sheet.get("languages") or ["en"])[0])


def anchor_path(work: Path, sheet: dict, lang: str) -> Path:
    """Com o que as falas de um idioma são comparadas para conferir o timbre: no idioma da
    referência, a própria referência; nos outros, a "âncora" — a identidade dizendo uma frase calma
    naquele idioma (voice_identity_<idioma>.wav). O verificador de locutor perde pontos só por
    trocar de idioma (medido: a mesma voz em japonês contra a referência em inglês fica ~0,15
    abaixo), então comparar japonês com japonês mede o timbre, não o idioma."""
    if lang == identity_lang(sheet):
        return identity_files(work)[0]
    return work / f"voice_identity_{lang}.wav"


# a frase da âncora de cada idioma (calma, neutra, não é fala do jogo)
ANCHOR_TEXT = {
    "en": "Radio check. Tyres are warm, the car feels good, and we are right on plan. Keep it steady and bring it home.",
    "ja": "無線チェック。タイヤは温まってるし、マシンの調子もいい。予定通りだよ。落ち着いて、最後まで走り切ろう。",
    "pt": "Teste de rádio. Pneus aquecidos, o carro está bom e estamos dentro do plano. Mantenha o ritmo e traga o carro para casa.",
    "es": "Prueba de radio. Los neumáticos están calientes, el coche va bien y vamos según el plan. Mantén el ritmo y tráelo a casa.",
    "fr": "Essai radio. Les pneus sont chauds, la voiture est bonne et on suit le plan. Garde le rythme et ramène-la à la maison.",
    "it": "Prova radio. Le gomme sono calde, la macchina va bene e siamo nei piani. Mantieni il ritmo e portala a casa.",
    "de": "Funkcheck. Die Reifen sind warm, das Auto fühlt sich gut an und wir liegen im Plan. Bleib ruhig und bring es nach Hause.",
    "ko": "무전 확인. 타이어는 따뜻하고 차 상태도 좋아. 계획대로 가고 있어. 침착하게 끝까지 가져와.",
    "zh": "无线电检查。轮胎已经热了，赛车状态很好，一切按计划进行。保持节奏，把车安全带回来。",
    "ru": "Проверка связи. Шины прогреты, машина в порядке, всё идёт по плану. Держи темп и привези её домой.",
}


def tone_spec(sheet: dict, eid: str, lang: str, tone: str) -> dict | None:
    """Como as falas de um tom são ditas neste idioma: a identidade (o timbre, igual em tudo), a
    instrução de emoção do tom, seed, amostragem e ganho. None se a ficha não tem voz."""
    voice = sheet.get("voice") or {}
    ident = identity_cfg(sheet)
    if not ident:
        return None
    tone = tone if tone in TONES else "calm"
    over = (voice.get("tones") or {}).get(tone) or {}
    instruct = over.get("instruct") or TONES[tone]["instruct"]
    if voice.get("delivery"):          # o jeito do personagem, igual em todos os tons
        instruct = f"{instruct} {voice['delivery'].strip()}"
    if voice.get("emotion") is False:
        instruct = TONES["calm"]["instruct"]
    return {"name": ident.get("id") or f"{eid}@sem-identidade", "tone": tone, "instruct": instruct,
            "language": TTS_LANGUAGE.get(lang, "Auto"), "seed": int(voice.get("seed", 42)),
            "sampling": voice.get("sampling", "equilibrado"),
            "gain_db": float(over.get("gain_db", TONES[tone]["gain_db"])),
            "identity": str(identity_files(Paths(ROOT, eid).work)[0]),
            "reference": str(anchor_path(Paths(ROOT, eid).work, sheet, lang))}


def line_spec(sheet: dict, eid: str, lang: str, line: dict) -> dict | None:
    spec = tone_spec(sheet, eid, lang, line_tone(line))
    if spec and line.get("instruct"):     # instrução própria da fala (ex.: "sussurrando"), além do tom
        spec = {**spec, "instruct": f"{spec['instruct']} {line['instruct'].strip()}"}
    return spec


def tones_in_use(sheet: dict) -> list[str]:
    used = {line_tone(ln) for ln in sheet["lines"]}
    return [t for t in TONES if t in used or t == "calm"]


def tone_samples(sheet: dict, lang: str) -> dict[str, str]:
    """Uma fala de amostra por tom (a primeira com um tamanho bom para ouvir a diferença)."""
    typical = {"calm": "informacao", "firm": "instrucao", "pleased": "parabenizacao", "excited": "parabenizacao",
               "angry": "repreensao", "playful": "comico"}
    low, high = (14, 50) if lang in ("ja", "zh", "ko") else (35, 120)
    out = {}
    for tone in tones_in_use(sheet):
        lines = [ln for ln in sheet["lines"] if line_tone(ln) == tone and spoken_text(ln, lang)]
        # de preferência uma fala da categoria típica do tom (a comemoração para o eufórico…) e nem
        # curta nem longa demais
        lines.sort(key=lambda ln: (ln.get("category") != typical.get(tone),
                                   not low <= len(spoken_text(ln, lang)) <= high))
        if lines:
            out[tone] = lines[0]["id"]
    return out


def server_json(server: str, route: str, body: dict | None = None, timeout: int = 1800) -> dict:
    data = json.dumps(body, ensure_ascii=False).encode("utf-8") if body is not None else None
    status, raw = _request(server + route, data, {"Content-Type": "application/json"}, timeout)
    if status == 0:
        design = server.rstrip("/") == DESIGN_SERVER.rstrip("/")
        start = (f"{PIPELINE / 'iniciar-personagens.bat'}" if design
                 else "pelo estúdio (Servidores de voz → Ligar), com --ligar aqui, ou na máquina dele com "
                      "tools/engineer_voice.bat")
        raise ToolError(
            f"O servidor {'de modelos' if design else 'de voz'} não respondeu em {server} "
            f"({raw.decode('utf-8', 'replace')[:120]}).\n"
            f"Ligue-o e rode de novo (o que já foi gerado é aproveitado):\n  {start}")
    if status != 200:
        raise ToolError(f"O servidor recusou {route} (HTTP {status}): {_api_message(raw)}")
    return json.loads(raw)


def read_wav(path: Path) -> tuple[np.ndarray, int]:
    """(amostras mono de −1 a 1, taxa) de um WAV PCM de 16 bits."""
    with wave.open(str(path), "rb") as w:
        rate, width, channels = w.getframerate(), w.getsampwidth(), w.getnchannels()
        raw = w.readframes(w.getnframes())
    if width != 2:
        raise ToolError(f"{path.name}: só WAV de 16 bits.")
    x = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768
    if channels > 1:
        x = x.reshape(-1, channels).mean(axis=1)
    return x, rate


def wav_info(path: Path) -> dict:
    """Duração e nível de um WAV PCM de 16 bits; "problem" diz o que há de errado, se houver."""
    try:
        with wave.open(str(path), "rb") as w:
            frames, rate, width, channels = w.getnframes(), w.getframerate(), w.getsampwidth(), w.getnchannels()
            raw = w.readframes(frames)
    except (wave.Error, OSError, EOFError) as exc:
        return {"problem": f"WAV inválido ({exc})", "duration": 0.0}
    info = {"duration": round(frames / rate, 2) if rate else 0.0, "rate": rate, "channels": channels, "problem": None}
    if frames == 0:
        info["problem"] = "sem áudio"
    elif width == 2:
        x = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768
        info["peak"] = round(float(np.abs(x).max()), 3)
        info["rms"] = round(float(np.sqrt((x ** 2).mean())), 4)
        if info["peak"] < 0.01:
            info["problem"] = "mudo"
        elif info["duration"] < 0.25:
            info["problem"] = "curto demais"
        else:
            # silêncio no começo e no fim (abaixo de −40 dB do trecho mais alto, em janelas de 20 ms)
            if channels > 1:
                x = x.reshape(-1, channels).mean(axis=1)
            win = max(1, int(0.02 * rate))
            n = len(x) // win
            if n >= 2:
                level = 20 * np.log10(np.maximum(np.sqrt((x[:n * win].reshape(n, win) ** 2).mean(axis=1)), 1e-9))
                loud = np.nonzero(level > level.max() - 40)[0]
                if len(loud):
                    info["lead_s"] = round(loud[0] * win / rate, 2)
                    info["tail_s"] = round((n - 1 - loud[-1]) * win / rate, 2)
                    if info["lead_s"] > SILENCE_MAX or info["tail_s"] > SILENCE_MAX:
                        info["problem"] = (f"silêncio longo (começo {info['lead_s']:.2f} s, fim "
                                           f"{info['tail_s']:.2f} s)")
    return info


SILENCE_MAX = 0.6      # s de silêncio aceitos no começo ou no fim de uma fala


def pace_problem(text: str, duration: float) -> str | None:
    """Duração absurda para o texto: fala cortada (rápida demais) ou em loop (lenta demais)."""
    cjk = len(re.findall(r"[぀-ヿ㐀-鿿가-힯]", text))
    expected = cjk / 7.5 + (len(text) - cjk) / 15.0      # ritmo médio: 7,5 caracteres CJK ou 15 latinos por segundo
    if duration <= 0 or expected <= 0:
        return None
    if duration < max(0.3, expected * 0.35):
        return f"curto demais para o texto ({duration:.1f} s; esperado ≈{expected:.1f} s) — fala cortada?"
    if duration > max(4.0, expected * 2.6):
        return f"longo demais para o texto ({duration:.1f} s; esperado ≈{expected:.1f} s) — repetição ou loop?"
    return None


def _decode_audio(data_url: str) -> bytes:
    return base64.b64decode(data_url.split(",", 1)[1] if "," in data_url else data_url)


def _audio_url(data: bytes) -> str:
    return "data:audio/wav;base64," + base64.b64encode(data).decode("ascii")


def _with_gain(wav_bytes: bytes, gain_db: float) -> bytes:
    """Sobe (ou desce) o volume: o servidor iguala o nível de todas as falas, e uma bronca gritada
    tem de soar mais alta que um aviso calmo. O ganho encolhe o que for preciso para não estourar."""
    if not gain_db:
        return wav_bytes
    with wave.open(io.BytesIO(wav_bytes), "rb") as w:
        params, raw = w.getparams(), w.readframes(w.getnframes())
    if params.sampwidth != 2:
        return wav_bytes
    x = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768
    peak = float(np.abs(x).max()) if len(x) else 0.0
    gain = 10 ** (gain_db / 20)
    if peak * gain > 0.97:
        gain = max(1.0, 0.97 / peak) if gain_db > 0 else gain
    out = io.BytesIO()
    with wave.open(out, "wb") as w:
        w.setparams(params)
        w.writeframes((np.clip(x * gain, -1, 1) * 32767).astype("<i2").tobytes())
    return out.getvalue()


def ensure_profile(server: str, spec: dict, save_ref: Path | None = None) -> dict:
    """Cria um perfil por descrição (VoiceDesign) no servidor de modelos do assets-pipeline, ou
    reutiliza o que já existe com esse nome (nunca sobrescreve). Só serve para criar a referência
    de uma identidade nova."""
    res = server_json(server, "/qwen3-tts/voices", {
        "name": spec["name"], "source": "design", "speaker": "Aiden", "instruct": spec.get("instruct", ""),
        "ref_text": spec.get("ref_text", ""), "language": spec["language"], "seed": int(spec["seed"]),
        "overwrite": False})
    if save_ref is not None and res.get("reference_audio"):
        save_ref.parent.mkdir(parents=True, exist_ok=True)
        save_ref.write_bytes(_decode_audio(res["reference_audio"]))
    return res


def can_design(server: str, design_server: str | None = None) -> tuple[str | None, str]:
    """Quem cria a referência de uma voz nova pela descrição (VoiceDesign): ("voz", endereço) se o
    servidor de voz em uso tem o modelo; ("modelos", endereço) se é o servidor de modelos do
    assets-pipeline que está no ar; (None, o que fazer) se ninguém pode."""
    design_server = (design_server or DESIGN_SERVER).rstrip("/")
    status, raw = _request(server + "/health", None, {}, 8)
    if status == 200:
        try:
            if "design" in (json.loads(raw).get("features") or []):
                return "voz", server
        except ValueError:
            pass
    status, _ = _request(design_server + "/health", None, {}, 4)
    if status == 200:
        return "modelos", design_server
    return None, (f"Para criar uma voz nova pela descrição é preciso o modelo VoiceDesign, e ninguém o tem no ar: o "
                  f"servidor de voz em uso ({server}) não tem a pasta Qwen3-TTS-12Hz-1.7B-VoiceDesign na pasta de "
                  f"modelos dele, e o servidor de modelos não respondeu em {design_server}.\n"
                  f"Copie essa pasta para os modelos do servidor de voz e reinicie-o, ou ligue\n"
                  f"  {PIPELINE / 'iniciar-personagens.bat'}")


def design_reference(server: str, design_server: str | None, spec: dict, save_ref: Path) -> dict:
    """Cria a referência de uma identidade nova pela descrição: no servidor de voz em uso, se ele tem
    o VoiceDesign; senão, como perfil no servidor de modelos do assets-pipeline."""
    who, where = can_design(server, design_server)
    if who is None:
        raise ToolError(where)
    if who == "modelos":
        return ensure_profile(where, spec, save_ref)
    res = server_json(server, "/design", {"text": spec["ref_text"], "instruct": spec["instruct"],
                                          "language": spec["language"], "seed": int(spec["seed"])}, timeout=1200)
    save_ref.parent.mkdir(parents=True, exist_ok=True)
    save_ref.write_bytes(_decode_audio(res["reference_audio"]))
    return {**res, "reused": False}


def ensure_identity(server: str, p: Paths, design_server: str | None = None) -> bool:
    """Garante a identidade de voz do engenheiro: a referência (.wav), o vetor (.npy), o id dela
    na ficha (voice.identity.id) e a âncora de cada idioma. Devolve True se criou algo. A
    referência que já existe nunca é trocada: para outra voz, apague voice_identity.* (ou use
    "Outra voz" no estúdio)."""
    sheet = load_sheet(p)
    voice = sheet.setdefault("voice", {})
    ident = voice.get("identity") or {}
    ref, vec = identity_files(p.work)
    created = False
    profiles = voice.get("profiles") or {}
    if not ident and profiles:          # ficha no formato antigo (um perfil por idioma): a do 1º idioma
        lang = next((x for x in sheet["languages"] if x in profiles), next(iter(profiles)))
        old_prof = profiles[lang]
        ident = {"lang": lang, "language": old_prof.get("language") or TTS_LANGUAGE.get(lang, "Auto"),
                 "seed": int(old_prof.get("seed", 42)), "instruct": old_prof.get("instruct", ""),
                 "ref_text": old_prof.get("ref_text", ""), "profile": old_prof.get("name")}
    if not ref.exists():
        # ficha antiga: a voz calma (voice_ref_<idioma do perfil>.wav) que já existe vira a identidade
        old = p.work / f"voice_ref_{ident.get('lang')}.wav" if (profiles and not voice.get("identity")) else None
        if old is not None and old.exists():
            shutil.copyfile(old, ref)
            say(f"A voz calma antiga ({old.name}) virou a referência da identidade de voz.")
        elif ident.get("instruct") and ident.get("ref_text"):
            spec = {"name": ident.get("profile") or f"speedoru_{p.id}_identidade_s{int(ident.get('seed', 42))}",
                    "instruct": ident["instruct"], "ref_text": ident["ref_text"],
                    "language": ident.get("language") or TTS_LANGUAGE.get(sheet["languages"][0], "Auto"),
                    "seed": int(ident.get("seed", 42))}
            t0 = time.time()
            res = design_reference(server, design_server, spec, ref)
            say(f"Referência da identidade de voz “{spec['name']}” "
                + ("reutilizada" if res.get("reused", True) else f"criada em {time.time() - t0:.0f} s")
                + (f" — ⚠ {res['warning']}" if res.get("warning") else ""))
            ident["profile"] = spec["name"]
            ident["origem"] = f"criada pela descrição da ficha (VoiceDesign), seed {spec['seed']}"
        else:
            raise ToolError(f"{p.id}: sem identidade de voz. Ponha a referência em {ref} (5–15 s de fala calma) "
                            f"ou descreva a voz em voice.identity.instruct + ref_text na ficha.")
        created = True
    if created or not vec.exists() or not ident.get("id"):
        res = server_json(server, "/identity", {"audio": _audio_url(ref.read_bytes())}, timeout=600)
        raw = base64.b64decode(res["xvector"])
        vec.write_bytes(_npy_bytes(np.frombuffer(raw, dtype="<f4")))
        ident["id"] = f"{p.id}@{hashlib.sha1(raw).hexdigest()[:10]}"
        ident.setdefault("reference", ref.name)
        sheet = load_sheet(p)
        sheet.setdefault("voice", {})["identity"] = {**(sheet["voice"].get("identity") or {}), **ident}
        write_json(p.sheet, sheet)
        say(f"Identidade de voz de {p.id}: {ident['id']} ({res.get('duration', '?')} s de referência).")
        created = True
    return ensure_anchors(server, p) or created


def ensure_anchors(server: str, p: Paths, tries: int = 3) -> bool:
    """Gera a âncora de cada idioma da ficha que não é o da referência: a identidade dizendo
    ANCHOR_TEXT no tom calmo. Das `tries` seeds, fica a que mais se parece com a referência (o
    número vai para a ficha: voice.identity.anchors.<idioma>). Uma âncora que existe não é refeita
    enquanto a identidade for a mesma."""
    sheet = load_sheet(p)
    ident = identity_cfg(sheet)
    ref = identity_files(p.work)[0]
    anchors = dict(ident.get("anchors") or {})
    made = False
    for lang in sheet["languages"]:
        dest = anchor_path(p.work, sheet, lang)
        if dest == ref or (dest.exists() and (anchors.get(lang) or {}).get("identity") == ident.get("id")):
            continue
        text = ANCHOR_TEXT.get(lang) or next((spoken_text(ln, lang) for ln in sheet["lines"]
                                             if line_tone(ln) == "calm" and spoken_text(ln, lang)), None)
        if not text:
            continue
        spec = tone_spec(sheet, p.id, lang, "calm")
        best = None
        for k in range(tries):
            res = server_json(server, "/tts", {"text": text, "language": spec["language"],
                                               "xvector": identity_vector(Path(spec["identity"])),
                                               "instruct": TONES["calm"]["instruct"], "seed": spec["seed"] + k,
                                               "sampling": spec["sampling"]})
            data = _decode_audio(res["audio"])
            (score,), judge = timbre_scores(server, ref, [data])
            if best is None or score > best[0]:
                best = (score, data, spec["seed"] + k, judge)
        dest.write_bytes(best[1])
        anchors[lang] = {"identity": ident.get("id"), "seed": best[2], "text": text,
                         "timbre_vs_referencia": best[0], "juiz": best[3]}
        say(f"[{lang}] âncora da identidade (a mesma voz, calma, em {lang}): seed {best[2]}, "
            f"similaridade com a referência {best[0]:.2f}")
        made = True
    if made:
        sheet = load_sheet(p)
        sheet["voice"]["identity"]["anchors"] = anchors
        write_json(p.sheet, sheet)
    return made


def _npy_bytes(arr: np.ndarray) -> bytes:
    buf = io.BytesIO()
    np.save(buf, arr.astype(np.float32))
    return buf.getvalue()


def identity_vector(p_or_ref: Path) -> str:
    """O vetor da identidade em base64 (float32), lido do .npy ao lado da referência."""
    vec = np.load(p_or_ref.with_suffix(".npy")).astype("<f4")
    return base64.b64encode(vec.tobytes()).decode("ascii")


def prepare_voices(server: str, p: Paths, lang: str, save_choice=None, tries: int = 0) -> int:
    """Garante a identidade de voz (a mesma para todos os idiomas). Devolve 1 se criou algo.
    (`lang`, `save_choice` e `tries` ficam por compatibilidade: não há mais um perfil por tom.)"""
    return int(ensure_identity(server, p))


_REF_EMB: dict = {}


def timbre_scores(server: str, reference: Path, wavs: list[bytes]) -> tuple[list[float], str]:
    """Similaridade de locutor (cosseno) de cada áudio com a referência da identidade, pelo
    verificador do servidor de voz. Devolve (notas, verificador)."""
    key = (server, str(reference), reference.stat().st_mtime if reference.exists() else 0)
    if key not in _REF_EMB:
        res = server_json(server, "/embed", {"audios": [_audio_url(reference.read_bytes())]}, timeout=600)
        _REF_EMB[key] = (np.asarray(res["embeddings"][0], dtype=np.float64), res.get("judge") or "wavlm")
    ref_emb, judge = _REF_EMB[key]
    if not wavs:
        return [], judge
    res = server_json(server, "/embed", {"audios": [_audio_url(w) for w in wavs]}, timeout=600)
    out = []
    for emb in res["embeddings"]:
        e = np.asarray(emb, dtype=np.float64)
        out.append(round(float(e @ ref_emb / max(np.linalg.norm(e) * np.linalg.norm(ref_emb), 1e-9)), 4))
    return out, judge


def timbre_min(judge: str | None) -> float:
    return TIMBRE_MIN.get(judge or "ecapa", TIMBRE_MIN["ecapa"])


def ref_path(p: Paths, lang: str, tone: str) -> Path:
    """A referência da voz: a da identidade, a mesma para todo tom e idioma."""
    return identity_files(p.work)[0]


def read_manifest(path: Path) -> dict:
    return {m["id"]: m for m in read_json(path, []) or [] if isinstance(m, dict) and m.get("id")}


_REF_IDS: dict = {}


def reference_id(server: str, ref: Path) -> str | None:
    """O id que o servidor dá à referência do timbre (ele guarda o embedding em memória e mede cada
    fala gerada contra ela). None se o servidor é antigo e não conhece /reference."""
    key = (server, str(ref), ref.stat().st_mtime if ref.exists() else 0)
    if key not in _REF_IDS:
        status, raw = _request(server + "/reference", json.dumps({"audio": _audio_url(ref.read_bytes())}).encode(),
                               {"Content-Type": "application/json"}, 600)
        _REF_IDS[key] = json.loads(raw)["reference_id"] if status == 200 else None
    return _REF_IDS[key]


def tts_call(server: str, route: str, body: dict, ref: Path | None) -> dict:
    """/tts ou /tts_batch com o id da referência do timbre; se o servidor reiniciou e esqueceu a
    referência, manda de novo e repete."""
    for attempt in range(2):
        rid = reference_id(server, ref) if ref is not None and ref.exists() else None
        data = json.dumps({**body, **({"reference_id": rid} if rid else {})}, ensure_ascii=False).encode("utf-8")
        status, raw = _request(server + route, data, {"Content-Type": "application/json"}, 1800)
        if status == 409 and attempt == 0:
            for key in [k for k in _REF_IDS if k[0] == server]:
                del _REF_IDS[key]
            continue
        break
    if status == 0:
        return server_json(server, route, body)        # a mensagem de "servidor fora do ar"
    if status != 200:
        raise ToolError(f"O servidor recusou {route} (HTTP {status}): {_api_message(raw)}")
    return json.loads(raw)


def _candidate(server: str, spec: dict, text: str, data: bytes, seed: int, score: float | None = None,
               judge: str | None = None, extra_problem: str | None = None) -> dict:
    """Avalia um áudio gerado: problema (mudo, cortado, em loop) e timbre contra a referência."""
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        tmp.write(data)
    info = wav_info(Path(tmp.name))
    os.unlink(tmp.name)
    problem = info["problem"] or extra_problem or pace_problem(text, info["duration"])
    if score is None:
        (score,), judge = timbre_scores(server, Path(spec["reference"]), [data])
    return {"data": data, "seed": int(seed), "info": info, "problem": problem, "score": score, "judge": judge,
            "ok": not problem and score >= timbre_min(judge)}


def _entry(spec: dict, text: str, dest: Path, best: dict, tries: int, batch: int = 0, manual: bool = False) -> dict:
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_bytes(best["data"])
    return {"arquivo": dest.name, "tipo": "audio", "texto": text, "seed": best["seed"],
            "voice": spec["name"], "language": spec["language"], "tone": spec.get("tone", "calm"),
            "instruct": spec["instruct"], "gain_db": spec.get("gain_db", 0.0), "duracao": best["info"]["duration"],
            "timbre": best["score"], "timbre_juiz": best["judge"],
            "timbre_ok": best["score"] >= timbre_min(best["judge"]), "tentativas": tries,
            **({"lote": batch} if batch and best.get("from_batch") else {}),
            "seed_manual": bool(manual),        # seed escolhido à mão: gerado uma vez só, exatamente com ele
            "problema": best["problem"]}


def synth_line(server: str, spec: dict, text: str, seed: int, dest: Path, tries: int = TIMBRE_TRIES,
               first: dict | None = None, fixed: bool = False) -> dict:
    """Uma fala → um .wav, com o timbre conferido. Gera com a seed pedida; se o áudio tiver problema
    (mudo, cortado, em loop) ou o timbre ficar abaixo do limiar, tenta a seed seguinte, até `tries`
    vezes, e fica com o melhor. `first` é uma primeira tentativa já gerada (num lote).

    Com `fixed` (seed escolhido à mão): gera UMA vez, exatamente com `seed`, sem candidatos e sem
    trocar de seed; se o timbre ou o silêncio reprovar, o áudio fica assim mesmo, com o aviso no
    manifest ("timbre_ok", "problema"), e quem decide é a pessoa. Mesmo texto, instrução, seed e
    amostragem no mesmo servidor repetem o áudio. Devolve a entrada do manifest (sem o id)."""
    xvec = identity_vector(Path(spec["identity"]))
    best = None
    k = 0
    if fixed:
        tries, first = 1, None
    for k in range(max(1, tries)):
        if k == 0 and first is not None:
            cand = first
        else:
            res = tts_call(server, "/tts", {
                "text": text, "language": spec["language"], "xvector": xvec, "instruct": spec["instruct"],
                "seed": int(seed) + k, "sampling": spec.get("sampling", "equilibrado"),
                **({"retry": False} if fixed else {})}, Path(spec["reference"]))
            # o timbre vem medido do servidor (protocolo 2); de um servidor antigo, mede-se aqui pelo /embed
            cand = _candidate(server, spec, text, _with_gain(_decode_audio(res["audio"]), spec.get("gain_db", 0.0)),
                              int(res.get("seed", int(seed) + k)), res.get("timbre"), res.get("judge"),
                              "a geração não terminou (loop)" if res.get("hit_limit") else None)
        if best is None or (not cand["problem"], cand["score"]) > (not best["problem"], best["score"]):
            best = cand
        if cand["ok"]:
            break
        if fixed:
            say(f"    ⚠ seed {cand['seed']} (manual): "
                + (cand["problem"] or f"timbre {cand['score']:.2f} abaixo de {timbre_min(cand['judge']):.2f}")
                + " — áudio mantido; gere com outro seed se não gostar")
            break
        say(f"    ↻ seed {cand['seed']}: "
            + (cand["problem"] or f"timbre {cand['score']:.2f} abaixo de {timbre_min(cand['judge']):.2f}")
            + (" — tentando a seed seguinte" if k < tries - 1 else ""))
    return _entry(spec, text, dest, best, k + 1, batch=(first or {}).get("batch", 0), manual=fixed)


# tons em que, entre os candidatos de uma fala, fica o mais expressivo (os outros: o de timbre mais próximo)
EXPRESSIVE = {"firm", "pleased", "excited", "angry", "tense", "playful", "flustered"}


def expressiveness(data: bytes) -> float:
    """Quanto a fala "sai do calmo": altura (semitons), variação de altura e energia nos agudos (o
    esforço vocal de gritar). Só serve para comparar candidatos da MESMA fala."""
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        tmp.write(data)
    try:
        m = voice_metrics(Path(tmp.name))
    finally:
        os.unlink(tmp.name)
    if not m.get("f0_median"):
        return -1e9
    return 12 * float(np.log2(m["f0_median"])) + 0.3 * m.get("f0_range_st", 0) + 30 * m.get("high_ratio", 0)


def synth_batch(server: str, jobs: list[tuple[dict, str, int, Path]], tries: int = TIMBRE_TRIES,
                candidates: int = 1) -> list[dict]:
    """Várias falas (do mesmo idioma) numa geração só — bem mais rápido que uma por vez — e o timbre
    de todas conferido de uma vez. Com `candidates` > 1, cada fala é gerada essa quantidade de vezes
    (seeds diferentes) e, entre as que passam no timbre, fica a mais expressiva (nos tons fortes) ou a
    de timbre mais próximo (no calmo). A fala sem nenhum candidato bom vai para o synth_line, que
    tenta as seeds seguintes sozinha. `jobs` = [(spec, texto, seed, destino)]."""
    if len(jobs) == 1 and candidates <= 1:
        spec, text, seed, dest = jobs[0]
        return [synth_line(server, spec, text, seed, dest, tries)]
    seed = int(jobs[0][2])
    pool = [[] for _ in jobs]
    for c in range(max(1, candidates)):
        cseed = seed + 500 * c
        refs = {spec["reference"] for spec, _, _, _ in jobs}
        res = tts_call(server, "/tts_batch", {
            "items": [{"text": text, "language": spec["language"], "xvector": identity_vector(Path(spec["identity"])),
                       "instruct": spec["instruct"]} for spec, text, _, _ in jobs],
            "seed": cseed, "sampling": jobs[0][0].get("sampling", "equilibrado")},
            Path(next(iter(refs))) if len(refs) == 1 else None)
        datas = [_with_gain(_decode_audio(r["audio"]), spec.get("gain_db", 0.0))
                 for r, (spec, _, _, _) in zip(res["results"], jobs)]
        scores = [r.get("timbre") for r in res["results"]]
        judges = [r.get("judge") for r in res["results"]]
        by_ref = {}
        for i, (spec, _, _, _) in enumerate(jobs):
            if scores[i] is None:              # servidor antigo, ou referências diferentes no lote
                by_ref.setdefault(spec["reference"], []).append(i)
        for ref, idx in by_ref.items():
            got, judge = timbre_scores(server, Path(ref), [datas[i] for i in idx])
            for i, s in zip(idx, got):
                scores[i], judges[i] = s, judge
        for i, ((spec, text, _, _), r) in enumerate(zip(jobs, res["results"])):
            cand = _candidate(server, spec, text, datas[i], cseed, scores[i], judges[i],
                              "a geração não terminou (loop)" if r.get("hit_limit") else None)
            cand.update(from_batch=True, batch=len(jobs), expr=expressiveness(datas[i]) if cand["ok"] else -1e9)
            pool[i].append(cand)
    out = []
    for i, (spec, text, _, dest) in enumerate(jobs):
        good = [c for c in pool[i] if c["ok"]]
        if good:
            key = (lambda c: c["expr"]) if spec.get("tone") in EXPRESSIVE else (lambda c: c["score"])
            best = max(good, key=key)
            entry = _entry(spec, text, dest, best, len(pool[i]), batch=len(jobs))
            entry["candidatos"] = len(pool[i])
            out.append(entry)
            continue
        first = max(pool[i], key=lambda c: (not c["problem"], c["score"]))
        say(f"    ↻ {dest.stem} (lote): " + (first["problem"] or f"timbre {first['score']:.2f} abaixo de "
                                              f"{timbre_min(first['judge']):.2f}") + " — refazendo sozinha")
        out.append(synth_line(server, spec, text, seed, dest, max(1, tries), first=first))
    return out


def line_is_fresh(entry: dict | None, text: str, spec: dict, dest: Path) -> bool:
    """O áudio que existe é deste texto, desta identidade e desta instrução de emoção, e toca?"""
    return bool(entry and entry.get("texto") == text and entry.get("voice") == spec["name"]
                and entry.get("instruct") == spec["instruct"] and dest.exists() and not wav_info(dest)["problem"])


def compare_dir(p: Paths, lang: str) -> Path:
    return p.work / "voice_compare" / lang


def ensure_voice_server(args) -> dict:
    """O servidor de voz em uso responde? Se não, e o cadastro dele diz como ligá-lo por SSH, liga
    (e avisa) — a não ser com --sem-ligar."""
    h = vs.health(args.servidor, timeout=4)
    entry = getattr(args, "servidor_info", None) or {}
    if not h["up"] and entry.get("remote") and not getattr(args, "sem_ligar", False):
        say(f"O servidor de voz “{entry.get('name')}” está desligado ({h.get('error')}): ligando por SSH…")
        try:
            vs.start(entry, say=say)
        except vs.ServerError as exc:
            raise ToolError(str(exc)) from exc
    return server_json(args.servidor, "/health", timeout=10)


def step_voice(p: Paths, args) -> None:
    sheet = load_sheet(p)
    langs = [x for x in (args.idioma.split(",") if args.idioma else sheet["languages"]) if x]
    redo = set(args.refazer_falas.split(",")) if args.refazer_falas else set()
    samples_only = bool(getattr(args, "amostras", False))
    tries = int(getattr(args, "tentativas_voz", TIMBRE_TRIES) or TIMBRE_TRIES)
    manual_seed = getattr(args, "seed", None)
    if manual_seed is not None and not 0 <= int(manual_seed) < 2 ** 32:
        raise ToolError("--seed vai de 0 a 4294967295.")
    health = ensure_voice_server(args)
    say(f"Servidor de voz no ar ({(health.get('gpu') or {}).get('name') or health.get('device')}).")
    ensure_identity(args.servidor, p, getattr(args, "servidor_design", None))
    sheet = load_sheet(p)           # o id da identidade fica na ficha
    for lang in langs:
        if tone_spec(sheet, p.id, lang, "calm") is None:
            say(f"⚠ A ficha não tem voz (voice.identity): idioma “{lang}” pulado.")
            continue
        out_dir = p.voice / lang
        manifest_path = out_dir / "manifest.json"
        manifest = read_manifest(manifest_path)
        samples = tone_samples(sheet, lang)
        todo = [(ln, spoken_text(ln, lang)) for ln in sheet["lines"]]
        skipped = [ln["id"] for ln, text in todo if text is None]
        todo = [(ln, text) for ln, text in todo if text is not None]
        if samples_only:
            todo = [(ln, text) for ln, text in todo if ln["id"] in samples.values()]
        if args.limite:
            todo = todo[:args.limite]
        jobs = []           # (fala, spec, texto, seed, destino) do que falta gerar
        for ln, text in todo:
            spec = line_spec(sheet, p.id, lang, ln)
            dest = out_dir / f"{ln['id']}.wav"
            have = manifest.get(ln["id"])
            if line_is_fresh(have, text, spec, dest) and ln["id"] not in redo:
                continue
            # refazer uma fala usa a seed seguinte à que ela tinha (resolve fala cortada ou em loop)
            same_voice = bool(have and have.get("voice") == spec["name"] and have.get("seed") is not None)
            seed = int(have["seed"]) + 1 if (same_voice and ln["id"] in redo) else spec["seed"]
            if manual_seed is not None:
                seed = manual_seed
            jobs.append((ln, spec, text, seed, dest))
        # em lotes (as falas a refazer, com seed própria, vão uma a uma); o manifest é gravado a cada
        # lote, então dá para interromper e continuar depois
        size = max(1, int(getattr(args, "lote", 1) or 1))
        batches, single = [], []
        for job in jobs:
            # com --seed, uma fala por pedido, exatamente com aquele seed (nada de lote nem candidatos)
            (single if job[0]["id"] in redo or manual_seed is not None else batches).append(job)
        batches.sort(key=lambda j: len(j[2]))      # falas de tamanho parecido no mesmo lote
        groups = [batches[k:k + size] for k in range(0, len(batches), size)] + [[j] for j in single]
        done = 0
        for group in groups:
            t0 = time.time()
            if manual_seed is not None:
                _, spec, text, seed, dest = group[0]
                entries = [synth_line(args.servidor, spec, text, seed, dest, 1, fixed=True)]
            else:
                entries = synth_batch(args.servidor, [(spec, text, seed, dest) for _, spec, text, seed, dest in group],
                                      tries, max(1, int(getattr(args, "candidatos", 1) or 1)) if len(group) > 1 else 1)
            for (ln, spec, _, _, _), entry in zip(group, entries):
                done += 1
                manifest[ln["id"]] = {"id": ln["id"], **entry}
                say(f"[{lang}] {done}/{len(jobs)} {ln['id']} ({TONES[spec['tone']]['label']}): {entry['duracao']} s"
                    f" · seed {entry['seed']}{' (manual)' if entry.get('seed_manual') else ''}"
                    f" · timbre {entry['timbre']:.2f}" + ("" if entry["timbre_ok"] else " ⚠ abaixo do limiar")
                    + (f" — ⚠ {entry['problema']}" if entry["problema"] else ""))
            write_json(manifest_path, [manifest[k] for k in sorted(manifest)])
            say(f"[{lang}] lote de {len(group)} em {time.time() - t0:.0f} s")
        if samples_only:
            # a mesma fala no tom calmo, para comparar (ouvir e medir) com a do tom
            cmp_dir = compare_dir(p, lang)
            cmp_manifest = read_manifest(cmp_dir / "manifest.json")
            calm = tone_spec(sheet, p.id, lang, "calm")
            for tone, lid in samples.items():
                ln = next(x for x in sheet["lines"] if x["id"] == lid)
                text = spoken_text(ln, lang)
                if tone == "calm" or line_is_fresh(cmp_manifest.get(lid), text, calm, cmp_dir / f"{lid}.wav"):
                    continue
                entry = synth_line(args.servidor, calm, text, calm["seed"], cmp_dir / f"{lid}.wav", tries)
                cmp_manifest[lid] = {"id": lid, **entry}
                write_json(cmp_dir / "manifest.json", [cmp_manifest[k] for k in sorted(cmp_manifest)])
                say(f"[{lang}] comparação calma de {lid}: {entry['duracao']} s")
        if skipped and not samples_only:
            say(f"[{lang}] {len(skipped)} falas sem versão falada ficaram sem áudio (rode “faladas”): "
                + ", ".join(skipped[:8]) + ("…" if len(skipped) > 8 else ""))
    if samples_only:
        step_measure(p, args)


# ─────────────────────────────────────────────────────────────── medir a emoção
# Não dá para "ouvir" daqui, então mede-se: tom fundamental (altura e variação), energia nos agudos
# (esforço vocal: gritar joga energia para cima de 2 kHz), variação de volume e ritmo.

def voice_metrics(path: Path, text: str = "") -> dict:
    x, sr = read_wav(path)
    frame, hop = int(0.04 * sr), int(0.01 * sr)
    if len(x) < frame * 3:
        return {"duration": round(len(x) / sr, 2)}
    count = 1 + (len(x) - frame) // hop
    frames = np.stack([x[i * hop:i * hop + frame] for i in range(count)])
    level = np.sqrt((frames ** 2).mean(axis=1))
    speech = level > max(level.max() * 0.08, 1e-4)
    win = frames * np.hanning(frame)
    spec = np.abs(np.fft.rfft(win, n=2 * frame, axis=1)) ** 2
    ac = np.fft.irfft(spec, axis=1)[:, :frame]
    ac = ac / np.maximum(ac[:, :1], 1e-12)
    lo, hi = int(sr / 500), int(sr / 70)          # de 70 a 500 Hz
    seg = ac[:, lo:hi]
    best = seg.max(axis=1)
    # o primeiro pico perto do máximo (o mais agudo): evita cair uma oitava abaixo
    first = np.argmax(seg >= (best[:, None] * 0.9), axis=1)
    f0 = sr / (first + lo)
    voiced = speech & (best > 0.5)
    f0v = f0[voiced]
    freqs = np.fft.rfftfreq(2 * frame, 1 / sr)
    mean_spec = spec[speech].mean(axis=0) if speech.any() else spec.mean(axis=0)
    total = float(mean_spec.sum()) or 1e-12
    out = {
        "duration": round(len(x) / sr, 2),
        "rms_db": round(20 * np.log10(max(float(np.sqrt((x ** 2).mean())), 1e-9)), 1),
        "peak": round(float(np.abs(x).max()), 3),
        "high_ratio": round(float(mean_spec[freqs >= 2000].sum()) / total, 3),
        "centroid_hz": round(float((mean_spec * freqs).sum()) / total),
        "level_std_db": round(float(np.std(20 * np.log10(np.maximum(level[speech], 1e-6)))), 1) if speech.any() else 0.0,
        "pause_ratio": round(1 - float(speech.mean()), 2),
        "voiced_ratio": round(float(voiced.mean()), 2),
    }
    if len(f0v) >= 8:
        p5, med, p95 = np.percentile(f0v, [5, 50, 95])
        out.update(f0_median=round(float(med)), f0_p5=round(float(p5)), f0_p95=round(float(p95)),
                   f0_range_st=round(float(12 * np.log2(p95 / p5)), 1),
                   f0_std_st=round(float(np.std(12 * np.log2(f0v / med))), 1))
    if text and out["duration"]:
        out["chars_per_s"] = round(len(text) / out["duration"], 1)
    return out


def step_measure(p: Paths, args) -> dict:
    """Compara, por tom, a fala de amostra na voz do tom com a MESMA fala na voz calma, e resume
    todas as falas já geradas por tom. Grava tools/data/engineers/<id>/voice_emotion.json."""
    sheet = load_sheet(p)
    report = {"samples": {}, "tones": {}}
    for lang in sheet["languages"]:
        manifest = read_manifest(p.voice / lang / "manifest.json")
        cmp_manifest = read_manifest(compare_dir(p, lang) / "manifest.json")
        rows = {}
        for tone, lid in tone_samples(sheet, lang).items():
            tone_wav, calm_wav = p.voice / lang / f"{lid}.wav", compare_dir(p, lang) / f"{lid}.wav"
            if tone == "calm" or not tone_wav.exists() or not calm_wav.exists() or lid not in manifest:
                continue
            text = manifest[lid].get("texto", "")
            a, b = voice_metrics(calm_wav, text), voice_metrics(tone_wav, text)
            row = {"line": lid, "text": text, "calm": a, "tone": b, "voice": manifest[lid].get("voice"),
                   "calm_voice": (cmp_manifest.get(lid) or {}).get("voice")}
            if a.get("f0_median") and b.get("f0_median"):
                row["delta"] = {
                    "f0_median_st": round(12 * float(np.log2(b["f0_median"] / a["f0_median"])), 1),
                    "f0_range_st": round(b["f0_range_st"] - a["f0_range_st"], 1),
                    "high_ratio": round(b["high_ratio"] - a["high_ratio"], 3),
                    "level_db": round(b["rms_db"] - a["rms_db"], 1),
                    "rate_pct": round(100 * (a["duration"] / b["duration"] - 1)) if b["duration"] else 0,
                }
            rows[tone] = row
        report["samples"][lang] = rows
        by_tone = {}
        for lid, entry in manifest.items():
            wav_path = p.voice / lang / f"{lid}.wav"
            if wav_path.exists():
                by_tone.setdefault(entry.get("tone", "calm"), []).append(voice_metrics(wav_path, entry.get("texto", "")))
        report["tones"][lang] = {
            tone: {"lines": len(ms), **{key: round(float(np.median([m[key] for m in ms if key in m])), 2)
                                       for key in ("f0_median", "f0_range_st", "high_ratio", "rms_db", "chars_per_s")
                                       if any(key in m for m in ms)}}
            for tone, ms in by_tone.items()}
    write_json(p.work / "voice_emotion.json", report)
    for lang, rows in report["samples"].items():
        if rows:
            say(f"\nEmoção medida [{lang}] — a mesma fala na voz calma → na voz do tom")
        for tone, row in rows.items():
            a, b, d = row["calm"], row["tone"], row.get("delta")
            if not d:
                say(f"  {TONES[tone]['label']:10s} sem medida de tom fundamental")
                continue
            say(f"  {TONES[tone]['label']:10s} altura {a['f0_median']}→{b['f0_median']} Hz ({d['f0_median_st']:+.1f} st) · "
                f"variação {a['f0_range_st']}→{b['f0_range_st']} st · agudos {a['high_ratio']:.2f}→{b['high_ratio']:.2f} · "
                f"volume {d['level_db']:+.1f} dB · ritmo {d['rate_pct']:+d}%")
    for lang, tones in report["tones"].items():
        if len(tones) > 1:
            say(f"\nTodas as falas geradas [{lang}], mediana por tom")
            for tone in TONES:
                if tone in tones:
                    t = tones[tone]
                    say(f"  {TONES[tone]['label']:10s} {t['lines']:3d} falas · altura {t.get('f0_median', '–')} Hz · "
                        f"variação {t.get('f0_range_st', '–')} st · agudos {t.get('high_ratio', '–')} · "
                        f"volume {t.get('rms_db', '–')} dB · {t.get('chars_per_s', '–')} car./s")
    return report


# ─────────────────────────────────────────────────────────────── exportar e conferir

# A voz de rádio: as características do som do rádio do engenheiro no jogo, ajustadas na aba Rádio
# do estúdio (voice.radio na ficha → "radio" no engineer.json). Os mesmos nomes, faixas e padrão de
# RADIO_DEFAULT/RADIO_RANGE em scripts/race/race_engineer.gd e de tools/engineer_studio/radio.js.
# (chave, rótulo, mínimo, máximo, passo, unidade, grupo, o que faz)
RADIO_SPEC = [
    ("low_cut", "Corte de graves", 60, 1000, 10, "Hz", "Faixa",
     "Abaixo disso a voz é cortada. Mais alto = voz mais fina e “de telefone”; mais baixo = mais corpo."),
    ("high_cut", "Corte de agudos", 1800, 9000, 50, "Hz", "Faixa",
     "Acima disso a voz é cortada. Mais baixo = mais abafada; mais alto = mais clara e com mais “s”."),
    ("body", "Corpo (320 Hz)", -12, 9, 0.5, "dB", "Timbre",
     "O peso da voz. Mais = mais grave e cheia; menos = mais magra."),
    ("mids", "Médios (1 kHz)", -9, 12, 0.5, "dB", "Timbre",
     "A voz “de corneta” do rádio. Mais = mais anasalada e para a frente."),
    ("presence", "Presença (3,2 kHz)", -15, 9, 0.5, "dB", "Timbre",
     "O brilho. Mais = mais aguda e estridente; menos = mais suave. É o controle para quando soa agudo demais."),
    ("drive", "Saturação", 0, 1, 0.01, "", "Sujeira",
     "A distorção do alto-falante pequeno. Mais = mais rouca e áspera (e um pouco mais aguda)."),
    ("crush", "Serrilhado digital", 0, 1, 0.01, "", "Sujeira",
     "O sinal digital ruim (de 12 a 5 bits). Acima da metade fica bem robótico."),
    ("compress", "Compressão", 0, 1, 0.01, "", "Sujeira",
     "Deixa a voz “colada”, no mesmo volume o tempo todo, e sobe o chiado entre as palavras."),
    ("hiss", "Chiado de fundo", 0, 1, 0.01, "", "Canal",
     "O ruído enquanto o canal está aberto. 0 = sem chiado (e sem estalos)."),
    ("crackle", "Estalos", 0, 1, 0.01, "", "Canal", "Estalos de estática ao acaso, junto com o chiado."),
    ("click", "Clique do botão", 0, 1, 0.01, "", "Canal", "O clique ao abrir e ao fechar a transmissão. 0 = sem."),
    ("beep", "Bipe de fim", 0, 1, 0.01, "", "Canal", "O bipe curto no fim de cada fala. 0 = sem."),
    ("gain", "Volume final", -9, 9, 0.5, "dB", "Canal", "O volume da voz de rádio (além do volume das configurações do jogo)."),
]
RADIO_DEFAULT = {"low_cut": 300, "high_cut": 3600, "body": 1, "mids": 4, "presence": -2, "drive": 0.3, "crush": 0,
                 "compress": 0.6, "hiss": 0.35, "crackle": 0.15, "click": 0.6, "beep": 0.5, "gain": 0}
# (id, nome, o que é, valores)
RADIO_PRESETS = [
    ("limpo", "Quase limpo", "Só um leve corte de banda: a voz como foi gerada, com o clique do botão.",
     {"low_cut": 100, "high_cut": 8000, "body": 0, "mids": 0, "presence": 0, "drive": 0, "crush": 0, "compress": 0.2,
      "hiss": 0, "crackle": 0, "click": 0.35, "beep": 0, "gain": 0}),
    ("leve", "Rádio leve", "Banda larga e pouca sujeira: rádio moderno, fácil de entender.",
     {"low_cut": 200, "high_cut": 4800, "body": 1, "mids": 2, "presence": -1, "drive": 0.15, "crush": 0,
      "compress": 0.4, "hiss": 0.2, "crackle": 0, "click": 0.5, "beep": 0.35, "gain": 0}),
    ("equipe", "Rádio de equipe", "O padrão: voz de rádio de box, com corpo e sem estridência.", dict(RADIO_DEFAULT)),
    ("abafado", "Abafado", "Agudos bem cortados e mais corpo: capacete e motor por cima.",
     {"low_cut": 220, "high_cut": 2600, "body": 3, "mids": 3, "presence": -6, "drive": 0.35, "crush": 0,
      "compress": 0.7, "hiss": 0.4, "crackle": 0.2, "click": 0.6, "beep": 0.5, "gain": 1}),
    ("carregado", "Carregado", "Banda estreita, saturado e com estática: sinal ruim.",
     {"low_cut": 420, "high_cut": 3000, "body": 0, "mids": 6, "presence": -1, "drive": 0.55, "crush": 0.25,
      "compress": 0.8, "hiss": 0.55, "crackle": 0.5, "click": 0.7, "beep": 0.6, "gain": 0}),
    ("walkie", "Walkie-talkie", "O som de antes: fino, agudo e bem sujo.",
     {"low_cut": 600, "high_cut": 3100, "body": -3, "mids": 6, "presence": 3, "drive": 0.6, "crush": 0.35,
      "compress": 0.85, "hiss": 0.6, "crackle": 0.6, "click": 0.8, "beep": 0.7, "gain": 0}),
]


def clean_radio(values) -> dict:
    """As características da voz de rádio conferidas: todas as chaves, números dentro da faixa
    (ValueError com mensagem em português se algo não é número ou está fora)."""
    if not isinstance(values, dict):
        raise ValueError("A voz de rádio é um conjunto de características (chave: número).")
    known = {row[0] for row in RADIO_SPEC}
    extra = sorted(set(values) - known)
    if extra:
        raise ValueError(f"Característica de rádio desconhecida: {', '.join(extra)}")
    out = {}
    for key, label, low, high, step, *_ in RADIO_SPEC:
        value = values.get(key, RADIO_DEFAULT[key])
        if isinstance(value, bool) or not isinstance(value, (int, float)) or not low <= value <= high:
            raise ValueError(f"{label}: de {low} a {high}.")
        value = round(float(value), 2)
        out[key] = int(value) if value == int(value) else value
    return out


def radio_params(sheet: dict) -> dict:
    """A voz de rádio da ficha (voice.radio); o que falta ou está errado fica no padrão."""
    stored = (sheet.get("voice") or {}).get("radio")
    out = dict(RADIO_DEFAULT)
    if isinstance(stored, dict):
        for key, _label, low, high, *_ in RADIO_SPEC:
            value = stored.get(key)
            if not isinstance(value, bool) and isinstance(value, (int, float)):
                out[key] = min(max(value, low), high)
    return out


def radio_spec() -> dict:
    """O que a aba Rádio do estúdio precisa para montar os controles."""
    return {"fields": [{"key": k, "label": label, "min": low, "max": high, "step": step, "unit": unit,
                        "group": group, "help": text} for k, label, low, high, step, unit, group, text in RADIO_SPEC],
            "default": dict(RADIO_DEFAULT),
            "presets": [{"id": pid, "name": name, "about": about, "values": values}
                        for pid, name, about, values in RADIO_PRESETS]}


def step_export(p: Paths, args) -> dict:
    sheet = load_sheet(p)
    wanted = expressions_of(sheet)
    portraits = {n: p.res(p.portraits / f"{n}.png") for n in wanted if (p.portraits / f"{n}.png").exists()}
    size, face = None, None
    if (p.portraits / f"{BASE}.png").exists():
        base = Image.open(p.portraits / f"{BASE}.png").convert("RGBA")
        size, face = list(base.size), face_rect(base, sheet)
    lines = []
    manifests = {lang: read_manifest(p.voice / lang / "manifest.json") for lang in sheet["languages"]}
    for ln in sheet["lines"]:
        audio, duration, seeds = {}, {}, {}
        for lang in sheet["languages"]:
            wav = p.voice / lang / f"{ln['id']}.wav"
            # só aponta para áudio que existe, toca e diz o texto atual da fala
            ok = (wav.exists() and not wav_info(wav)["problem"]
                  and (manifests[lang].get(ln["id"]) or {}).get("texto") == spoken_text(ln, lang))
            audio[lang] = p.res(wav) if ok else None
            if ok:
                duration[lang] = wav_info(wav)["duration"]
                m = manifests[lang].get(ln["id"]) or {}
                if m.get("seed") is not None:
                    seeds[lang] = {"seed": int(m["seed"]), "manual": bool(m.get("seed_manual"))}
        expression = ln.get("expression") or CATEGORY_EXPRESSION[ln["category"]]
        lines.append({"id": ln["id"], "category": ln["category"], "event": ln["event"],
                      "expression": expression if expression in portraits else BASE,
                      "tone": line_tone(ln),
                      **({"mood": ln["mood"]} if ln.get("mood") else {}),
                      "text": ln["text"],
                      # o que o áudio diz, quando difere do texto (falas com {variáveis})
                      **({"spoken": ln["spoken"]} if ln.get("spoken") else {}),
                      "audio": audio, "duration": duration,
                      # com que seed cada áudio foi gerado (para gerar de novo igual); o jogo não usa
                      **({"seed": seeds} if seeds else {})})
    data = {
        "format": 1, "id": sheet["id"], "name": sheet.get("name"), "role": sheet.get("role"),
        "team": sheet.get("team"), "concept": sheet.get("concept"), "personality": sheet.get("personality"),
        "palette": sheet.get("palette") or [],
        "languages": sheet["languages"],
        # a voz de rádio que o jogo aplica nas falas (as características da aba Rádio do estúdio)
        "radio": radio_params(sheet),
        "portraits": portraits, "portrait_size": size, "face_rect": face,
        "default_expression": BASE, "talk_cycle": [n for n in TALK_CYCLE if n in portraits],
        "category_expression": {c: (e if e in portraits else BASE) for c, e in CATEGORY_EXPRESSION.items()},
        "categories": list(CATEGORIES),
        "lines": lines,
    }
    write_json(p.data, data)
    index = read_json(p.index, {"engineers": []})
    entry = {"id": sheet["id"], "name": sheet.get("name"), "data": p.res(p.data),
             "portrait": portraits.get(BASE)}
    index["engineers"] = sorted([e for e in index.get("engineers", []) if e.get("id") != sheet["id"]] + [entry],
                                key=lambda e: e["id"])
    write_json(p.index, index)
    voiced = sum(1 for ln in lines for a in ln["audio"].values() if a)
    say(f"Exportado: {p.data.relative_to(p.root)} — {len(portraits)} retratos, {len(lines)} falas, "
        f"{voiced} áudios ligados.")
    return data


def check_timbre(p: Paths, sheet: dict, langs: list[str], server: str, measure: bool = True) -> dict:
    """O timbre de cada fala contra a referência da identidade, por idioma e tom. Mede (e grava no
    manifest) o que ainda não tem medida, se o servidor de voz estiver no ar. Grava
    tools/data/engineers/<id>/voice_timbre.json e devolve {idioma: {tom: resumo}}."""
    ref = identity_files(p.work)[0]
    up = False
    if measure and ref.exists():
        status, _ = _request(server + "/health", None, {}, 3)
        up = status == 200
    report = {"reference": ref.name, "identity": identity_cfg(sheet).get("id"), "languages": {}}
    for lang in langs:
        lref = anchor_path(p.work, sheet, lang)      # a referência (no idioma dela) ou a âncora do idioma
        manifest_path = p.voice / lang / "manifest.json"
        # só os áudios da identidade atual e de falas que existem na ficha
        current = {ln["id"] for ln in sheet["lines"]}
        manifest = {lid: e for lid, e in read_manifest(manifest_path).items()
                    if lid in current and e.get("voice") == identity_cfg(sheet).get("id")}
        todo = [lid for lid, e in manifest.items() if e.get("timbre") is None and (p.voice / lang / f"{lid}.wav").exists()]
        if todo and up and lref.exists():
            for k in range(0, len(todo), 16):
                chunk = todo[k:k + 16]
                scores, judge = timbre_scores(server, lref, [(p.voice / lang / f"{lid}.wav").read_bytes() for lid in chunk])
                for lid, s in zip(chunk, scores):
                    manifest[lid].update(timbre=s, timbre_juiz=judge, timbre_ok=s >= timbre_min(judge))
            full = read_manifest(manifest_path)
            full.update({lid: manifest[lid] for lid in todo})
            write_json(manifest_path, [full[k] for k in sorted(full)])
        by_tone = {}
        for lid, e in manifest.items():
            if e.get("timbre") is not None:
                by_tone.setdefault(e.get("tone", "calm"), []).append((e["timbre"], lid, e.get("timbre_juiz")))
        rows = {}
        for tone in TONES:
            vals = sorted(by_tone.get(tone) or [])
            if vals:
                rows[tone] = {"n": len(vals), "min": vals[0][0], "mean": round(float(np.mean([v[0] for v in vals])), 3),
                              "worst": [f"{lid} {s:.2f}" for s, lid, _ in vals[:3]],
                              "below": [lid for s, lid, j in vals if s < timbre_min(j)]}
        allv = [v for vs in by_tone.values() for v in vs]
        if allv:
            rows["_todas"] = {"n": len(allv), "min": min(v[0] for v in allv),
                              "mean": round(float(np.mean([v[0] for v in allv])), 3),
                              "below": sorted(lid for s, lid, j in allv if s < timbre_min(j))}
        anchor = (identity_cfg(sheet).get("anchors") or {}).get(lang) or {}
        report["languages"][lang] = {"tones": rows, "unmeasured": len(todo) if not up else 0,
                                     "judge": next((v[2] for v in allv if v[2]), None), "against": lref.name,
                                     "anchor_vs_reference": anchor.get("timbre_vs_referencia")}
    write_json(p.work / "voice_timbre.json", report)
    return report["languages"]


def step_check(p: Paths, args) -> bool:
    """Confere o que foi exportado. Devolve True se está completo."""
    sheet = load_sheet(p)
    data = read_json(p.data)
    if not isinstance(data, dict):
        raise ToolError("Ainda não há engineer.json: rode o passo “exportar”.")
    problems, warnings = [], []

    def file_of(res_path: str) -> Path:
        return p.root / res_path.removeprefix("res://")

    # retratos
    sizes = set()
    for name in REQUIRED:
        if name not in data["portraits"]:
            problems.append(f"falta o retrato “{name}”")
    for name, res_path in data["portraits"].items():
        path = file_of(res_path)
        if not path.exists():
            problems.append(f"retrato “{name}” aponta para um arquivo que não existe: {res_path}")
            continue
        im = Image.open(path)
        sizes.add(im.size)
        if im.mode != "RGBA" or (np.asarray(im.getchannel("A")) < 10).mean() < 0.10:
            warnings.append(f"retrato “{name}” não tem fundo transparente")
    if len(sizes) > 1:
        problems.append(f"os retratos têm tamanhos diferentes: {sorted(sizes)}")
    report = read_json(p.work / "portraits.json", {})
    for name, info in (report.get("expressions") or {}).items():
        if info.get("delta_e", 0) > 6:
            warnings.append(f"retrato “{name}”: as cores ainda diferem do neutro (ΔE {info['delta_e']})")
    # a figura inteira dentro do quadro: nada cortado pelas bordas esquerda, direita e de cima
    for name, res_path in data["portraits"].items():
        cut = ((report.get("expressions") or {}).get(name) or {}).get("cut")
        if cut is None and file_of(res_path).exists():      # sem relatório: olha o próprio retrato
            cut = cut_edges(Image.open(file_of(res_path)).convert("RGBA"))
        if cut:
            problems.append(f"retrato “{name}” {cut_text(cut)}: gere de novo (retratos --so {name} --refazer)")
    # falas
    per_cat = {c: 0 for c in CATEGORIES}
    ids = set()
    for ln in data["lines"]:
        if ln["id"] in ids:
            problems.append(f"id de fala repetido: {ln['id']}")
        ids.add(ln["id"])
        if ln["category"] not in per_cat:
            problems.append(f"{ln['id']}: categoria desconhecida “{ln['category']}”")
            continue
        per_cat[ln["category"]] += 1
        if ln["expression"] not in data["portraits"]:
            problems.append(f"{ln['id']}: expressão “{ln['expression']}” sem retrato")
        for lang in data["languages"]:
            if not (ln["text"].get(lang) or "").strip():
                problems.append(f"{ln['id']}: sem texto em “{lang}”")
    for cat, n in per_cat.items():
        # (o rádio de equipe não tem piada: ficar sem falas cômicas é o esperado)
        if n == 0 and cat != "comico":
            problems.append(f"nenhuma fala na categoria “{cat}”")
    # áudios
    missing = {lang: [] for lang in data["languages"]}
    seconds = {lang: 0.0 for lang in data["languages"]}
    voiced = {lang: 0 for lang in data["languages"]}
    old_voice = {lang: 0 for lang in data["languages"]}
    by_id = {ln["id"]: ln for ln in sheet["lines"]}
    manifests = {lang: read_manifest(p.voice / lang / "manifest.json") for lang in data["languages"]}
    for ln in data["lines"]:
        for lang in data["languages"]:
            res_path = ln["audio"].get(lang)
            if not res_path:
                missing[lang].append(ln["id"])
                continue
            info = wav_info(file_of(res_path)) if file_of(res_path).exists() else {"problem": "arquivo não existe"}
            if info["problem"]:
                problems.append(f"{ln['id']} [{lang}]: áudio com problema ({info['problem']})")
                continue
            entry = manifests[lang].get(ln["id"]) or {}
            spec = line_spec(sheet, p.id, lang, by_id[ln["id"]]) if ln["id"] in by_id else None
            if spec and entry.get("voice") != spec["name"]:
                old_voice[lang] += 1                 # áudio de outra voz (dos perfis por tom, ou de outra identidade)
                missing[lang].append(ln["id"])
                continue
            pace = pace_problem(entry.get("texto") or "", info["duration"])
            if pace:
                warnings.append(f"{ln['id']} [{lang}]: {pace}")
            voiced[lang] += 1
            seconds[lang] += info["duration"]

    # timbre: cada fala contra a referência da identidade (mede o que falta, se o servidor de voz
    # estiver no ar); fala abaixo do limiar soa como outra pessoa
    timbre = {}
    if identity_files(p.work)[0].exists():
        timbre = check_timbre(p, sheet, data["languages"], getattr(args, "servidor", SERVER))
        wanted_ids = {ln["id"] for ln in data["lines"]}
        for lang, info in timbre.items():
            stale = set(missing[lang])          # áudio antigo ou que falta: já está na conta do que falta
            measured = read_manifest(p.voice / lang / "manifest.json")
            for lid in (info["tones"].get("_todas") or {}).get("below", []):
                if lid in wanted_ids and lid not in stale:
                    e = measured.get(lid) or {}
                    problems.append(f"{lid} [{lang}]: timbre foge da identidade ({e.get('timbre', 0):.2f} < "
                                    f"{timbre_min(e.get('timbre_juiz')):.2f}) — refaça: voz --idioma {lang} "
                                    f"--refazer-falas {lid}")
            if info.get("unmeasured"):
                warnings.append(f"[{lang}] {info['unmeasured']} falas sem medida de timbre: ligue o servidor de voz "
                                f"e rode o conferir de novo")

    say(f"\n{data['name']} ({data['id']}) — {len(data['portraits'])} retratos, {len(data['lines'])} falas")
    say("  falas por categoria: " + ", ".join(f"{c} {n}" for c, n in per_cat.items()))
    for lang in data["languages"]:
        say(f"  áudio [{lang}]: {voiced[lang]} de {len(data['lines'])} falas, {seconds[lang]:.0f} s no total"
            + (f" — faltam {len(missing[lang])}" if missing[lang] else "")
            + (f" ({old_voice[lang]} são de uma voz antiga)" if old_voice[lang] else ""))
    for lang, info in timbre.items():
        rows = info["tones"]
        if not rows:
            continue
        judge = info.get("judge") or "ecapa"
        say(f"  timbre [{lang}] — similaridade com a identidade ({judge}, contra {info['against']}, limiar "
            f"{timbre_min(judge):.2f})" + (f"; a âncora de {lang} contra a referência: {info['anchor_vs_reference']:.2f}"
                                          if info.get("anchor_vs_reference") is not None else "") + ":")
        for tone, r in rows.items():
            name = "todas" if tone == "_todas" else TONES[tone]["label"]
            say(f"    {name:10s} {r['n']:3d} falas · mín {r['min']:.2f} · média {r['mean']:.2f}"
                + (f" · piores: {', '.join(r['worst'])}" if r.get("worst") else ""))
    write_json(p.work / "audios_faltando.json", {lang: ids_ for lang, ids_ in missing.items() if ids_})
    for w in warnings:
        say(f"  ⚠ {w}")
    for pr in problems:
        say(f"  ✗ {pr}")
    complete = not problems and not any(missing.values())
    if complete:
        say("  ✓ completo: todos os retratos e um áudio válido para cada fala.")
    elif not problems:
        say("  ✓ dados e retratos conferidos; faltam áudios (lista em "
            f"{(p.work / 'audios_faltando.json').relative_to(p.root)}).")
    return complete


def step_status(root: Path, args) -> None:
    say("Serviços")
    reg = vs.load()
    for entry in reg["servers"]:
        st = vs.status(entry)
        mark = "*" if entry["id"] == reg["default"] else " "
        where = st.get("address") or st.get("error")
        say(f"  voz   {mark} {entry.get('name')} ({entry['id']}, {where}): "
            + (f"no ar — {st.get('gpu')}, {st.get('latency_ms')} ms" if st.get("up")
               else "fora do ar" + (" — dá para ligar daqui (--ligar)" if st.get("can_start") else "")))
    say(f"  voz     (* = o padrão; troque no estúdio ou com --servidor <nome ou URL>)")
    who, where = can_design(args.servidor, args.servidor_design)
    say("  voz     criar uma voz nova pela descrição (VoiceDesign): "
        + ("o servidor de voz em uso faz" if who == "voz"
           else f"pelo servidor de modelos, no ar em {where}" if who == "modelos"
           else f"ninguém no ar tem o modelo (copie-o para o servidor de voz ou ligue {PIPELINE / 'iniciar-personagens.bat'})"))
    exe = find_claude()
    say(f"  texto   Claude Code: {exe or 'não encontrado'}")
    for provider in KEY_NAMES:
        _, origin = find_key(provider)
        say(f"  imagem  chave {provider}: {origin or 'não encontrada'}")
    say(f"  imagem  provedor automático: {pick_provider('auto')}")
    say("\nEngenheiros")
    sheets = sorted((root / "tools" / "data" / "engineers").glob("*.json"))
    if not sheets:
        say("  (nenhuma ficha em tools/data/engineers)")
    for path in sheets:
        sheet = read_json(path) or {}
        if not sheet.get("id"):
            continue
        p = Paths(root, sheet["id"])
        langs = sheet.get("languages") or []
        portraits = len(list(p.portraits.glob("*.png"))) if p.portraits.exists() else 0
        audio = ", ".join(f"{lang} {len(list((p.voice / lang).glob('*.wav'))) if (p.voice / lang).exists() else 0}"
                          for lang in langs)
        say(f"  {sheet['id']}: {sheet.get('name')} — {len(sheet.get('lines') or [])} falas, {portraits} retratos, "
            f"áudios: {audio}, exportado: {'sim' if p.data.exists() else 'não'}")


def main() -> int:
    global ROOT
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description="Cria um engenheiro de corrida do Speedoru (retratos, falas e voz).")
    parser.add_argument("passo", choices=["status", "ficha", "importar", "faladas", "retratos", "harmonizar", "voz",
                                          "medir", "exportar", "conferir", "tudo"])
    parser.add_argument("--id", help="id do engenheiro (nome do arquivo da ficha)")
    parser.add_argument("--direcao", default="", help="ficha: o que você quer do personagem novo")
    parser.add_argument("--por-categoria", type=int, default=8, help="ficha: falas por categoria (padrão 8)")
    parser.add_argument("--modelo-texto", default="", help="modelo do Claude Code (vazio = o padrão da sua CLI)")
    parser.add_argument("--manter", action="store_true", help="importar: mantém categoria e expressão já editadas")
    parser.add_argument("--forcar", action="store_true",
                        help="importar: troca as falas mesmo numa ficha com \"lines_source\": \"ficha\"")
    parser.add_argument("--provedor", choices=["auto", "openai", "gemini"], help="retratos: provedor de imagem")
    parser.add_argument("--modelo-imagem", default="", help="retratos: modelo de imagem (vazio = o padrão)")
    parser.add_argument("--so", default="", help="retratos: só estas expressões (separadas por vírgula)")
    parser.add_argument("--refazer", action="store_true", help="ficha/retratos: gera de novo o que já existe")
    parser.add_argument("--altura", type=int, default=960, help="altura dos retratos exportados (padrão 960)")
    parser.add_argument("--sem-harmonizar", action="store_true", help="não iguala as cores às do retrato neutro")
    parser.add_argument("--sem-alinhar", action="store_true", help="não desloca as expressões para alinhar a cabeça")
    parser.add_argument("--idioma", default="", help="voz: só estes idiomas (ex.: en,ja)")
    parser.add_argument("--refazer-falas", default="", help="voz: ids de falas para gerar de novo (seed seguinte)")
    parser.add_argument("--limite", type=int, default=0, help="voz: só as primeiras N falas (para testar)")
    parser.add_argument("--amostras", action="store_true",
                        help="voz: só uma fala por tom, mais a mesma fala no tom calmo, e a medida da emoção")
    parser.add_argument("--lote", type=int, default=6,
                        help="voz: quantas falas gerar de uma vez (padrão 6; 1 = uma por vez, com a seed de cada uma)")
    parser.add_argument("--seed", type=int, default=None,
                        help="voz: gera exatamente com este seed, uma fala por vez, sem candidatos nem nova tentativa "
                             "(use com --refazer-falas; o mesmo texto com o mesmo seed repete o áudio)")
    parser.add_argument("--candidatos", type=int, default=2,
                        help="voz: quantas versões gerar de cada fala, para ficar com a mais expressiva que passa no "
                             "timbre (padrão 2)")
    parser.add_argument("--tentativas-voz", type=int, default=TIMBRE_TRIES,
                        help=f"voz: quantas seeds tentar numa fala com o timbre fora da identidade (padrão {TIMBRE_TRIES})")
    parser.add_argument("--reenquadrar", action="store_true",
                        help="retratos: reduz o neutro que já existe para dar espaço aos gestos e refaz as expressões")
    parser.add_argument("--tentativas", type=int, default=2,
                        help="retratos: quantas vezes gerar uma imagem que saiu cortada pela borda (padrão 2)")
    parser.add_argument("--servidor", default="",
                        help="servidor de voz: o nome cadastrado em tools/voice_servers.local.json (ex.: laptop, local) "
                             "ou uma URL; padrão: o servidor marcado como padrão no cadastro")
    parser.add_argument("--ligar", action="store_true", help="liga o servidor de voz cadastrado (por SSH) e sai")
    parser.add_argument("--desligar", action="store_true", help="desliga o servidor de voz cadastrado (por SSH) e sai")
    parser.add_argument("--sem-ligar", action="store_true",
                        help="voz: não liga sozinho o servidor cadastrado que estiver desligado")
    parser.add_argument("--servidor-design", default=DESIGN_SERVER,
                        help=f"servidor de modelos do assets-pipeline, só para criar uma voz nova (padrão {DESIGN_SERVER})")
    parser.add_argument("--raiz", default=str(ROOT), help=argparse.SUPPRESS)   # para testes fora do projeto
    args = parser.parse_args()
    try:
        args.servidor, args.servidor_info = vs.resolve(args.servidor)
    except vs.ServerError as exc:
        if args.passo == "voz" or args.ligar or args.desligar:
            say(f"Erro: {exc}")
            return 1
        args.servidor, args.servidor_info = SERVER, {}
    if args.ligar or args.desligar:
        try:
            if args.ligar:
                vs.start(args.servidor_info, say=say)
            else:
                say(vs.stop(args.servidor_info))
        except vs.ServerError as exc:
            say(f"Erro: {exc}")
            return 1
        return 0
    args.servidor_design = args.servidor_design.rstrip("/")
    root = Path(args.raiz).resolve()
    ROOT = root                         # tone_spec acha a identidade a partir daqui
    try:
        if args.passo == "status":
            step_status(root, args)
            return 0
        if not args.id:
            raise ToolError("Informe o engenheiro com --id.")
        p = Paths(root, args.id)
        if args.passo == "ficha":
            step_sheet(p, args)
        elif args.passo == "importar":
            step_import(p, args)
        elif args.passo == "faladas":
            step_spoken(p, args)
        elif args.passo == "retratos":
            step_portraits(p, args)
        elif args.passo == "harmonizar":
            step_harmonize(p, args)
        elif args.passo == "voz":
            step_voice(p, args)
        elif args.passo == "medir":
            step_measure(p, args)
        elif args.passo == "exportar":
            step_export(p, args)
        elif args.passo == "conferir":
            return 0 if step_check(p, args) else 2
        elif args.passo == "tudo":
            step_portraits(p, args)
            try:
                step_voice(p, args)
            except ToolError as exc:      # sem o servidor de voz, o resto continua valendo
                say(f"⚠ Voz não gerada: {exc}")
            step_export(p, args)
            return 0 if step_check(p, args) else 2
        return 0
    except ToolError as exc:
        say(f"Erro: {exc}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
