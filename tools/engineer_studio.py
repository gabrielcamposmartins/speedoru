"""Estúdio de engenheiros do Speedoru: uma página local para criar e editar os engenheiros de corrida.

    python tools/engineer_studio.py                 abre http://127.0.0.1:8770 no navegador
    python tools/engineer_studio.py --porta 8771 --sem-abrir

É a interface do tools/build_engineer.py (a mesma ficha, os mesmos arquivos, os mesmos serviços):
criar um engenheiro a partir de uma direção, aprovar o retrato neutro antes de gerar as outras
expressões, aprovar a voz por duas amostras antes de gerar todas as falas, editar as falas por
categoria, ouvir e refazer um áudio, exportar para o jogo e conferir.

As tarefas rodam aqui no servidor, em duas filas — "rede" (Claude Code e API de imagens) e "gpu"
(Qwen3-TTS no servidor de voz, tools/engineer_voice_server.py) —, uma de cada vez em cada fila. Fechar a página não
interrompe nada; fechar este servidor interrompe.

Só escuta em 127.0.0.1 e só aceita pedidos da própria página (confere Host e Origin): outra página
aberta no navegador não consegue disparar uma geração. As chaves de API nunca passam por aqui: quem
as lê é o build_engineer, na hora de chamar a API, e a página só mostra de onde elas vêm.

Só a biblioteca padrão do Python, mais o que o build_engineer já usa (numpy e Pillow).
"""
import argparse
import json
import queue
import re
import sys
import threading
import time
import traceback
import webbrowser
from collections import defaultdict
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_engineer as be  # noqa: E402
import engineer_voice_servers as vs  # noqa: E402

WEB = HERE / "engineer_studio"
STATIC = {"/": ("index.html", "text/html; charset=utf-8"),
          "/app.js": ("app.js", "text/javascript; charset=utf-8"),
          "/radio.js": ("radio.js", "text/javascript; charset=utf-8"),
          "/app.css": ("app.css", "text/css; charset=utf-8")}
ID_RE = re.compile(r"[a-z][a-z0-9_]{1,31}")
LINE_RE = re.compile(r"[a-z0-9_]{1,64}")
LANG_RE = re.compile(r"[a-z]{2}")
EXPR_RE = re.compile(r"[a-z_]{1,24}")
CATEGORY_LABEL = {"instrucao": "Instrução", "informacao": "Informação", "parabenizacao": "Parabenização",
                  "repreensao": "Repreensão", "comico": "Cômico"}
SHEET_FIELDS = ("name", "role", "team", "concept", "personality", "speech_style", "look")
MAX_BODY = 256 * 1024
SECONDS_PER_AUDIO = 20          # estimativa mostrada antes de gerar (10 a 30 s de GPU por fala, com a conferência do timbre)

CONFIG = SimpleNamespace(root=be.ROOT, port=8770, server_id=None, fixed_url=None)
LOCKS = defaultdict(threading.RLock)     # um por engenheiro: ler-alterar-gravar a ficha, o estado e o manifest
TL = threading.local()                   # a tarefa em curso nesta thread (para onde vão as mensagens)


class Refused(Exception):
    """Pedido recusado, com o código HTTP e a mensagem para a página."""

    def __init__(self, status: int, message: str, **extra):
        super().__init__(message)
        self.status, self.message, self.extra = status, message, extra


class Cancelled(Exception):
    pass


# ─────────────────────────────────────────────────────────────── ponte com o build_engineer

def studio_say(*parts) -> None:
    """As mensagens do build_engineer vão para o registro da tarefa em curso (ou para o terminal)."""
    text = " ".join(str(x) for x in parts).strip("\n")
    job = getattr(TL, "job", None)
    if job is None:
        print(text, flush=True)
        return
    for line in text.splitlines():
        job.log.append(line)
    del job.log[:-300]


_HARMONIZE = be.step_harmonize


def _harmonize_hook(p, args):
    # ao gerar várias expressões seguidas, o pós-processamento roda uma vez só, no fim
    if not getattr(TL, "skip_harmonize", False):
        _HARMONIZE(p, args)


be.say = studio_say
be.step_harmonize = _harmonize_hook


def be_args(**over) -> SimpleNamespace:
    base = dict(refazer=False, so="", provedor=None, modelo_imagem="", sem_harmonizar=False, sem_alinhar=False,
                altura=960, direcao="", por_categoria=8, modelo_texto="", manter=False, idioma="",
                refazer_falas="", limite=0, servidor=voice_url(), servidor_design=be.DESIGN_SERVER,
                tentativas_voz=be.TIMBRE_TRIES, amostras=False, reenquadrar=False,
                # uma imagem por clique: se sair cortada, a página mostra e quem decide refazer é o usuário
                tentativas=1)
    base.update(over)
    return SimpleNamespace(**base)


def paths(eid: str) -> be.Paths:
    if not isinstance(eid, str) or not ID_RE.fullmatch(eid):
        raise Refused(400, "Id inválido: use letras minúsculas, números ou _ (de 2 a 32, começando por letra).")
    return be.Paths(CONFIG.root, eid)


def sheet_of(p: be.Paths) -> dict:
    if not p.sheet.is_file():
        raise Refused(404, f"O engenheiro “{p.id}” não existe.")
    try:
        return be.load_sheet(p)
    except be.ToolError as exc:
        raise Refused(500, str(exc)) from exc


def load_state(p: be.Paths) -> dict:
    return be.read_json(p.work / "studio.json", {}) or {}


def save_state(p: be.Paths, state: dict) -> None:
    be.write_json(p.work / "studio.json", state)


def now() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S")


def expressions(sheet: dict) -> tuple[dict, str | None]:
    try:
        return be.expressions_of(sheet), None
    except be.ToolError as exc:
        return {n: be.EXPRESSIONS[n] for n in be.REQUIRED}, str(exc)


def profile(sheet: dict, lang: str = "") -> dict:
    """A voz do engenheiro: a identidade (a mesma em todos os idiomas — `lang` fica por compatibilidade)."""
    ident = be.identity_cfg(sheet)
    return {"name": ident.get("id") or (f"{sheet.get('id')}@sem-identidade" if ident else None),
            "instruct": ident.get("instruct", ""), "ref_text": ident.get("ref_text", ""),
            "seed": ident.get("seed"), "language": ident.get("language")}


# ─────────────────────────────────────────────────────────────── o que existe em disco

_WAV = {}


def wav(path: Path) -> dict:
    """be.wav_info com memória (a lista é refeita a cada poucos segundos)."""
    try:
        st = path.stat()
    except OSError:
        return {"problem": "arquivo não existe", "duration": 0.0}
    key = (str(path), st.st_mtime_ns, st.st_size)
    if key not in _WAV:
        if len(_WAV) > 4000:
            _WAV.clear()
        _WAV[key] = be.wav_info(path)
    return _WAV[key]


def mtime(path: Path) -> int:
    try:
        return path.stat().st_mtime_ns // 1_000_000
    except OSError:
        return 0


def read_manifest(p: be.Paths, lang: str) -> dict:
    return be.read_manifest(p.voice / lang / "manifest.json")


def audio_status(p: be.Paths, sheet: dict, lang: str) -> dict:
    """Por fala: ok (áudio do texto, da identidade de voz e da instrução de emoção atuais), antigo (de
    outro texto, outra voz ou outro tom), falta, problema (mudo, inválido) ou sem_texto (tem
    {variáveis} e não tem versão falada). Um "ok" com o timbre fora da identidade leva um aviso."""
    manifest = read_manifest(p, lang)
    out = {}
    for ln in sheet["lines"]:
        text = be.spoken_text(ln, lang)
        spec = be.line_spec(sheet, p.id, lang, ln) or {}
        dest = p.voice / lang / f"{ln['id']}.wav"
        have = manifest.get(ln["id"]) or {}
        item = {"status": "falta", "duration": None, "seed": have.get("seed"), "seed_manual": bool(have.get("seed_manual")),
                "url": None, "tone": spec.get("tone", "calm")}
        if dest.is_file():
            info = wav(dest)
            item["duration"] = info.get("duration")
            item["url"] = f"/media/{p.id}/voice/{lang}/{ln['id']}.wav?v={mtime(dest)}"
            if info["problem"]:
                item["status"], item["problem"] = "problema", info["problem"]
            elif text is not None and have.get("texto") == text and have.get("voice") == spec.get("name") \
                    and have.get("instruct") == spec.get("instruct"):
                item["status"] = "ok"
                pace = be.pace_problem(text, info.get("duration") or 0)
                if pace:
                    item["warning"] = pace
                if have.get("timbre") is not None:
                    item["timbre"] = have["timbre"]
                    if not have.get("timbre_ok", True):
                        item["warning"] = (f"timbre {have['timbre']:.2f} abaixo do limiar "
                                           f"{be.timbre_min(have.get('timbre_juiz')):.2f}: soa como outra pessoa — refaça")
            else:
                item["status"] = "antigo"
        if text is None:
            item["status"] = "sem_texto"
        out[ln["id"]] = item
    return out


def portrait_status(p: be.Paths, sheet: dict) -> tuple[list, str | None]:
    wanted, warning = expressions(sheet)
    meta = be.read_json(p.source / "meta.json", {}) or {}
    report = (be.read_json(p.work / "portraits.json", {}) or {}).get("expressions") or {}
    base_made = (meta.get(be.BASE) or {}).get("created") or ""
    out = []
    for name, desc in wanted.items():
        final = p.portraits / f"{name}.png"
        info = meta.get(name) or {}
        made = info.get("created") or ""
        out.append({
            "name": name, "description": desc, "base": name == be.BASE, "required": name in be.REQUIRED,
            "exists": final.is_file(), "url": f"/media/{p.id}/portrait/{name}.png?v={mtime(final)}" if final.is_file() else None,
            # a expressão é redesenhada a partir do neutro: se o neutro mudou depois, ela é de outro rosto
            "stale": bool(final.is_file() and name != be.BASE and base_made and made and made < base_made),
            "created": made or None, "model": info.get("model"), "delta_e": (report.get(name) or {}).get("delta_e"),
            # a figura tem de caber inteira: bordas (esquerda, direita, de cima) em que ela saiu cortada
            "cut": [be.EDGE_LABEL[c] for c in ((report.get(name) or {}).get("cut") or info.get("cut") or [])
                    if c in be.EDGE_LABEL],
        })
    return out, warning


def neutral_approved(state: dict, portraits: list) -> bool:
    if "neutral_approved" in state:
        return bool(state["neutral_approved"])
    # engenheiro feito pela linha de comando: se já tem as outras expressões, o neutro foi aceito
    return any(x["exists"] and not x["base"] and not x["stale"] for x in portraits)


def voice_approved(state: dict, sheet: dict, lang: str, counts: dict) -> bool:
    saved = (state.get("voice") or {}).get(lang) or {}
    if saved.get("profile") == profile(sheet, lang).get("name") and "approved" in saved:
        return bool(saved["approved"])
    # engenheiro feito pela linha de comando: com bem mais áudios que as amostras, a voz foi aceita
    return counts.get("ok", 0) > len(be.tone_samples(sheet, lang)) + 2


def sample_plan(p: be.Paths, sheet: dict, lang: str, everything: bool = False) -> list[tuple[str, str, str]]:
    """O que a aprovação da voz precisa gerar: por tom, a fala de amostra no tom ("tom") e a mesma
    fala no tom calmo ("calma"), para comparar. Só o que ainda não existe, a não ser com `everything`."""
    manifest = read_manifest(p, lang)
    compare = be.read_manifest(be.compare_dir(p, lang) / "manifest.json")
    calm = be.tone_spec(sheet, p.id, lang, "calm")
    by_id = {ln["id"]: ln for ln in sheet["lines"]}
    plan = []
    for tone, lid in be.tone_samples(sheet, lang).items():
        line = by_id[lid]
        text = be.spoken_text(line, lang)
        spec = be.line_spec(sheet, p.id, lang, line)
        if everything or not be.line_is_fresh(manifest.get(lid), text, spec, p.voice / lang / f"{lid}.wav"):
            plan.append(("tom", tone, lid))
        if tone != "calm" and (everything or not be.line_is_fresh(
                compare.get(lid), text, calm, be.compare_dir(p, lang) / f"{lid}.wav")):
            plan.append(("calma", tone, lid))
    return plan


def tone_rows(p: be.Paths, sheet: dict, lang: str, audio: dict) -> list:
    """Para a página: por tom, a instrução de emoção, a fala de amostra no tom e calma, e o que foi medido."""
    measured = ((be.read_json(p.work / "voice_emotion.json", {}) or {}).get("samples") or {}).get(lang) or {}
    by_id = {ln["id"]: ln for ln in sheet["lines"]}
    samples = be.tone_samples(sheet, lang)
    compare = be.read_manifest(be.compare_dir(p, lang) / "manifest.json")
    rows = []
    for tone in be.tones_in_use(sheet):
        spec = be.tone_spec(sheet, p.id, lang, tone) or {}
        lid = samples.get(tone)
        calm_wav = be.compare_dir(p, lang) / f"{lid}.wav" if lid else None
        row = measured.get(tone) or {}
        rows.append({
            "tone": tone, "label": be.TONES[tone]["label"], "instruct": spec.get("instruct"),
            "gain_db": spec.get("gain_db", 0.0),
            "lines": sum(1 for ln in sheet["lines"] if be.line_tone(ln) == tone),
            "sample": lid, "text": be.spoken_text(by_id[lid], lang) if lid else None,
            "audio": audio.get(lid) if lid else None,
            "calm_url": f"/media/{p.id}/compare/{lang}/{lid}.wav?v={mtime(calm_wav)}" if calm_wav and calm_wav.is_file() else None,
            "calm_seed": (compare.get(lid) or {}).get("seed") if lid else None,
            "delta": row.get("delta") if row.get("line") == lid else None,
            "calm_metrics": row.get("calm") if row.get("line") == lid else None,
            "tone_metrics": row.get("tone") if row.get("line") == lid else None,
        })
    return rows


def timbre_summary(p: be.Paths, lang: str) -> dict | None:
    """Quanto os áudios atuais se parecem com a identidade de voz (medido na geração)."""
    sheet = be.read_json(p.sheet, {}) or {}
    ident = be.identity_cfg(sheet).get("id")
    vals = [(e["timbre"], lid, e.get("timbre_juiz")) for lid, e in read_manifest(p, lang).items()
            if e.get("voice") == ident and e.get("timbre") is not None]
    if not vals:
        return None
    judge = next((j for _, _, j in vals if j), None)
    return {"n": len(vals), "min": round(min(v[0] for v in vals), 2),
            "mean": round(sum(v[0] for v in vals) / len(vals), 2), "judge": judge,
            "limit": be.timbre_min(judge), "below": sorted(lid for s, lid, j in vals if s < be.timbre_min(j))}


OWN_WRITES = {}     # (engenheiro, idioma) → quando este servidor gravou o manifest pela última vez


def busy_elsewhere(p: be.Paths, lang: str) -> str | None:
    """Outro processo (a linha de comando) gravando áudios deste engenheiro agora? Dois processos
    gravando o mesmo manifest.json perderiam entradas um do outro."""
    changed = mtime(p.voice / lang / "manifest.json") / 1000
    if not changed:
        return None
    age = time.time() - changed
    if age < 300 and changed > OWN_WRITES.get((p.id, lang), 0) + 2:
        return (f"Outro processo gravou áudios de “{p.id}” [{lang}] há {age:.0f} s (o build_engineer pela linha "
                f"de comando?). Espere ele terminar para gerar voz por aqui.")
    return None


def counts_of(statuses: dict) -> dict:
    out = {"ok": 0, "antigo": 0, "falta": 0, "problema": 0, "sem_texto": 0}
    for item in statuses.values():
        out[item["status"]] += 1
    return out


def summary(path: Path) -> dict | None:
    sheet = be.read_json(path)
    if not isinstance(sheet, dict) or not ID_RE.fullmatch(str(sheet.get("id", ""))) or sheet["id"] != path.stem:
        return None
    p = be.Paths(CONFIG.root, sheet["id"])
    sheet.setdefault("languages", ["en", "ja"])
    sheet.setdefault("lines", [])
    portraits, _ = portrait_status(p, sheet)
    audio = {lang: counts_of(audio_status(p, sheet, lang)) for lang in sheet["languages"] if LANG_RE.fullmatch(lang)}
    missing = []
    lacking = [x["name"] for x in portraits if not x["exists"]]
    stale = [x["name"] for x in portraits if x["stale"]]
    if lacking:
        missing.append(f"{len(lacking)} retrato(s)")
    if stale:
        missing.append(f"{len(stale)} retrato(s) de um neutro antigo")
    cut = [x["name"] for x in portraits if x["cut"] and x["exists"]]
    if cut:
        missing.append(f"{len(cut)} retrato(s) cortado(s) pela borda")
    for lang, c in audio.items():
        todo = c["falta"] + c["antigo"] + c["problema"]
        if todo:
            missing.append(f"{todo} áudio(s) em {lang}")
        if c["sem_texto"]:
            missing.append(f"{c['sem_texto']} fala(s) sem versão falada em {lang}")
    if not sheet["lines"]:
        missing.append("falas")
    if not p.data.is_file():
        missing.append("exportar")
    base = next((x for x in portraits if x["base"]), None)
    return {"id": sheet["id"], "name": sheet.get("name") or sheet["id"], "role": sheet.get("role"),
            "team": sheet.get("team"), "portrait": base["url"] if base else None,
            "portraits": sum(1 for x in portraits if x["exists"]), "portraits_total": len(portraits),
            "lines": len(sheet["lines"]), "audio": audio, "exported": p.data.is_file(), "missing": missing}


def all_engineers() -> list:
    folder = CONFIG.root / "tools" / "data" / "engineers"
    out = []
    for path in sorted(folder.glob("*.json")) if folder.is_dir() else []:
        try:
            item = summary(path)
        except Exception as exc:        # uma ficha quebrada não derruba a lista
            item = {"id": path.stem, "name": path.stem, "error": f"{type(exc).__name__}: {exc}", "missing": [],
                    "audio": {}, "portraits": 0, "portraits_total": 0, "lines": 0, "exported": False}
        if item:
            out.append(item)
    return out


def detail(eid: str) -> dict:
    p = paths(eid)
    with LOCKS[eid]:
        sheet = sheet_of(p)
        state = load_state(p)
    portraits, warning = portrait_status(p, sheet)
    neutral = next((x for x in portraits if x["base"]), {})
    look_at = state.get("look_at") or ""
    voice = {}
    audio = {}
    for lang in sheet["languages"]:
        if not LANG_RE.fullmatch(lang):
            continue
        audio[lang] = audio_status(p, sheet, lang)
        counts = counts_of(audio[lang])
        prof = profile(sheet, lang)
        ref = be.identity_files(p.work)[0]
        saved = (state.get("voice") or {}).get(lang) or {}
        voice[lang] = {
            "profile": {k: prof.get(k) for k in ("name", "instruct", "ref_text", "seed", "language")},
            "approved": voice_approved(state, sheet, lang, counts), "counts": counts,
            "tones": tone_rows(p, sheet, lang, audio[lang]),
            "samples_to_make": len(sample_plan(p, sheet, lang)),
            "reference": f"/media/{eid}/voice-ref/identity.wav?v={mtime(ref)}" if ref.is_file() else None,
            "timbre": timbre_summary(p, lang),
            "description_changed": bool(saved.get("described") and saved["described"] != [prof.get("instruct"), prof.get("ref_text")]),
            "busy": busy_elsewhere(p, lang),
        }
    lines = []
    for ln in sheet["lines"]:
        lines.append({"id": ln["id"], "category": ln.get("category"), "event": ln.get("event"),
                      "expression": ln.get("expression") or be.CATEGORY_EXPRESSION.get(ln.get("category"), be.BASE),
                      "mood": ln.get("mood"), "text": ln.get("text") or {}, "spoken": ln.get("spoken") or {},
                      # o tom da voz: o escolhido na fala ("tone") ou o que a expressão pede
                      "tone": be.line_tone(ln), "tone_fixed": ln.get("tone") or "",
                      "needs_spoken": any(be.PLACEHOLDER.search((ln.get("text") or {}).get(lang) or "")
                                          for lang in sheet["languages"]),
                      "audio": {lang: audio[lang][ln["id"]] for lang in audio}})
    image_cfg = sheet.get("image") or {}
    provider = be.pick_provider(image_cfg.get("provider") or "auto")
    return {
        "id": eid, "sheet": {k: sheet.get(k) for k in ("id", "gender", "age", "palette", "languages", *SHEET_FIELDS)},
        "portraits": portraits, "portrait_warning": warning,
        "neutral_approved": neutral_approved(state, portraits),
        "look_changed": bool(look_at and neutral.get("created") and look_at > neutral["created"]),
        "image": {"provider": provider, "model": image_cfg.get("model") or (be.OPENAI_MODEL if provider == "openai" else be.GEMINI_MODEL)},
        "contact_sheet": f"/media/{eid}/contact.png?v={mtime(p.work / 'contact_sheet.png')}" if (p.work / "contact_sheet.png").is_file() else None,
        "voice": voice, "lines": lines, "exported": p.data.is_file(), "exported_at": mtime(p.data) or None,
        "tones": {t: be.TONES[t]["label"] for t in be.TONES}, "expression_tone": be.EXPRESSION_TONE,
        "last_check": state.get("last_check"), "sheet_busy": eid in sheet_busy(),
        "radio": be.radio_params(sheet), "radio_custom": isinstance((sheet.get("voice") or {}).get("radio"), dict),
        "radio_spec": be.radio_spec(),
        "voice_seed": int((sheet.get("voice") or {}).get("seed", 42)),
    }


# ─────────────────────────────────────────────────────────────── servidores de voz
#
# Onde as vozes são geradas: o servidor cadastrado em uso (tools/voice_servers.local.json, por
# padrão o laptop) ou uma URL fixa vinda de --servidor. A página mostra, troca, cadastra e testa, e
# liga ou desliga por SSH o servidor de uma máquina cadastrada com "remote".

SERVER_OPS: dict = {}          # id → {"state": "ligando"/"desligando"/"ok"/"erro", "message": …, "at": …}
SERVER_OPS_LOCK = threading.Lock()


def voice_entry() -> dict:
    """O cadastro do servidor em uso."""
    if CONFIG.fixed_url:
        return {"id": "url", "name": CONFIG.fixed_url, "url": CONFIG.fixed_url}
    reg = vs.load()
    return vs.find(reg, CONFIG.server_id or reg["default"]) or vs.find(reg, reg["default"])


def voice_url() -> str:
    """O endereço do servidor em uso (o do laptop sai do ~/.ssh/config, então pode mudar)."""
    try:
        return vs.url_of(voice_entry())
    except vs.ServerError:
        return be.SERVER


def ensure_voice_up() -> str:
    """Numa tarefa de voz: se o servidor em uso está desligado e dá para ligar daqui, liga (e avisa no
    registro da tarefa). Devolve o endereço."""
    entry = voice_entry()
    url = voice_url()
    if vs.health(url, timeout=4)["up"]:
        return url
    if entry.get("remote"):
        be.say(f"O servidor de voz “{entry.get('name')}” está desligado: ligando por SSH (leva até ~1 min)…")
        try:
            vs.start(entry, say=be.say)
        except vs.ServerError as exc:
            raise be.ToolError(str(exc)) from exc
        _SERVICES["at"] = 0
        return vs.url_of(entry)
    raise be.ToolError(f"O servidor de voz “{entry.get('name')}” não respondeu em {url}.")


def servers_view() -> dict:
    reg = vs.load()
    current = voice_entry()
    with SERVER_OPS_LOCK:
        ops = dict(SERVER_OPS)
    out = []
    for entry in reg["servers"]:
        st = vs.status(entry)
        st["remote"] = entry.get("remote")
        st["op"] = ops.get(entry["id"])
        out.append(st)
    return {"default": reg["default"], "current": current.get("id"), "fixed_url": CONFIG.fixed_url,
            "servers": out, "config": str(vs.CONFIG)}


def _server_op(entry: dict, action: str) -> None:
    def run():
        with SERVER_OPS_LOCK:
            SERVER_OPS[entry["id"]] = {"state": "ligando" if action == "start" else "desligando", "message": "",
                                       "at": time.time()}
        log = []
        try:
            if action == "start":
                vs.start(entry, say=log.append)
                message = log[-1] if log else "no ar"
            else:
                message = vs.stop(entry)
            state = "ok"
        except vs.ServerError as exc:
            state, message = "erro", str(exc)
        with SERVER_OPS_LOCK:
            SERVER_OPS[entry["id"]] = {"state": state, "message": message, "at": time.time()}
        _SERVICES["at"] = 0
    threading.Thread(target=run, daemon=True, name=f"servidor-{entry['id']}").start()


def servers_action(body: dict) -> dict:
    action = body.get("action")
    reg = vs.load()
    sid = str(body.get("id") or "")
    try:
        if action == "save":
            entry = vs.validate(body.get("entry") or {})
            reg["servers"] = [s for s in reg["servers"] if s["id"] != entry["id"]] + [entry]
            vs.save(reg)
            return {"ok": True, "message": f"“{entry['name']}” cadastrado."}
        entry = vs.find(reg, sid)
        if entry is None:
            raise Refused(404, "Servidor não cadastrado.")
        if action == "select":
            if CONFIG.fixed_url:
                raise Refused(409, "O estúdio foi aberto com --servidor <URL>: feche e abra sem ele para trocar.")
            reg["default"] = entry["id"]
            vs.save(reg)
            CONFIG.server_id = entry["id"]
            _SERVICES["at"] = 0
            return {"ok": True, "message": f"Gerando vozes em “{entry.get('name')}”."}
        if action == "delete":
            if entry["id"] == "local":
                raise Refused(409, "“Este computador” fica sempre no cadastro.")
            reg["servers"] = [s for s in reg["servers"] if s["id"] != entry["id"]]
            if reg["default"] == entry["id"]:
                reg["default"] = "local"
                CONFIG.server_id = "local"
            vs.save(reg)
            return {"ok": True, "message": f"“{entry.get('name')}” removido."}
        if action == "test":
            st = vs.status(entry)
            if st.get("up"):
                return {"ok": True, "message": f"“{entry.get('name')}” no ar em {st['address']}: {st.get('gpu')}, "
                                               f"{st.get('latency_ms')} ms" + (" (gerando agora)" if st.get("busy") else "")}
            return {"ok": False, "message": f"“{entry.get('name')}” não respondeu"
                    + (f" em {st['address']}" if st.get("address") else "") + f": {st.get('error')}"
                    + (" — dá para ligar por aqui." if st.get("can_start") else "")}
        if action in ("start", "stop"):
            if not entry.get("remote"):
                raise Refused(409, f"“{entry.get('name')}” não tem como ser ligado daqui (falta o host SSH e a pasta).")
            _server_op(entry, action)
            return {"ok": True, "message": ("Ligando" if action == "start" else "Desligando")
                    + f" o servidor em “{entry.get('name')}”…"}
    except vs.ServerError as exc:
        raise Refused(400, str(exc)) from exc
    raise Refused(400, "Ação desconhecida.")


# ─────────────────────────────────────────────────────────────── serviços

_SERVICES = {"at": 0.0, "data": None}
_SERVICES_LOCK = threading.Lock()


def services() -> dict:
    with _SERVICES_LOCK:
        if _SERVICES["data"] and time.time() - _SERVICES["at"] < 6:
            return _SERVICES["data"]
        entry = voice_entry()
        url = voice_url()
        h = vs.health(url, timeout=3)
        with SERVER_OPS_LOCK:
            op = SERVER_OPS.get(entry.get("id"))
        keys = {prov: (be.find_key(prov)[1] or None) for prov in be.KEY_NAMES}     # só a origem, nunca o valor
        data = {
            "voice": {"up": h["up"], "gpu": h.get("gpu"), "url": url, "name": entry.get("name"), "id": entry.get("id"),
                      "latency_ms": h.get("latency_ms"), "busy": h.get("busy"), "error": h.get("error"),
                      "can_start": bool(entry.get("remote")), "op": op,
                      "start": str(CONFIG.root / "tools" / "engineer_voice.bat")},
            "claude": {"found": bool(be.find_claude())},
            "image": {"keys": keys, "provider": be.pick_provider("auto") if any(keys.values()) else None},
        }
        _SERVICES.update(at=time.time(), data=data)
        return data


# ─────────────────────────────────────────────────────────────── filas de tarefas

class Job:
    def __init__(self, kind, eid, queue_name, label, cost, fn, total=0):
        self.id = f"t{int(time.time() * 1000):x}{len(JOBS):02d}"
        self.kind, self.engineer, self.queue, self.label, self.cost, self.fn = kind, eid, queue_name, label, cost, fn
        self.status, self.log, self.done, self.total, self.error = "fila", [], 0, total, None
        self.created, self.started, self.finished = time.time(), None, None
        self.cancel = threading.Event()

    def public(self) -> dict:
        return {"id": self.id, "kind": self.kind, "engineer": self.engineer, "queue": self.queue,
                "label": self.label, "cost": self.cost, "status": self.status, "done": self.done,
                "total": self.total, "error": self.error, "log": self.log[-12:], "created": self.created,
                "started": self.started, "finished": self.finished, "cancelling": self.cancel.is_set()}


JOBS = {}
JOBS_LOCK = threading.Lock()
QUEUES = {"rede": queue.Queue(), "gpu": queue.Queue()}
SHEET_JOBS = {"ficha", "faladas"}        # reescrevem a ficha inteira: enquanto rodam, a edição espera


def submit(kind, eid, queue_name, label, cost, fn, total=0) -> dict:
    with JOBS_LOCK:
        job = Job(kind, eid, queue_name, label, cost, fn, total)
        JOBS[job.id] = job
        for old in [j for j in JOBS.values() if j.status in ("feito", "erro", "cancelado")][:-40]:
            del JOBS[old.id]
    QUEUES[queue_name].put(job)
    return job.public()


def sheet_busy() -> set:
    with JOBS_LOCK:
        return {j.engineer for j in JOBS.values() if j.kind in SHEET_JOBS and j.status in ("fila", "rodando")}


def check_cancel(job) -> None:
    if job.cancel.is_set():
        raise Cancelled()


def worker(name: str) -> None:
    while True:
        job = QUEUES[name].get()
        if job.status != "fila":
            continue
        job.status, job.started = "rodando", time.time()
        TL.job = job
        try:
            job.fn(job)
            job.status = "feito"
        except Cancelled:
            job.status = "cancelado"
            job.log.append("Cancelado: o que já estava pronto foi mantido.")
        except be.ToolError as exc:
            job.status, job.error = "erro", str(exc)
        except Exception as exc:     # erro de programa: a mensagem vai para a página, o rastro para o terminal
            traceback.print_exc()
            job.status, job.error = "erro", f"{type(exc).__name__}: {exc}"
        finally:
            TL.job = None
            job.finished = time.time()


def cancel_job(jid: str) -> dict:
    with JOBS_LOCK:
        job = JOBS.get(jid)
        if not job:
            raise Refused(404, "Tarefa não encontrada.")
        if job.status == "fila":
            job.status, job.finished = "cancelado", time.time()
        elif job.status == "rodando":
            job.cancel.set()     # para depois do item em andamento (uma chamada já feita não volta)
        return job.public()


# ─────────────────────────────────────────────────────────────── tarefas: texto (Claude Code)

def job_sheet(p: be.Paths, direction: str, per_category: int):
    def run(job):
        be.step_sheet(p, be_args(direcao=direction, por_categoria=per_category))
        with LOCKS[p.id]:
            save_state(p, {"neutral_approved": False, "look_at": now()})
    return run


def job_spoken(p: be.Paths):
    return lambda job: be.step_spoken(p, be_args())


def job_look(p: be.Paths, phrase: str):
    def run(job):
        sheet = be.load_sheet(p)
        schema = {"type": "object", "properties": {"look": {"type": "string"}}, "required": ["look"]}
        prompt = (
            f"Personagem: {sheet.get('name')}, {sheet.get('role', 'engenheiro de corrida')} do Speedoru.\n\n"
            f"Descrição visual atual (em inglês, usada pelo gerador de imagens):\n{sheet.get('look', '')}\n\n"
            f"Ajuste pedido pelo usuário: {phrase}\n\n"
            "Reescreva a descrição visual aplicando SÓ esse ajuste e mantendo todo o resto como está. Em inglês. "
            "Só a aparência (rosto, cabelo, headset da equipe, uniforme): sem pose nem expressão. Sem nomes de "
            "marcas, sem texto nem logotipo na roupa. Personagem original, adequado a todas as idades.")
        be.say("Pedindo ao Claude Code a aparência ajustada…")
        data = be.ask_claude(prompt, schema)
        look = str(data.get("look") or "").strip()
        if not look:
            raise be.ToolError("O Claude Code devolveu uma descrição vazia.")
        with LOCKS[p.id]:
            sheet = be.load_sheet(p)
            sheet["look"] = look[:3000]
            be.write_json(p.sheet, sheet)
            state = load_state(p)
            state.update(look_at=now(), neutral_approved=False)
            save_state(p, state)
        be.say("Aparência atualizada na ficha. Gere o retrato neutro de novo para ver o resultado.")
    return run


def next_line_id(sheet: dict, event: str) -> str:
    used = {ln["id"] for ln in sheet["lines"]}
    n = 1
    while f"{event}_{n:02d}" in used:
        n += 1
    return f"{event}_{n:02d}"


def job_more_lines(p: be.Paths, category: str, amount: int):
    def run(job):
        sheet = be.load_sheet(p)
        notes = be.event_notes(p.root)
        events = "\n".join(f"- {ev} [{cat}]: {notes.get(ev, '')}" for ev, cat in be.EVENT_CATEGORY.items())
        have = "\n".join(f"- {(ln.get('text') or {}).get('en') or (ln.get('text') or {}).get('pt') or ''}"
                         for ln in sheet["lines"] if ln.get("category") == category) or "(nenhuma)"
        item = be._line_schema()
        schema = {"type": "object", "properties": {"lines": {"type": "array", "items": item, "minItems": amount,
                                                             "maxItems": amount}}, "required": ["lines"]}
        prompt = (
            f"Personagem: {sheet.get('name')}, {sheet.get('role', 'engenheiro de corrida')}. "
            f"{sheet.get('personality', '')} {sheet.get('speech_style', '')}\n\n"
            f"Escreva exatamente {amount} falas NOVAS da categoria “{category}” — {be.CATEGORIES[category]}.\n"
            f"Falas que este personagem já tem nessa categoria (não repita a ideia nem a piada):\n{have}\n\n"
            "Cada fala tem: category (sempre a categoria pedida); event (o gatilho do jogo em que ela toca; "
            "varie os gatilhos); expression (neutral, talking, happy, angry, worried ou laughing); en (inglês, "
            "como é dita no rádio); ja (japonês natural, a mesma fala, no jeito do personagem); pt (tradução em "
            "português do Brasil).\n"
            f"{be.RADIO_RULES}\n\n"
            f"Gatilhos do jogo [categoria usual]: quando acontecem\n{events}")
        be.say(f"Pedindo {amount} falas de “{category}” ao Claude Code…")
        data = be.ask_claude(prompt, schema)
        added = 0
        with LOCKS[p.id]:
            sheet = be.load_sheet(p)
            for raw in (data.get("lines") or [])[:amount]:
                event = raw.get("event") if raw.get("event") in be.EVENT_CATEGORY else "lap_complete"
                expression = raw.get("expression") if raw.get("expression") in be.REQUIRED else be.CATEGORY_EXPRESSION[category]
                text = {k: str(raw.get(k) or "").strip()[:400] for k in ("en", "ja", "pt")}
                if not text["en"] and not text["ja"]:
                    continue
                sheet["lines"].append({"id": next_line_id(sheet, event), "category": category, "event": event,
                                       "expression": expression, "text": text})
                added += 1
            be.write_json(p.sheet, sheet)
        be.say(f"{added} falas novas em “{category}”.")
    return run


# ─────────────────────────────────────────────────────────────── tarefas: retratos (API de imagens)

def job_portraits(p: be.Paths, names: list[str]):
    def run(job):
        made = 0
        TL.skip_harmonize = True
        try:
            for i, name in enumerate(names):
                check_cancel(job)
                job.done = i
                be.step_portraits(p, be_args(so=name, refazer=True))
                made += 1
                if name == be.BASE:
                    with LOCKS[p.id]:
                        state = load_state(p)
                        state["neutral_approved"] = False
                        save_state(p, state)
        finally:
            TL.skip_harmonize = False
            if made:
                _HARMONIZE(p, be_args())     # mesma tela e cores iguais às do neutro, uma vez só
        job.done = len(names)
    return run


def job_harmonize(p: be.Paths):
    return lambda job: _HARMONIZE(p, be_args())


def portrait_targets(p: be.Paths, sheet: dict) -> list[str]:
    """As expressões que faltam ou que são de um neutro antigo (o neutro não entra)."""
    portraits, _ = portrait_status(p, sheet)
    return [x["name"] for x in portraits if not x["base"] and (not x["exists"] or x["stale"])]


# ─────────────────────────────────────────────────────────────── tarefas: voz (servidor de voz)

def voice_ready(ready: set, p: be.Paths, lang: str = "", spec: dict | None = None) -> None:
    """Uma vez por tarefa: garante a identidade de voz do engenheiro (a referência e o vetor; a
    referência que já existe nunca é trocada). A mesma identidade vale para todos os idiomas."""
    if "identity" in ready:
        return
    url = ensure_voice_up()            # (liga o servidor por SSH se precisar, fora da trava da ficha)
    with LOCKS[p.id]:
        be.ensure_identity(url, p)
    ready.add("identity")


def synth(p: be.Paths, lang: str, line_id: str, force: bool, ready: set, seed: int | None = None) -> bool:
    """Gera o áudio de uma fala na voz do personagem, no tom dela (o texto é lido da ficha na hora),
    com o timbre conferido. Com `force`, refaz com a seed seguinte. Com `seed` (escolhido na página),
    gera uma vez só, exatamente com ele (be.synth_line(fixed=True))."""
    voice_ready(ready, p, lang)
    with LOCKS[p.id]:
        sheet = be.load_sheet(p)
        line = next((ln for ln in sheet["lines"] if ln["id"] == line_id), None)
        have = read_manifest(p, lang).get(line_id)
    if line is None:
        be.say(f"[{lang}] {line_id}: a fala não existe mais — pulada.")
        return False
    text = be.spoken_text(line, lang)
    if text is None:
        be.say(f"[{lang}] {line_id}: tem {{variáveis}} e não tem versão falada — pulada.")
        return False
    spec = be.line_spec(sheet, p.id, lang, line)
    dest = p.voice / lang / f"{line_id}.wav"
    if be.line_is_fresh(have, text, spec, dest) and not force and seed is None:
        return False
    busy = busy_elsewhere(p, lang)
    if busy:
        raise be.ToolError(busy)
    manual = seed is not None
    if not manual:
        same_voice = bool(have and have.get("voice") == spec["name"] and have.get("seed") is not None)
        seed = int(have["seed"]) + 1 if (force and same_voice) else spec["seed"]
    t0 = time.time()
    be.say(f"[{lang}] {line_id}: gerando com o seed {seed}" + (" (escolhido à mão)" if manual else ""))
    # mudo, cortado, em loop ou com o timbre fora da identidade: o synth_line tenta as seeds seguintes
    # (com seed manual, não: gera uma vez e avisa)
    entry = be.synth_line(voice_url(), spec, text, seed, dest, fixed=manual)
    with LOCKS[p.id]:
        manifest = read_manifest(p, lang)       # relido: o mesmo formato que o passo “voz” grava
        manifest[line_id] = {"id": line_id, **entry}
        be.write_json(p.voice / lang / "manifest.json", [manifest[k] for k in sorted(manifest)])
        OWN_WRITES[(p.id, lang)] = time.time()
    be.say(f"[{lang}] {line_id} ({be.TONES[spec['tone']]['label']}): {entry['duracao']} s em {time.time() - t0:.0f} s "
           f"(seed {entry['seed']}{', manual' if manual else ''}, timbre {entry['timbre']:.2f})"
           + ("" if entry["timbre_ok"] else " ⚠ timbre abaixo do limiar")
           + (f" — ⚠ {entry['problema']}" if entry["problema"] else ""))
    return True


def synth_compare(p: be.Paths, lang: str, line_id: str, ready: set) -> None:
    """A fala de amostra no tom calmo, para ouvir e medir a diferença para a fala no tom."""
    voice_ready(ready, p, lang)
    with LOCKS[p.id]:
        sheet = be.load_sheet(p)
    line = next((ln for ln in sheet["lines"] if ln["id"] == line_id), None)
    text = be.spoken_text(line, lang) if line else None
    if text is None:
        return
    calm = be.tone_spec(sheet, p.id, lang, "calm")
    folder = be.compare_dir(p, lang)
    entry = be.synth_line(voice_url(), calm, text, calm["seed"], folder / f"{line_id}.wav")
    with LOCKS[p.id]:
        manifest = be.read_manifest(folder / "manifest.json")
        manifest[line_id] = {"id": line_id, **entry}
        be.write_json(folder / "manifest.json", [manifest[k] for k in sorted(manifest)])
    be.say(f"[{lang}] {line_id} no tom calmo (comparação): {entry['duracao']} s")


def new_identity(p: be.Paths) -> str:
    """Outra voz: a referência atual da identidade é guardada (voice_identity_<data>.wav/.npy) e a
    próxima tarefa cria outra pela descrição, com a seed seguinte, no servidor de modelos."""
    with LOCKS[p.id]:
        sheet = be.load_sheet(p)
        ident = sheet.setdefault("voice", {}).setdefault("identity", {})
        if not (ident.get("instruct") and ident.get("ref_text")):
            raise be.ToolError("Para outra voz, descreva a voz na ficha (descrição e frase de referência).")
        stamp = time.strftime("%Y%m%d-%H%M%S")
        for path in be.identity_files(p.work):
            if path.exists():
                path.replace(path.with_name(f"{path.stem}_{stamp}{path.suffix}"))
        ident["seed"] = int(ident.get("seed", 42)) + 1
        for key in ("id", "profile"):
            ident.pop(key, None)
        be.write_json(p.sheet, sheet)
    return f"seed {ident['seed']}"


def job_voice_samples(p: be.Paths, lang: str, new_voice: bool):
    def run(job):
        ready = set()
        if new_voice:
            # antes de guardar a voz atual: alguém no ar consegue criar a nova? (senão a ficha ficaria
            # sem identidade e nenhuma fala poderia ser gerada)
            who, where = be.can_design(ensure_voice_up())
            if who is None:
                raise be.ToolError(where + "\nA voz atual não foi mexida.")
            what = new_identity(p)
            be.say(f"identidade de voz nova ({what}); a anterior ficou guardada em {p.work.name}/voice_identity_*.")
        voice_ready(ready, p, lang)
        with LOCKS[p.id]:
            sheet = be.load_sheet(p)
        prof = profile(sheet, lang)
        plan = sample_plan(p, sheet, lang)
        with LOCKS[p.id]:
            state = load_state(p)
            state.setdefault("voice", {})[lang] = {"approved": False, "profile": prof["name"],
                                                   "described": [prof.get("instruct"), prof.get("ref_text")]}
            save_state(p, state)
        job.total = len(plan)
        be.say(f"[{lang}] {len(plan)} áudios de amostra (a mesma voz, um tom por fala).")
        for i, (kind, _tone, lid) in enumerate(plan):
            check_cancel(job)
            job.done = i
            if kind == "tom":
                synth(p, lang, lid, False, ready)
            else:
                synth_compare(p, lang, lid, ready)
        job.done = len(plan)
        be.step_measure(p, be_args())
    return run


def voice_targets(p: be.Paths, sheet: dict, lang: str) -> list[str]:
    return [lid for lid, item in audio_status(p, sheet, lang).items() if item["status"] in ("falta", "antigo", "problema")]


def job_voice_lines(p: be.Paths, lang: str, ids: list[str], force: bool, seed: int | None = None):
    def run(job):
        ready = set()
        for i, lid in enumerate(ids):
            check_cancel(job)
            job.done = i
            synth(p, lang, lid, force, ready, seed)
        job.done = len(ids)
        if len(ids) > 3:
            be.step_measure(p, be_args())
    return run


# ─────────────────────────────────────────────────────────────── ações da página

def text_field(value, limit: int, name: str) -> str:
    if not isinstance(value, str):
        raise Refused(400, f"“{name}” deve ser um texto.")
    value = value.replace("\r\n", "\n").strip()
    if len(value) > limit:
        raise Refused(400, f"“{name}” passa de {limit} caracteres.")
    return value


def guard_sheet(eid: str) -> None:
    if eid in sheet_busy():
        raise Refused(409, "Uma tarefa está reescrevendo a ficha deste engenheiro. Tente de novo quando ela terminar.")


def create_engineer(body: dict) -> dict:
    p = paths(body.get("id"))
    if p.sheet.exists():
        raise Refused(409, f"Já existe um engenheiro com o id “{p.id}”.")
    if p.id in sheet_busy():
        raise Refused(409, f"A ficha de “{p.id}” já está sendo criada.")
    direction = text_field(body.get("direcao", ""), 600, "direção")
    per = body.get("por_categoria", 8)
    if per not in (3, 4, 5, 6, 8, 10):
        raise Refused(400, "Falas por categoria: 3, 4, 5, 6, 8 ou 10.")
    return submit("ficha", p.id, "rede", f"Criar a ficha de “{p.id}”", f"1 pedido ao Claude Code ({5 * per} falas)",
                  job_sheet(p, direction, per))


def patch_sheet(eid: str, body: dict) -> dict:
    p = paths(eid)
    guard_sheet(eid)
    with LOCKS[eid]:
        sheet = sheet_of(p)
        state = load_state(p)
        for key, value in (body.get("fields") or {}).items():
            if key not in SHEET_FIELDS:
                raise Refused(400, f"Campo desconhecido: {key}")
            value = text_field(value, 3000 if key in ("look", "personality", "speech_style") else 300, key)
            if key == "look" and value != sheet.get("look"):
                state["look_at"] = now()       # a aparência mudou: o retrato neutro precisa ser refeito
            sheet[key] = value
        if "voice_seed" in body:      # o seed base das gerações em lote
            sheet.setdefault("voice", {})["seed"] = seed_field(body["voice_seed"])
        radio = None
        if "radio" in body:           # a voz de rádio que o jogo aplica nas falas (aba Rádio)
            try:
                radio = be.clean_radio(body["radio"])
            except ValueError as exc:
                raise Refused(400, str(exc)) from exc
            sheet.setdefault("voice", {})["radio"] = radio
            sheet["voice"].pop("radio_mask", None)       # (a máscara única de antes não vale mais)
        # a voz é uma só (a identidade, a mesma em todos os idiomas): {"identity": {...}}; um idioma
        # no lugar de "identity" (o formato antigo da página) também vale para a identidade
        for key_, fields in (body.get("voice") or {}).items():
            if key_ != "identity" and (not LANG_RE.fullmatch(str(key_)) or key_ not in sheet["languages"]):
                raise Refused(400, f"Idioma desconhecido: {key_}")
            if not isinstance(fields, dict):
                raise Refused(400, "Campos de voz inválidos.")
            ident = sheet.setdefault("voice", {}).setdefault("identity", {})
            ident.setdefault("language", be.TTS_LANGUAGE.get(sheet["languages"][0], "Auto"))
            ident.setdefault("seed", 42)
            for key, value in fields.items():
                if key not in ("instruct", "ref_text"):
                    raise Refused(400, f"Campo de voz desconhecido: {key}")
                ident[key] = text_field(value, 600, key)
        be.write_json(p.sheet, sheet)
        save_state(p, state)
        if radio is not None:
            radio_to_game(p, radio)
    copied = []
    if radio is not None and body.get("radio_all"):     # os mesmos ajustes nos outros engenheiros
        for other in all_engineers():
            oid = other.get("id")
            if not oid or oid == eid or other.get("error") or oid in sheet_busy():
                continue
            op = paths(oid)
            with LOCKS[oid]:
                osheet = sheet_of(op)
                osheet.setdefault("voice", {})["radio"] = dict(radio)
                osheet["voice"].pop("radio_mask", None)
                be.write_json(op.sheet, osheet)
                radio_to_game(op, radio)
            copied.append(other.get("name") or oid)
    return {"ok": True, "copied": copied}


def radio_to_game(p: be.Paths, radio: dict) -> None:
    """A voz de rádio vale no jogo na hora: se o engenheiro já foi exportado, só o "radio" do
    engineer.json é trocado (o resto continua sendo o da última exportação)."""
    data = be.read_json(p.data)
    if isinstance(data, dict):
        data["radio"] = dict(radio)
        data.pop("radio_mask", None)
        be.write_json(p.data, data)


def line_patch(sheet: dict, line: dict, body: dict) -> None:
    if "category" in body:
        if body["category"] not in be.CATEGORIES:
            raise Refused(400, "Categoria desconhecida.")
        line["category"] = body["category"]
    if "event" in body:
        if body["event"] not in be.EVENT_CATEGORY:
            raise Refused(400, "Gatilho desconhecido.")
        line["event"] = body["event"]
    if "expression" in body:
        known = set(be.EXPRESSIONS) | set(sheet.get("expressions") or {})
        if body["expression"] not in known:
            raise Refused(400, "Expressão desconhecida.")
        line["expression"] = body["expression"]
    if "tone" in body:      # "" volta ao automático (o tom que a expressão pede)
        if body["tone"] and body["tone"] not in be.TONES:
            raise Refused(400, "Tom desconhecido.")
        if body["tone"]:
            line["tone"] = body["tone"]
        else:
            line.pop("tone", None)
    for field in ("text", "spoken"):
        for lang, value in (body.get(field) or {}).items():
            allowed = set(sheet["languages"]) | ({"pt"} if field == "text" else set())
            if lang not in allowed:
                raise Refused(400, f"Idioma desconhecido: {lang}")
            value = text_field(value, 400, f"{field}.{lang}")
            if field == "spoken":
                if be.PLACEHOLDER.search(value):
                    raise Refused(400, "A versão falada não pode ter {variáveis}: é o texto que a voz diz.")
                spoken = line.setdefault("spoken", {})
                if value:
                    spoken[lang] = value
                else:
                    spoken.pop(lang, None)
                if not spoken:
                    line.pop("spoken", None)
            else:
                line.setdefault("text", {})[lang] = value


def edit_line(eid: str, lid: str, body: dict) -> dict:
    p = paths(eid)
    guard_sheet(eid)
    if not LINE_RE.fullmatch(lid):
        raise Refused(400, "Id de fala inválido.")
    with LOCKS[eid]:
        sheet = sheet_of(p)
        line = next((ln for ln in sheet["lines"] if ln["id"] == lid), None)
        if line is None:
            raise Refused(404, "Essa fala não existe.")
        line_patch(sheet, line, body)
        be.write_json(p.sheet, sheet)
    return {"ok": True}


def add_line(eid: str, body: dict) -> dict:
    p = paths(eid)
    guard_sheet(eid)
    category = body.get("category")
    if category not in be.CATEGORIES:
        raise Refused(400, "Categoria desconhecida.")
    with LOCKS[eid]:
        sheet = sheet_of(p)
        if len(sheet["lines"]) >= 600:
            raise Refused(400, "Falas demais neste engenheiro.")
        event = next(ev for ev, cat in be.EVENT_CATEGORY.items() if cat == category) if category != "comico" else "lap_complete"
        line = {"id": next_line_id(sheet, event), "category": category, "event": event,
                "expression": be.CATEGORY_EXPRESSION[category],
                "text": {**{lang: "" for lang in sheet["languages"]}, "pt": ""}}
        line_patch(sheet, line, {k: v for k, v in body.items() if k in ("event", "expression", "text")})
        if "event" in body:
            line["id"] = next_line_id(sheet, line["event"])
        sheet["lines"].append(line)
        be.write_json(p.sheet, sheet)
    return {"ok": True, "id": line["id"]}


def remove_line(eid: str, lid: str) -> dict:
    p = paths(eid)
    guard_sheet(eid)
    if not LINE_RE.fullmatch(lid):
        raise Refused(400, "Id de fala inválido.")
    with LOCKS[eid]:
        sheet = sheet_of(p)
        if not any(ln["id"] == lid for ln in sheet["lines"]):
            raise Refused(404, "Essa fala não existe.")
        sheet["lines"] = [ln for ln in sheet["lines"] if ln["id"] != lid]
        be.write_json(p.sheet, sheet)
        # o áudio da fala removida sai junto (senão ficaria órfão em assets/)
        for lang in sheet["languages"]:
            if not LANG_RE.fullmatch(lang) or busy_elsewhere(p, lang):
                continue
            wav_path = p.voice / lang / f"{lid}.wav"
            manifest = read_manifest(p, lang)
            if wav_path.is_file():
                wav_path.unlink()
                import_file = wav_path.with_name(wav_path.name + ".import")
                if import_file.is_file():
                    import_file.unlink()
            if lid in manifest:
                del manifest[lid]
                be.write_json(p.voice / lang / "manifest.json", [manifest[k] for k in sorted(manifest)])
                OWN_WRITES[(p.id, lang)] = time.time()
    return {"ok": True}


def approve(eid: str, body: dict) -> dict:
    p = paths(eid)
    value = bool(body.get("value", True))
    with LOCKS[eid]:
        sheet = sheet_of(p)
        state = load_state(p)
        if body.get("what") == "neutral":
            if value and not (p.portraits / f"{be.BASE}.png").is_file():
                raise Refused(409, "Ainda não há retrato neutro para aprovar.")
            state["neutral_approved"] = value
        elif body.get("what") == "voice":
            lang = body.get("lang")
            if lang not in sheet["languages"] or not LANG_RE.fullmatch(str(lang)):
                raise Refused(400, "Idioma desconhecido.")
            prof = profile(sheet, lang)
            saved = (state.get("voice") or {}).get(lang) or {}
            state.setdefault("voice", {})[lang] = {**saved, "approved": value, "profile": prof.get("name")}
        else:
            raise Refused(400, "Aprovar o quê?")
        save_state(p, state)
    return {"ok": True}


def confirmed(body: dict, amount: int, what: str) -> None:
    """Geração só com clique explícito: a página manda a quantidade que mostrou ao usuário."""
    if body.get("confirmar") != amount:
        raise Refused(409, f"Confirme a geração de {amount} {what}.", quantidade=amount)


def seed_field(value) -> int:
    """Um seed vindo da página: inteiro de 0 a 4294967295."""
    if isinstance(value, bool) or not isinstance(value, int) or not 0 <= value < 2 ** 32:
        raise Refused(400, "O seed é um número inteiro de 0 a 4294967295.")
    return value


def need_voice_server() -> None:
    """Antes de aceitar uma tarefa de voz: o servidor em uso responde, ou dá para ligá-lo daqui (a
    própria tarefa liga, e avisa no registro dela)."""
    if not services()["voice"]["up"]:
        _SERVICES["at"] = 0     # confere de novo no próximo pedido
        voice = services()["voice"]
        if not voice["up"] and not voice["can_start"]:
            raise Refused(503, f"O servidor de voz “{voice['name']}” não respondeu em {voice['url']} "
                               f"({voice.get('error') or 'sem resposta'}). Ligue-o na máquina dele "
                               f"(tools/engineer_voice.bat) ou escolha outro em “Servidores de voz”.")


def start_job(eid: str, body: dict) -> dict:
    p = paths(eid)
    kind = body.get("kind")
    with LOCKS[eid]:
        sheet = sheet_of(p)
        state = load_state(p)
    name = sheet.get("name") or eid
    portraits, _ = portrait_status(p, sheet)
    has_neutral = (p.source / f"{be.BASE}.png").is_file()
    image_cfg = sheet.get("image") or {}
    provider = be.pick_provider(image_cfg.get("provider") or "auto")

    if kind in ("portrait_neutral", "portrait_one", "portraits_rest"):
        if not sheet.get("look"):
            raise Refused(409, "A ficha não tem a aparência (look).")
        if not be.find_key(provider)[0]:
            raise Refused(503, f"Sem chave da API de imagens ({provider}).")
        if kind == "portrait_neutral":
            names = [be.BASE]
        elif kind == "portrait_one":
            names = [body.get("expression")]
            wanted, _ = expressions(sheet)
            if not isinstance(names[0], str) or not EXPR_RE.fullmatch(names[0]) or names[0] not in wanted:
                raise Refused(400, "Expressão desconhecida.")
            if names[0] == be.BASE:
                raise Refused(400, "Para o neutro, use “gerar o retrato neutro”.")
        else:
            names = portrait_targets(p, sheet)
            if not names:
                raise Refused(409, "Não há expressão faltando.")
        if kind != "portrait_neutral":
            if not has_neutral:
                raise Refused(409, "Gere o retrato neutro primeiro: as expressões são redesenhadas a partir dele.")
            if not neutral_approved(state, portraits):
                raise Refused(409, "Aprove o retrato neutro antes de gerar as outras expressões.")
            if any(x["base"] and x["cut"] for x in portraits):
                raise Refused(409, "O retrato neutro está cortado pela borda: gere-o de novo antes das outras "
                                   "expressões (elas são redesenhadas a partir dele).")
        confirmed(body, len(names), "imagem(ns) pela API paga")
        label = f"{name}: retrato {names[0]}" if len(names) == 1 else f"{name}: {len(names)} expressões"
        return submit(kind, eid, "rede", label, f"{len(names)} imagem(ns) — API {provider} (paga)",
                      job_portraits(p, names), total=len(names))
    if kind == "reframe":
        if not has_neutral:
            raise Refused(409, "Ainda não há retrato neutro.")
        return submit(kind, eid, "rede", f"{name}: dar espaço ao neutro para os gestos", "sem custo",
                      lambda job: be.step_portraits(p, be_args(so=be.BASE, reenquadrar=True)))
    if kind == "harmonize":
        if not has_neutral:
            raise Refused(409, "Ainda não há retrato neutro.")
        return submit(kind, eid, "rede", f"{name}: refazer o pós-processamento dos retratos", "sem custo", job_harmonize(p))
    if kind == "look":
        guard_sheet(eid)
        phrase = text_field(body.get("frase", ""), 400, "ajuste")
        if not phrase:
            raise Refused(400, "Escreva o ajuste (ex.: “cabelo mais curto”).")
        return submit(kind, eid, "rede", f"{name}: ajustar a aparência", "1 pedido ao Claude Code", job_look(p, phrase))
    if kind == "more_lines":
        guard_sheet(eid)
        category, amount = body.get("category"), body.get("quantidade", 5)
        if category not in be.CATEGORIES or amount not in (1, 2, 3, 5, 8):
            raise Refused(400, "Categoria ou quantidade inválida.")
        return submit(kind, eid, "rede", f"{name}: {amount} falas de {CATEGORY_LABEL[category]}",
                      "1 pedido ao Claude Code", job_more_lines(p, category, amount))
    if kind == "faladas":
        guard_sheet(eid)
        return submit(kind, eid, "rede", f"{name}: versões faladas das falas com {{variáveis}}",
                      "1 pedido ao Claude Code", job_spoken(p))
    if kind in ("voice_samples", "voice_new", "voice_missing", "voice_line"):
        lang = body.get("lang")
        if not isinstance(lang, str) or not LANG_RE.fullmatch(lang) or lang not in sheet["languages"]:
            raise Refused(400, "Idioma desconhecido.")
        if not profile(sheet, lang).get("name") and not be.identity_files(p.work)[0].exists():
            raise Refused(409, "A ficha não tem voz: descreva a voz na aba Ficha.")
        busy = busy_elsewhere(p, lang)
        if busy:
            raise Refused(409, busy)
        need_voice_server()
        statuses = audio_status(p, sheet, lang)
        approved = voice_approved(state, sheet, lang, counts_of(statuses))
        if kind in ("voice_samples", "voice_new"):
            plan = sample_plan(p, sheet, lang, everything=kind == "voice_new")
            if not be.tone_samples(sheet, lang):
                raise Refused(409, "Não há fala para servir de amostra (escreva as falas primeiro).")
            if not plan:
                raise Refused(409, "As amostras desta voz já existem: ouça e aprove, ou peça outra voz.")
            confirmed(body, len(plan), "áudio(s) de amostra")
            tones = len({tone for _, tone, _ in plan})
            label = f"{name} [{lang}]: " + ("outra voz, " if kind == "voice_new" else "voz, ") + f"{len(plan)} amostras"
            new = kind == "voice_new" or not be.identity_files(p.work)[0].exists()
            return submit(kind, eid, "gpu", label,
                          f"{len(plan)} áudios de {tones} tons" + (" e 1 identidade de voz nova" if new else "")
                          + f" (GPU local, ≈{max(2, round((len(plan) * SECONDS_PER_AUDIO + (90 if new else 0)) / 60))} min)",
                          job_voice_samples(p, lang, kind == "voice_new"), total=len(plan))
        if kind == "voice_missing":
            if not approved:
                raise Refused(409, "Aprove a voz pelas amostras antes de gerar todas as falas.")
            ids = voice_targets(p, sheet, lang)
            if not ids:
                raise Refused(409, "Não falta nenhum áudio neste idioma.")
            confirmed(body, len(ids), "áudio(s)")
            if body.get("seed") is not None:            # o seed base, editado na hora: vai para a ficha
                base = seed_field(body["seed"])
                with LOCKS[eid]:
                    sheet = sheet_of(p)
                    sheet.setdefault("voice", {})["seed"] = base
                    be.write_json(p.sheet, sheet)
            return submit(kind, eid, "gpu", f"{name} [{lang}]: {len(ids)} áudios que faltam",
                          f"{len(ids)} áudios (GPU local, ≈{max(1, round(len(ids) * SECONDS_PER_AUDIO / 60))} min)",
                          job_voice_lines(p, lang, ids, force=False), total=len(ids))
        lid = body.get("line")
        if not isinstance(lid, str) or not LINE_RE.fullmatch(lid) or lid not in statuses:
            raise Refused(400, "Essa fala não existe.")
        if statuses[lid]["status"] == "sem_texto":
            raise Refused(409, "Essa fala tem {variáveis}: escreva a versão falada antes de gerar o áudio.")
        seed = seed_field(body["seed"]) if body.get("seed") is not None else None
        return submit(kind, eid, "gpu", f"{name} [{lang}]: áudio de {lid}"
                      + (f" (seed {seed})" if seed is not None else ""), "1 áudio (GPU local)",
                      job_voice_lines(p, lang, [lid], force=True, seed=seed), total=1)
    raise Refused(400, "Tarefa desconhecida.")


def export_and_check(eid: str) -> dict:
    """Exporta para o jogo e confere, na hora (é rápido e não usa serviço nenhum)."""
    p = paths(eid)
    capture = SimpleNamespace(log=[])
    with LOCKS[eid]:
        sheet_of(p)
        TL.job = capture
        try:
            be.step_export(p, be_args())
            complete = be.step_check(p, be_args())
        except be.ToolError as exc:
            raise Refused(409, str(exc)) from exc
        finally:
            TL.job = None
        result = {"text": "\n".join(capture.log).strip(), "complete": bool(complete), "at": now()}
        state = load_state(p)
        state["last_check"] = result
        save_state(p, state)
    return result


def media(eid: str, kind: str, rest: list[str]) -> tuple[Path, str]:
    """Arquivo de um engenheiro, montado de partes conferidas (nunca de um caminho vindo do pedido)."""
    p = paths(eid)
    if kind == "portrait" and len(rest) == 1 and rest[0].endswith(".png") and EXPR_RE.fullmatch(rest[0][:-4]):
        return p.portraits / rest[0], "image/png"
    if kind == "voice" and len(rest) == 2 and LANG_RE.fullmatch(rest[0]) and rest[1].endswith(".wav") \
            and LINE_RE.fullmatch(rest[1][:-4]):
        return p.voice / rest[0] / rest[1], "audio/wav"
    if kind == "voice-ref" and rest == ["identity.wav"]:
        return be.identity_files(p.work)[0], "audio/wav"      # a referência da identidade de voz
    if kind == "compare" and len(rest) == 2 and LANG_RE.fullmatch(rest[0]) and rest[1].endswith(".wav") \
            and LINE_RE.fullmatch(rest[1][:-4]):
        return be.compare_dir(p, rest[0]) / rest[1], "audio/wav"
    if kind == "contact.png" and not rest:
        return p.work / "contact_sheet.png", "image/png"
    raise Refused(404, "Arquivo não encontrado.")


# ─────────────────────────────────────────────────────────────── HTTP

class Handler(BaseHTTPRequestHandler):
    server_version = "SpeedoruStudio/1"
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):      # silencioso: a página pergunta o estado a cada poucos segundos
        pass

    # —— respostas
    def reply(self, status: int, data, ctype="application/json; charset=utf-8") -> None:
        raw = data if isinstance(data, bytes) else json.dumps(data, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(raw)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(raw)

    def refuse(self, exc: Refused) -> None:
        self.reply(exc.status, {"erro": exc.message, **exc.extra})

    # —— quem pode pedir
    def local_host(self) -> bool:
        return self.headers.get("Host", "") in (f"127.0.0.1:{CONFIG.port}", f"localhost:{CONFIG.port}")

    def own_page(self) -> bool:
        origin = self.headers.get("Origin")
        if origin is not None and origin not in (f"http://127.0.0.1:{CONFIG.port}", f"http://localhost:{CONFIG.port}"):
            return False
        return self.headers.get("Sec-Fetch-Site") in (None, "same-origin", "none")

    def body(self) -> dict:
        if not self.headers.get("Content-Type", "").startswith("application/json"):
            raise Refused(415, "Mande JSON.")
        try:
            length = int(self.headers.get("Content-Length") or 0)
        except ValueError as exc:
            raise Refused(400, "Content-Length inválido.") from exc
        if length > MAX_BODY:
            raise Refused(413, "Pedido grande demais.")
        try:
            data = json.loads(self.rfile.read(length).decode("utf-8")) if length else {}
        except ValueError as exc:
            raise Refused(400, "JSON inválido.") from exc
        if not isinstance(data, dict):
            raise Refused(400, "Mande um objeto JSON.")
        return data

    def handle_safely(self, fn) -> None:
        try:
            if not self.local_host():
                raise Refused(403, "Este servidor só atende em 127.0.0.1.")
            fn()
        except Refused as exc:
            self.refuse(exc)
        except (BrokenPipeError, ConnectionError):
            pass
        except Exception as exc:
            traceback.print_exc()
            self.refuse(Refused(500, f"Erro interno: {type(exc).__name__}: {exc}"))

    # —— rotas
    def do_GET(self):
        self.handle_safely(self.get)

    do_HEAD = do_GET

    def do_POST(self):
        self.handle_safely(self.post)

    def do_DELETE(self):
        self.handle_safely(self.post)

    def get(self) -> None:
        path = self.path.split("?", 1)[0]
        if path in STATIC:
            name, ctype = STATIC[path]
            self.reply(200, (WEB / name).read_bytes(), ctype)
            return
        parts = [x for x in path.split("/") if x]
        if parts == ["api", "state"]:
            with JOBS_LOCK:
                jobs = [j.public() for j in JOBS.values()]
            self.reply(200, {
                "services": services(), "engineers": all_engineers(), "jobs": jobs,
                "meta": {"categories": CATEGORY_LABEL, "events": list(be.EVENT_CATEGORY),
                         "event_category": be.EVENT_CATEGORY, "expressions": list(be.EXPRESSIONS),
                         "category_expression": be.CATEGORY_EXPRESSION, "seconds_per_audio": SECONDS_PER_AUDIO}})
        elif len(parts) == 3 and parts[:2] == ["api", "engineers"]:
            self.reply(200, detail(parts[2]))
        elif parts == ["api", "voice-servers"]:
            self.reply(200, servers_view())
        elif len(parts) >= 3 and parts[0] == "media":
            file, ctype = media(parts[1], parts[2], parts[3:])
            if not file.is_file():
                raise Refused(404, "Arquivo não encontrado.")
            self.reply(200, file.read_bytes(), ctype)
        else:
            raise Refused(404, "Não encontrado.")

    def post(self) -> None:
        if not self.own_page():
            raise Refused(403, "Pedido recusado: só a própria página do estúdio pode alterar ou gerar.")
        parts = [x for x in self.path.split("?", 1)[0].split("/") if x]
        body = self.body()
        delete = self.command == "DELETE"
        if parts[:1] != ["api"]:
            raise Refused(404, "Não encontrado.")
        if delete:
            if len(parts) == 5 and parts[1] == "engineers" and parts[3] == "lines":
                self.reply(200, remove_line(parts[2], parts[4]))
                return
            raise Refused(404, "Não encontrado.")
        if parts == ["api", "engineers"]:
            self.reply(202, create_engineer(body))
        elif parts == ["api", "voice-servers"]:
            self.reply(200, servers_action(body))
        elif len(parts) == 4 and parts[1] == "jobs" and parts[3] == "cancel":
            self.reply(200, cancel_job(parts[2]))
        elif len(parts) == 4 and parts[1] == "engineers":
            eid, action = parts[2], parts[3]
            if action == "sheet":
                self.reply(200, patch_sheet(eid, body))
            elif action == "lines":
                self.reply(200, add_line(eid, body))
            elif action == "approve":
                self.reply(200, approve(eid, body))
            elif action == "jobs":
                self.reply(202, start_job(eid, body))
            elif action == "export":
                self.reply(200, export_and_check(eid))
            else:
                raise Refused(404, "Não encontrado.")
        elif len(parts) == 5 and parts[1] == "engineers" and parts[3] == "lines":
            self.reply(200, edit_line(parts[2], parts[4], body))
        else:
            raise Refused(404, "Não encontrado.")


def main() -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description="Estúdio de engenheiros do Speedoru (página local).")
    parser.add_argument("--porta", type=int, default=8770, help="porta em 127.0.0.1 (padrão 8770)")
    parser.add_argument("--sem-abrir", action="store_true", help="não abre o navegador")
    parser.add_argument("--servidor", default="",
                        help="servidor de voz: nome cadastrado (tools/voice_servers.local.json) ou URL fixa; padrão: "
                             "o padrão do cadastro (troca-se pela página)")
    parser.add_argument("--raiz", default=str(be.ROOT), help=argparse.SUPPRESS)     # para testes fora do projeto
    args = parser.parse_args()
    CONFIG.root, CONFIG.port = Path(args.raiz).resolve(), args.porta
    if args.servidor.startswith(("http://", "https://")):
        CONFIG.fixed_url = args.servidor.rstrip("/")
    elif args.servidor:
        entry = vs.find(vs.load(), args.servidor)
        if entry is None:
            print(f"Servidor de voz “{args.servidor}” não cadastrado em {vs.CONFIG}.")
            return 1
        CONFIG.server_id = entry["id"]
    be.ROOT = CONFIG.root               # o build_engineer acha a identidade de voz a partir daqui
    class Server(ThreadingHTTPServer):
        # No Windows, reutilizar o endereço deixaria abrir dois estúdios na mesma porta (duas filas
        # gravando os mesmos arquivos): sem isso, o segundo falha e avisa.
        allow_reuse_address = False
        daemon_threads = True

    try:
        httpd = Server(("127.0.0.1", args.porta), Handler)
    except OSError as exc:
        print(f"Não consegui abrir a porta {args.porta}: {exc}\nO estúdio já está aberto? Tente --porta {args.porta + 1}.")
        return 1
    httpd.daemon_threads = True
    for name in QUEUES:
        threading.Thread(target=worker, args=(name,), daemon=True, name=f"fila-{name}").start()
    url = f"http://127.0.0.1:{args.porta}/"
    print(f"\n  Estúdio de engenheiros do Speedoru\n  Página:   {url}\n  Projeto:  {CONFIG.root}\n"
          f"  Voz:      {voice_entry().get('name')} ({voice_url()})\n  Ctrl+C encerra (as tarefas em andamento param junto).\n", flush=True)
    if not args.sem_abrir:
        threading.Timer(0.6, lambda: webbrowser.open(url)).start()
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print("\nEncerrado.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
