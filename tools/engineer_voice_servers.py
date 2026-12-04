"""Servidores de voz cadastrados (o estúdio e o build_engineer escolhem onde gerar as vozes).

O servidor de voz (tools/engineer_voice_server.py) precisa de GPU, torch e dos modelos; ele pode
rodar em outra máquina da rede (o laptop) enquanto o estúdio roda nesta. O cadastro fica em
tools/voice_servers.local.json (fora do git: tem dado desta máquina; nenhum segredo):

    {
      "default": "laptop",
      "servers": [
        {"id": "laptop", "name": "Laptop", "ssh": "laptop", "port": 8766,
         "remote": {"dir": "C:\\\\sp\\\\voices\\\\f1-gatcha", "python": "C:\\\\sp\\\\voices\\\\.venv\\\\Scripts\\\\python.exe",
                    "models": "C:\\\\sp\\\\voices\\\\models", "cache": "C:\\\\sp\\\\voices\\\\hf",
                    "log": "C:\\\\sp\\\\voices\\\\work\\\\server.log"}},
        {"id": "local", "name": "Este computador", "url": "http://127.0.0.1:8766"}
      ]
    }

- "url" fixa o endereço; "ssh" (um host do ~/.ssh/config) faz o endereço sair de `ssh -G <host>`
  (o HostName de lá), então o IP do laptop pode mudar sem mexer aqui.
- "remote" (só com "ssh") deixa ligar e desligar o servidor daquela máquina por SSH: o
  tools/engineer_voice_remote.ps1 da pasta "dir" sobe o servidor fora da sessão SSH e o para.

Só a biblioteca padrão.
"""
import json
import os
import re
import shutil
import subprocess
import time
import urllib.error
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
CONFIG = HERE / "voice_servers.local.json"
LOCAL = {"id": "local", "name": "Este computador", "url": "http://127.0.0.1:8766"}
ID_RE = re.compile(r"[a-z0-9][a-z0-9_-]{0,31}")
HOST_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,252}")
WIN_PATH_RE = re.compile(r"[A-Za-z]:\\[\w .\\-]{1,240}")


class ServerError(Exception):
    """Erro com mensagem em português (servidor fora do ar, máquina inalcançável…)."""


def load() -> dict:
    """O cadastro: o arquivo local, ou só "Este computador" se ele não existir."""
    try:
        data = json.loads(CONFIG.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        data = {}
    servers = [s for s in data.get("servers") or [] if isinstance(s, dict) and ID_RE.fullmatch(str(s.get("id", "")))]
    if not any(s["id"] == "local" for s in servers):
        servers.append(dict(LOCAL))
    default = data.get("default") if any(s["id"] == data.get("default") for s in servers) else servers[0]["id"]
    return {"default": default, "servers": servers}


def save(data: dict) -> None:
    tmp = CONFIG.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    tmp.replace(CONFIG)


def find(data: dict, key: str | None) -> dict | None:
    key = (key or "").strip()
    for s in data["servers"]:
        if s["id"] == key or s.get("name", "").lower() == key.lower():
            return s
    return None


def validate(entry: dict) -> dict:
    """Confere um cadastro vindo da página (nada de comando ou caminho estranho)."""
    sid = str(entry.get("id") or "").strip().lower()
    if not ID_RE.fullmatch(sid):
        raise ServerError("Id do servidor: letras minúsculas, números, - ou _ (até 32).")
    out = {"id": sid, "name": str(entry.get("name") or sid).strip()[:40]}
    url, ssh = str(entry.get("url") or "").strip(), str(entry.get("ssh") or "").strip()
    if url:
        if not re.fullmatch(r"https?://[A-Za-z0-9._\-\[\]:]+(:\d{1,5})?/?", url):
            raise ServerError("Endereço inválido: use http://máquina:porta (ex.: http://192.168.0.16:8766).")
        out["url"] = url.rstrip("/")
    elif ssh:
        if not HOST_RE.fullmatch(ssh):
            raise ServerError("Host SSH inválido (o nome de um Host do ~/.ssh/config, ex.: laptop).")
        out["ssh"] = ssh
    else:
        raise ServerError("Informe o endereço (http://…) ou o host SSH.")
    port = entry.get("port", 8766)
    if not isinstance(port, int) or not 1 <= port <= 65535:
        raise ServerError("Porta inválida.")
    out["port"] = port
    remote = entry.get("remote")
    if remote and "ssh" in out:
        clean = {}
        for key in ("dir", "python", "models", "cache", "log"):
            value = str(remote.get(key) or "").strip()
            if value and not WIN_PATH_RE.fullmatch(value):
                raise ServerError(f"Caminho inválido em {key}: use um caminho do Windows, sem aspas.")
            if value:
                clean[key] = value
        if not {"dir", "python"} <= set(clean):
            raise ServerError("Para ligar por SSH, informe a pasta do projeto (dir) e o Python (python) da máquina.")
        out["remote"] = clean
    return out


# ─────────────────────────────────────────────────────────────── endereço

_RESOLVED: dict = {}


def ssh_exe() -> str | None:
    return shutil.which("ssh") or (r"C:\Windows\System32\OpenSSH\ssh.exe"
                                   if Path(r"C:\Windows\System32\OpenSSH\ssh.exe").exists() else None)


def resolve_host(alias: str) -> str:
    """O HostName de um host do ~/.ssh/config (`ssh -G`), com memória de 1 min."""
    hit = _RESOLVED.get(alias)
    if hit and time.time() - hit[1] < 60:
        return hit[0]
    exe = ssh_exe()
    if not exe:
        raise ServerError("Não achei o ssh nesta máquina para descobrir o endereço de “%s”." % alias)
    try:
        out = subprocess.run([exe, "-G", alias], capture_output=True, text=True, timeout=10,
                             creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0)).stdout
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise ServerError(f"ssh -G {alias} falhou: {exc}") from exc
    host = next((ln.split(None, 1)[1].strip() for ln in out.splitlines() if ln.lower().startswith("hostname ")), "")
    if not host:
        raise ServerError(f"O host SSH “{alias}” não tem endereço no ~/.ssh/config.")
    _RESOLVED[alias] = (host, time.time())
    return host


def url_of(entry: dict) -> str:
    if entry.get("url"):
        return entry["url"].rstrip("/")
    return f"http://{resolve_host(entry['ssh'])}:{int(entry.get('port', 8766))}"


def resolve(value: str | None) -> tuple[str, dict]:
    """(URL, cadastro) de um nome cadastrado, de uma URL ou do padrão (SPEEDORU_VOICE_SERVER vale
    como padrão, se existir)."""
    data = load()
    value = (value or os.environ.get("SPEEDORU_VOICE_SERVER") or "").strip()
    if value.startswith(("http://", "https://")):
        return value.rstrip("/"), {"id": "url", "name": value, "url": value.rstrip("/")}
    entry = find(data, value or data["default"])
    if entry is None:
        names = ", ".join(f"{s['id']} ({s.get('name')})" for s in data["servers"])
        raise ServerError(f"Servidor de voz “{value}” não cadastrado. Cadastrados: {names}.")
    return url_of(entry), entry


# ─────────────────────────────────────────────────────────────── no ar?

def health(url: str, timeout: float = 3.0) -> dict:
    """{up, latency_ms, gpu, busy, protocol, error} do servidor em `url`."""
    t0 = time.time()
    try:
        with urllib.request.urlopen(urllib.request.Request(url + "/health"), timeout=timeout) as resp:
            data = json.loads(resp.read())
    except (urllib.error.URLError, OSError, ValueError) as exc:
        reason = str(getattr(exc, "reason", exc))
        return {"up": False, "error": reason[:160]}
    gpu = data.get("gpu") or {}
    return {"up": True, "latency_ms": round((time.time() - t0) * 1000), "gpu": gpu.get("name") or data.get("device"),
            "gpu_free_mb": gpu.get("free_mb"), "busy": bool(data.get("busy")), "protocol": data.get("protocol", 1),
            "loaded": data.get("loaded") or []}


def status(entry: dict) -> dict:
    """O que a página mostra de um servidor cadastrado."""
    out = {"id": entry["id"], "name": entry.get("name"), "ssh": entry.get("ssh"), "url": entry.get("url"),
           "port": entry.get("port", 8766), "can_start": bool(entry.get("ssh") and entry.get("remote"))}
    try:
        out["address"] = url_of(entry)
    except ServerError as exc:
        out.update(address=None, up=False, error=str(exc))
        return out
    out.update(health(out["address"]))
    return out


# ─────────────────────────────────────────────────────────────── ligar e desligar por SSH

def _remote(entry: dict, action: str, timeout: int = 40) -> str:
    if not (entry.get("ssh") and entry.get("remote")):
        raise ServerError(f"“{entry.get('name')}” não tem como ser ligado daqui (cadastre o host SSH e a pasta).")
    exe = ssh_exe()
    if not exe:
        raise ServerError("Não achei o ssh nesta máquina.")
    r = entry["remote"]
    script = r["dir"].rstrip("\\") + r"\tools\engineer_voice_remote.ps1"
    cmd = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", script, "-Acao", action,
           "-Porta", str(int(entry.get("port", 8766)))]
    if action == "ligar":
        cmd += ["-Pasta", r["dir"], "-Python", r["python"]]
        for key, flag in (("models", "-Modelos"), ("cache", "-Cache"), ("log", "-Log")):
            if r.get(key):
                cmd += [flag, r[key]]
    try:
        proc = subprocess.run([exe, "-o", "BatchMode=yes", "-o", "ConnectTimeout=8", "-o", "LogLevel=ERROR",
                               entry["ssh"], *cmd], capture_output=True, text=True, timeout=timeout,
                              encoding="utf-8", errors="replace",
                              creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    except subprocess.TimeoutExpired as exc:
        raise ServerError(f"“{entry.get('name')}” não respondeu ao SSH em {timeout} s (desligado ou fora da rede?).") from exc
    except OSError as exc:
        raise ServerError(f"Não consegui rodar o ssh: {exc}") from exc
    text = (proc.stdout or "").strip()
    if proc.returncode == 255:
        raise ServerError(f"Não consegui entrar em “{entry['ssh']}” por SSH (máquina desligada, fora da rede ou sem "
                          f"a chave): {(proc.stderr or '').strip()[:200]}")
    if proc.returncode != 0:
        raise ServerError(f"O comando no “{entry.get('name')}” falhou: {(text or proc.stderr or '').strip()[:300]}")
    return text


def start(entry: dict, wait: float = 150.0, say=print) -> dict:
    """Liga o servidor na máquina do cadastro e espera ele responder. Devolve o status."""
    url = url_of(entry)
    if health(url)["up"]:
        return status(entry)
    say(f"Ligando o servidor de voz em “{entry.get('name')}”…")
    out = _remote(entry, "ligar")
    if out:
        say(out.splitlines()[-1])
    t0 = time.time()
    while time.time() - t0 < wait:
        h = health(url, timeout=2)
        if h["up"]:
            say(f"Servidor de voz no ar em “{entry.get('name')}” ({time.time() - t0:.0f} s; {h.get('gpu')}).")
            return status(entry)
        time.sleep(2)
    raise ServerError(f"O servidor em “{entry.get('name')}” foi iniciado mas não respondeu em {wait:.0f} s em {url}. "
                      f"Veja o log na máquina ({entry['remote'].get('log', 'sem log')}) e o firewall (porta "
                      f"{entry.get('port', 8766)}).")


def stop(entry: dict) -> str:
    """Desliga o servidor de voz da máquina do cadastro (só o processo dele)."""
    return _remote(entry, "desligar") or "desligado"
