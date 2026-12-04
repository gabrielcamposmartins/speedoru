"""Servidor de voz dos engenheiros de corrida do Speedoru: UMA voz por personagem, com emoção.

O problema que ele resolve: com um perfil de voz por tom (cada um criado por VoiceDesign), cada
tom saía com um timbre diferente — parecia uma pessoa diferente a cada fala. Aqui o timbre e a
emoção vêm de lugares separados:

  timbre   a IDENTIDADE do personagem: o vetor de locutor (x-vector, 2048 números) que o
           codificador de locutor do Qwen3-TTS-Base extrai de um áudio de referência calmo.
           Fica gravado em tools/data/engineers/<id>/voice_identity.npy e é o mesmo em todas as
           falas, em todos os tons e em todos os idiomas.
  emoção   a instrução (`instruct`) do Qwen3-TTS-CustomVoice, por fala: "furiosa, gritando…".

O CustomVoice aceita instrução de emoção, mas só com os 9 speakers pré-definidos; cada speaker
é um vetor no mesmo lugar onde o Base põe o x-vector da referência (é assim que o ajuste fino
oficial cria speakers novos). Este servidor põe ali o x-vector da identidade do personagem: o
modelo fala com o timbre da identidade e a emoção da instrução, sem perfil por tom.

E mede: /embed devolve o embedding de locutor de um verificador independente (ECAPA do
speechbrain; sem ele, WavLM-SV) — não o codificador usado para gerar —, para o build_engineer
comparar cada fala com a referência da identidade e refazer a que fugir do timbre.

Uso (com um Python que tenha torch com CUDA e qwen-tts==0.1.1, por exemplo o .venv do
assets-pipeline/local-server):

    python tools/engineer_voice_server.py --modelos D:\\modelos\\qwen3-tts --porta 8766
    python tools/engineer_voice_server.py --host 0.0.0.0 ...      para o estúdio de outra máquina usar

Precisa das pastas Qwen3-TTS-12Hz-1.7B-CustomVoice e Qwen3-TTS-12Hz-1.7B-Base (do Base só o
codificador de locutor é carregado, uns 50 MB de GPU). O verificador (ECAPA, ~80 MB, se o
speechbrain estiver instalado; senão WavLM-SV, ~380 MB) é baixado do Hugging Face na primeira
medida (--cache escolhe a pasta). Escuta em 127.0.0.1, a não ser com --host. Usa uns 4,5 GB de GPU.
Tudo o que é pesado roda aqui: quem usa (o estúdio, o build_engineer) só precisa de numpy.

Rotas (JSON; pedidos de navegador, com Origin, são recusados; até 24 MB por pedido):
  GET  /health                     dispositivo, GPU, modelos, protocolo, ocupado
  POST /identity  {audio}          → {xvector: base64 de float32[2048], duration}
  POST /reference {audio}          → {reference_id, judge}   (a referência do timbre, em memória)
  POST /tts       {text, language, xvector, instruct, seed, sampling, reference_id?}
                                   → {audio: data URL WAV 24 kHz, duration, lead_s, tail_s,
                                      timbre?, judge?, seed, tries}
  POST /tts_batch {items: [{text, language, xvector, instruct}, ...], seed, sampling, reference_id?}
                                   → {results: [{audio, duration, lead_s, tail_s, hit_limit, timbre?}]}
  POST /embed     {audios: [...], reference_id?} → {judge, embeddings, scores?}
  POST /unload                     descarrega os modelos da GPU
  POST /design    {text, instruct, language, seed}
                                   → {reference_audio: data URL WAV, duration, seed, tries, hit_limit,
                                      warning?}   a referência de uma voz NOVA, criada pela descrição
                                      (VoiceDesign). Só existe se a pasta Qwen3-TTS-12Hz-1.7B-VoiceDesign
                                      está na pasta de modelos ("design" em features do /health). Os
                                      outros modelos saem da GPU e o desenho roda num processo à parte
                                      (os dois modelos não cabem juntos em 6 GB); a fala seguinte
                                      recarrega o CustomVoice.
  (reference_id que o servidor não conhece → HTTP 409 com reference_unknown: mande /reference de novo)
"""
import argparse
import base64
import hashlib
import io
import json
import os
import random
import re
import sys
import threading
import time
import traceback
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import numpy as np

SAMPLE_RATE = 24000
TOKENS_PER_SECOND = 12.5          # tokenizer de 12 Hz
CJK_RE = re.compile(r"[぀-ヿ㐀-鿿가-힯]")
LANGUAGES = ["Auto", "Chinese", "English", "Japanese", "Korean", "German", "French", "Russian",
             "Portuguese", "Spanish", "Italian"]
ECAPA_MODEL = "speechbrain/spkrec-ecapa-voxceleb"
DESIGN_MODEL = "Qwen3-TTS-12Hz-1.7B-VoiceDesign"      # (o VoiceDesign só existe em 1.7B)
DESIGN_TIMEOUT = 900
SV_MODEL = "microsoft/wavlm-base-plus-sv"


def _sampling(temperature: float, top_k: int, top_p: float) -> dict:
    return {"temperature": temperature, "top_k": top_k, "top_p": top_p,
            "subtalker_temperature": temperature, "subtalker_top_k": top_k, "subtalker_top_p": top_p}


# os mesmos nomes do servidor do assets-pipeline
SAMPLING = {
    "estavel": _sampling(0.6, 20, 0.85),
    "equilibrado": _sampling(0.75, 35, 0.95),
    "padrao": {},
    "expressivo": _sampling(1.0, 80, 1.0),
}


class UserError(Exception):
    pass


def max_tokens_for(text: str) -> int:
    """~2× a duração esperada da fala: corta geração que não termina (loop)."""
    cjk = len(CJK_RE.findall(text))
    return int(min(4096, 80 + 1.8 * (len(text) - cjk) + 5 * cjk))


def decode_wav(data: str) -> tuple[np.ndarray, int]:
    import soundfile as sf
    if data.startswith("data:"):
        data = data.split(",", 1)[1]
    wav, sr = sf.read(io.BytesIO(base64.b64decode(data)), dtype="float32", always_2d=True)
    return wav.mean(axis=1).astype(np.float32), int(sr)


def encode_wav(wav: np.ndarray, sr: int) -> str:
    import soundfile as sf
    buf = io.BytesIO()
    sf.write(buf, np.clip(wav, -1.0, 1.0), sr, format="WAV", subtype="PCM_16")
    return "data:audio/wav;base64," + base64.b64encode(buf.getvalue()).decode("ascii")


def resample(wav: np.ndarray, sr: int, to: int) -> np.ndarray:
    if sr == to:
        return wav
    import torch
    import torchaudio.functional as AF
    return AF.resample(torch.from_numpy(wav), sr, to).numpy().astype(np.float32)


def trim_silence(wav: np.ndarray, sr: int, top_db: float = 40.0, pad_ms: int = 60) -> np.ndarray:
    if wav.size == 0:
        return wav
    frame = max(1, int(0.02 * sr))
    n = len(wav) // frame
    if n < 2:
        return wav
    level = 20 * np.log10(np.maximum(np.sqrt((wav[:n * frame].reshape(n, frame) ** 2).mean(axis=1)), 1e-9))
    loud = np.nonzero(level > level.max() - top_db)[0]
    if not len(loud):
        return wav
    pad = int(sr * pad_ms / 1000)
    return wav[max(0, loud[0] * frame - pad): min(len(wav), (loud[-1] + 1) * frame + pad)]


def normalize_rms(wav: np.ndarray, target_db: float = -20.0, peak_db: float = -1.0) -> np.ndarray:
    if wav.size == 0:
        return wav
    rms = float(np.sqrt(np.mean(np.square(wav))))
    if rms > 1e-6:
        wav = wav * (10 ** (target_db / 20) / rms)
    peak, limit = float(np.max(np.abs(wav))), 10 ** (peak_db / 20)
    if peak > limit:
        wav = wav * (limit / peak)
    return wav.astype(np.float32)


def seed_everything(seed: int) -> None:
    import torch
    seed = int(seed) % (2 ** 32)
    random.seed(seed)
    np.random.seed(seed)
    torch.manual_seed(seed)
    if torch.cuda.is_available():
        torch.cuda.manual_seed_all(seed)


class Engine:
    """CustomVoice + identidade (x-vector) + instrução; codificador de locutor do Base; verificador."""

    def __init__(self, models_dir: Path, device: str = "auto", size: str = "1.7B"):
        import torch
        self.torch = torch
        self.root = Path(models_dir)
        if device == "auto":
            device = "cuda:0" if torch.cuda.is_available() else "cpu"
        self.device = device
        self.dtype = torch.bfloat16 if device.startswith("cuda") else torch.float32
        self.size = size
        self.custom_dir = self.root / f"Qwen3-TTS-12Hz-{size}-CustomVoice"
        self.base_dir = self.root / f"Qwen3-TTS-12Hz-{size}-Base"
        self.design_dir = self.root / DESIGN_MODEL
        self.lock = threading.Lock()
        self._custom = None
        self._spk = None
        self._sv = None

    # ---------------- modelos ----------------

    def info(self) -> dict:
        torch = self.torch
        gpu = None
        if self.device.startswith("cuda"):
            free, total = torch.cuda.mem_get_info()
            gpu = {"name": torch.cuda.get_device_name(0), "free_mb": free // 2 ** 20, "total_mb": total // 2 ** 20}
        return {"device": self.device, "gpu": gpu, "engine": "custom_voice+identity",
                "models": {"custom": (self.custom_dir / "config.json").exists(),
                           "base_speaker_encoder": (self.base_dir / "model.safetensors").exists()},
                # (opcional: só para criar a voz de um engenheiro novo pela descrição)
                "design": self.can_design(),
                "loaded": [n for n, m in (("custom", self._custom), ("speaker_encoder", self._spk), ("sv", self._sv)) if m]}

    def custom(self):
        if self._custom is None:
            if not (self.custom_dir / "config.json").exists():
                raise UserError(f"Modelo não encontrado: {self.custom_dir}")
            from qwen_tts import Qwen3TTSModel
            t0 = time.time()
            self._custom = Qwen3TTSModel.from_pretrained(str(self.custom_dir), device_map=self.device,
                                                         dtype=self.dtype, attn_implementation="sdpa")
            print(f"CustomVoice carregado em {time.time() - t0:.0f} s", flush=True)
        return self._custom

    def speaker_encoder(self):
        """Só o codificador de locutor do Base (não carrega o modelo inteiro)."""
        if self._spk is None:
            from safetensors import safe_open
            from qwen_tts.core.models.configuration_qwen3_tts import Qwen3TTSConfig
            from qwen_tts.core.models.modeling_qwen3_tts import Qwen3TTSSpeakerEncoder
            cfg = Qwen3TTSConfig.from_pretrained(str(self.base_dir))
            enc = Qwen3TTSSpeakerEncoder(cfg.speaker_encoder_config)
            state = {}
            with safe_open(str(self.base_dir / "model.safetensors"), framework="pt") as f:
                for key in f.keys():
                    if key.startswith("speaker_encoder."):
                        state[key[len("speaker_encoder."):]] = f.get_tensor(key)
            missing, unexpected = enc.load_state_dict(state, strict=False)
            if missing:
                raise UserError(f"Codificador de locutor incompleto: faltam {missing[:4]}")
            self._spk = enc.to(self.device).to(self.dtype).eval()
        return self._spk

    def sv(self):
        """O verificador: ECAPA (speechbrain), o que melhor separa pessoas diferentes nas medidas;
        sem o speechbrain instalado, o WavLM-SV (só transformers), com limiar próprio."""
        if self._sv is None:
            try:
                from speechbrain.inference.speaker import EncoderClassifier
                from speechbrain.utils.fetching import LocalStrategy
                save = Path(os.environ.get("HF_HOME") or Path.home() / ".cache" / "huggingface") / "speedoru-ecapa"
                model = EncoderClassifier.from_hparams(source=ECAPA_MODEL, savedir=str(save),
                                                       run_opts={"device": self.device},
                                                       local_strategy=LocalStrategy.COPY)
                self._sv = ("ecapa", None, model)
            except ImportError:
                from transformers import AutoFeatureExtractor, WavLMForXVector
                fe = AutoFeatureExtractor.from_pretrained(SV_MODEL)
                model = WavLMForXVector.from_pretrained(SV_MODEL).to(self.device).eval()
                self._sv = ("wavlm", fe, model)
                print("⚠ speechbrain não instalado: o verificador de timbre é o WavLM-SV "
                      "(pip install speechbrain para usar o ECAPA)", flush=True)
        return self._sv

    def can_design(self) -> bool:
        return (self.design_dir / "config.json").exists() and (self.design_dir / "model.safetensors").exists()

    def design(self, text: str, instruct: str, language: str, seed: int,
               sampling: str = "equilibrado") -> tuple[np.ndarray, int, dict]:
        """A referência de uma voz nova: a frase `text` dita pela voz descrita em `instruct`
        (VoiceDesign). Os modelos carregados saem da GPU e o desenho roda num processo à parte, que
        carrega o VoiceDesign, gera e sai — assim a memória volta inteira e não há troca de modelo
        dentro do mesmo processo. Devolve (áudio, taxa, {seed, tries, hit_limit})."""
        import subprocess
        import tempfile
        import soundfile as sf
        if not self.can_design():
            raise UserError(f"Este servidor não tem o modelo de criar voz por descrição: {self.design_dir}")
        if language not in LANGUAGES:
            raise UserError(f"Idioma inválido: {language}")
        if sampling not in SAMPLING:
            raise UserError(f"Amostragem inválida: {sampling}")
        text = re.sub(r"\s+", " ", text).strip()
        self.unload()
        with tempfile.TemporaryDirectory(prefix="speedoru-voz-") as tmp:
            request, out = Path(tmp) / "pedido.json", Path(tmp) / "voz.wav"
            request.write_text(json.dumps({"text": text, "instruct": instruct, "language": language,
                                           "seed": int(seed), "sampling": sampling}, ensure_ascii=False),
                               encoding="utf-8")
            cmd = [sys.executable, "-X", "utf8", str(Path(__file__).resolve()), "--modelos", str(self.root),
                   "--dispositivo", self.device, "--desenhar", str(request), str(out)]
            try:
                proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace",
                                      timeout=DESIGN_TIMEOUT)
            except subprocess.TimeoutExpired as exc:
                raise UserError(f"A criação da voz passou de {DESIGN_TIMEOUT} s e foi interrompida.") from exc
            result = next((ln[len("RESULTADO "):] for ln in reversed(proc.stdout.splitlines())
                           if ln.startswith("RESULTADO ")), None)
            if proc.returncode != 0 or result is None or not out.exists():
                tail = " | ".join((proc.stderr or proc.stdout or "").strip().splitlines()[-3:])
                print(f"desenho de voz falhou (código {proc.returncode}): {tail}", flush=True)
                raise UserError(f"A criação da voz falhou (código {proc.returncode}): {tail[:300]}")
            wav, sr = sf.read(str(out), dtype="float32", always_2d=True)
        return wav.mean(axis=1).astype(np.float32), int(sr), json.loads(result)

    def unload(self) -> list[str]:
        gone = [n for n, m in (("custom", self._custom), ("speaker_encoder", self._spk), ("sv", self._sv)) if m]
        self._custom = self._spk = self._sv = None
        import gc
        gc.collect()
        if self.device.startswith("cuda"):
            self.torch.cuda.empty_cache()
        return gone

    # ---------------- identidade e verificação ----------------

    def identity(self, wav: np.ndarray, sr: int) -> np.ndarray:
        """x-vector (float32[2048]) de um áudio de referência — o timbre do personagem."""
        from qwen_tts.core.models.modeling_qwen3_tts import mel_spectrogram
        torch = self.torch
        wav = resample(wav, sr, SAMPLE_RATE)
        with torch.inference_mode():
            mels = mel_spectrogram(torch.from_numpy(wav).unsqueeze(0), n_fft=1024, num_mels=128,
                                   sampling_rate=SAMPLE_RATE, hop_size=256, win_size=1024, fmin=0,
                                   fmax=12000).transpose(1, 2)
            vec = self.speaker_encoder()(mels.to(self.device).to(self.dtype))[0]
        return vec.float().cpu().numpy().astype(np.float32)

    def embed(self, wavs: list[tuple[np.ndarray, int]]) -> tuple[str, list[list[float]]]:
        """(verificador, embeddings de locutor normalizados, um por áudio). O verificador é
        independente do codificador que gera a voz: medir com o mesmo vetor que condiciona a
        geração daria nota alta para qualquer coisa (medido: 0,93 entre Kaede e Genzo)."""
        torch = self.torch
        judge, fe, model = self.sv()
        out = []
        for wav, sr in wavs:
            x = torch.from_numpy(resample(wav, sr, 16000))
            with torch.inference_mode():
                if judge == "ecapa":
                    emb = model.encode_batch(x.unsqueeze(0).to(self.device))[0, 0]
                else:
                    inputs = fe(x.numpy(), sampling_rate=16000, return_tensors="pt")
                    emb = model(**{k: v.to(self.device) for k, v in inputs.items()}).embeddings[0]
            emb = torch.nn.functional.normalize(emb.float(), dim=-1)
            out.append([round(float(v), 6) for v in emb.cpu().numpy()])
        return judge, out

    # ---------------- síntese ----------------

    def synth(self, text: str, language: str, xvector: np.ndarray | None, instruct: str = "",
              seed: int = 42, sampling: str = "equilibrado", speaker: str = "",
              icl: tuple[np.ndarray, int, str] | None = None, retry: bool = True) -> tuple[np.ndarray, int, int]:
        """(áudio 24 kHz, seed usada, tentativas). Com `xvector`, fala com o timbre da identidade;
        sem ele, com o `speaker` pré-definido. `icl` = (áudio, taxa, transcrição) de uma referência
        dada também como exemplo falado (experimental: puxa a prosódia para a da referência).
        Com retry=False (seed escolhido à mão), gera uma vez só, exatamente com `seed`, mesmo que a
        fala não termine (quem chamou vê hit_limit e decide)."""
        torch = self.torch
        if language not in LANGUAGES:
            raise UserError(f"Idioma inválido: {language}")
        if sampling not in SAMPLING:
            raise UserError(f"Amostragem inválida: {sampling}")
        text = re.sub(r"\s+", " ", text).strip()
        if not text:
            raise UserError("Texto vazio.")
        m = self.custom()
        input_ids = m._tokenize_texts([m._build_assistant_text(text)])
        instruct_ids = [m._tokenize_texts([m._build_instruct_text(instruct)])[0] if instruct.strip() else None]
        vcp, speakers, ref_ids, ref_code = None, None, None, None
        if xvector is not None:
            vec = torch.from_numpy(np.asarray(xvector, dtype=np.float32)).to(self.device).to(self.dtype)
            vcp = {"ref_code": [None], "ref_spk_embedding": [vec], "x_vector_only_mode": [True], "icl_mode": [False]}
            if icl is not None:
                rw, rsr, rtext = icl
                ref_code = m.model.speech_tokenizer.encode([resample(rw, rsr, SAMPLE_RATE)], sr=SAMPLE_RATE).audio_codes[0]
                vcp = {"ref_code": [ref_code], "ref_spk_embedding": [vec], "x_vector_only_mode": [False],
                       "icl_mode": [True]}
                ref_ids = [m._tokenize_texts([m._build_ref_text(rtext)])[0]]
        else:
            if not speaker:
                raise UserError("Informe a identidade (xvector) ou um speaker.")
            speakers = [speaker]
        max_new = max_tokens_for(text)
        kwargs = m._merge_generate_kwargs(**SAMPLING[sampling], max_new_tokens=max_new)
        for attempt in range(3 if retry else 1):
            used = int(seed) + 1000 * attempt
            seed_everything(used)
            with torch.inference_mode():
                codes, _ = m.model.generate(input_ids=input_ids, instruct_ids=instruct_ids, voice_clone_prompt=vcp,
                                            ref_ids=ref_ids, languages=[language], speakers=speakers,
                                            non_streaming_mode=ref_code is None, **kwargs)
                c = codes[0]
                if ref_code is not None:          # decodifica com a referência na frente e corta
                    c = torch.cat([ref_code.to(c.device), c], dim=0)
                wavs, sr = m.model.speech_tokenizer.decode([{"audio_codes": c}])
            wav = np.asarray(wavs[0], dtype=np.float32)
            if self.device.startswith("cuda"):
                torch.cuda.empty_cache()
            if ref_code is not None:
                wav = wav[int(ref_code.shape[0] / max(c.shape[0], 1) * wav.shape[0]):]
            if len(wav) / sr < 0.97 * max_new / TOKENS_PER_SECOND:    # terminou antes do limite
                break
        self.last_hit_limit = len(wav) / sr >= 0.97 * max_new / TOKENS_PER_SECOND
        return wav, int(sr), attempt + 1

    def synth_batch(self, items: list[dict], seed: int = 42, sampling: str = "equilibrado") -> list[dict]:
        """Várias falas numa geração só (a GPU fica ociosa gerando uma por vez: o passo a passo é
        limitado pela CPU). Cada item: {text, language, xvector, instruct}. Devolve, por item,
        {wav, sr, hit_limit}: hit_limit = a fala não terminou (loop) e deve ser refeita sozinha."""
        torch = self.torch
        if sampling not in SAMPLING:
            raise UserError(f"Amostragem inválida: {sampling}")
        m = self.custom()
        texts = [re.sub(r"\s+", " ", it["text"]).strip() for it in items]
        if not all(texts):
            raise UserError("Texto vazio.")
        for it in items:
            if it.get("language") not in LANGUAGES:
                raise UserError(f"Idioma inválido: {it.get('language')}")
        input_ids = m._tokenize_texts([m._build_assistant_text(t) for t in texts])
        instruct_ids = [m._tokenize_texts([m._build_instruct_text(it["instruct"])])[0]
                        if (it.get("instruct") or "").strip() else None for it in items]
        vecs = [torch.from_numpy(np.asarray(it["xvector"], dtype=np.float32)).to(self.device).to(self.dtype)
                for it in items]
        vcp = {"ref_code": [None] * len(items), "ref_spk_embedding": vecs,
               "x_vector_only_mode": [True] * len(items), "icl_mode": [False] * len(items)}
        limits = [max_tokens_for(t) for t in texts]
        kwargs = m._merge_generate_kwargs(**SAMPLING[sampling], max_new_tokens=max(limits))
        seed_everything(int(seed))
        with torch.inference_mode():
            codes, _ = m.model.generate(input_ids=input_ids, instruct_ids=instruct_ids, voice_clone_prompt=vcp,
                                        languages=[it["language"] for it in items], non_streaming_mode=True,
                                        **kwargs)
            # uma por vez: decodificar o lote inteiro de uma vez é o pico de memória da GPU
            wavs = []
            for c in codes:
                w, sr = m.model.speech_tokenizer.decode([{"audio_codes": c}])
                wavs.append(w[0])
        if self.device.startswith("cuda"):
            torch.cuda.empty_cache()        # devolve a memória que sobrou (a GPU é dividida com outros programas)
        out = []
        for c, w, lim in zip(codes, wavs, limits):
            out.append({"wav": np.asarray(w, dtype=np.float32), "sr": int(sr),
                        "hit_limit": int(c.shape[0]) >= int(0.97 * lim)})
        return out


# ─────────────────────────────────────────────────────────────── HTTP
#
# Pode ser usado de outra máquina (o estúdio no desktop, este servidor no laptop): o protocolo é
# autossuficiente — o cliente manda texto, instrução, idioma, seed, a identidade (o vetor, 8 KB) e,
# uma vez, o áudio de referência para a conferência do timbre (/reference → um id por hash, que fica
# em memória); recebe o áudio já aparado e normalizado, o timbre e o silêncio nas pontas. Não há
# rota que leia ou grave arquivo: o servidor só sintetiza e mede. Sem autenticação, então: escuta
# em 127.0.0.1 por padrão (--host 0.0.0.0 só numa rede local, com o firewall limitado à sub-rede),
# recusa pedido de navegador (cabeçalho Origin) e recusa pedido grande demais.

def design_job(models_dir: Path, device: str, request: Path, out: Path) -> int:
    """(processo à parte, chamado por Engine.design) Carrega o VoiceDesign, fala a frase com a voz
    descrita, grava o .wav e imprime "RESULTADO {json}". Geração que não termina (bate no limite de
    tokens) é refeita com seed + 1000, até 3 vezes, como nas falas."""
    import soundfile as sf
    import torch
    from qwen_tts import Qwen3TTSModel
    req = json.loads(request.read_text(encoding="utf-8"))
    if device == "auto":
        device = "cuda:0" if torch.cuda.is_available() else "cpu"
    dtype = torch.bfloat16 if device.startswith("cuda") else torch.float32
    t0 = time.time()
    model = Qwen3TTSModel.from_pretrained(str(models_dir / DESIGN_MODEL), device_map=device, dtype=dtype,
                                          attn_implementation="sdpa")
    print(f"VoiceDesign carregado em {time.time() - t0:.0f} s", flush=True)
    text = req["text"]
    max_new = max_tokens_for(text)
    kwargs = dict(SAMPLING[req.get("sampling", "equilibrado")], max_new_tokens=max_new)
    wav, sr, used, hit, attempt = None, SAMPLE_RATE, int(req["seed"]), True, 0
    for attempt in range(3):
        used = int(req["seed"]) + 1000 * attempt
        seed_everything(used)
        with torch.inference_mode():
            wavs, sr = model.generate_voice_design(text=text, instruct=req["instruct"], language=req["language"],
                                                   **kwargs)
        wav = np.asarray(wavs[0], dtype=np.float32)
        hit = len(wav) / sr >= 0.97 * max_new / TOKENS_PER_SECOND
        if not hit:
            break
    sf.write(str(out), np.clip(wav, -1.0, 1.0), int(sr), format="WAV", subtype="PCM_16")
    print("RESULTADO " + json.dumps({"seed": used, "tries": attempt + 1, "hit_limit": bool(hit)}), flush=True)
    return 0


ENGINE: Engine | None = None
PROTOCOL = 2
MAX_BODY = 24 * 2 ** 20          # bytes por pedido
MAX_TEXT = 500                   # caracteres por fala
MAX_AUDIO_S = 60.0               # segundos por áudio recebido
MAX_ITEMS = 16                   # falas por lote / áudios por medida
REFS: "dict[str, tuple[np.ndarray, str]]" = {}     # id (sha1 do áudio) → (embedding, verificador)
STARTED = time.time()


def edges(wav: np.ndarray, sr: int) -> tuple[float, float]:
    """Silêncio (s) no começo e no fim: abaixo de −40 dB do trecho mais alto, em janelas de 20 ms."""
    win = max(1, int(0.02 * sr))
    n = len(wav) // win
    if n < 2:
        return 0.0, 0.0
    level = 20 * np.log10(np.maximum(np.sqrt((wav[:n * win].reshape(n, win) ** 2).mean(axis=1)), 1e-9))
    loud = np.nonzero(level > level.max() - 40)[0]
    if not len(loud):
        return 0.0, 0.0
    return round(loud[0] * win / sr, 2), round((n - 1 - loud[-1]) * win / sr, 2)


def checked_wav(data: str) -> tuple[np.ndarray, int]:
    wav, sr = decode_wav(data)
    if len(wav) / max(sr, 1) > MAX_AUDIO_S:
        raise UserError(f"Áudio longo demais (máximo {MAX_AUDIO_S:.0f} s).")
    return wav, sr


def checked_text(text) -> str:
    if not isinstance(text, str) or not text.strip():
        raise UserError("Texto vazio.")
    if len(text) > MAX_TEXT:
        raise UserError(f"Texto longo demais (máximo {MAX_TEXT} caracteres).")
    return text


def xvector_of(value) -> np.ndarray:
    try:
        vec = np.frombuffer(base64.b64decode(value), dtype=np.float32)
    except (ValueError, TypeError) as exc:
        raise UserError("Identidade (xvector) inválida.") from exc
    if vec.size != 2048 or not np.all(np.isfinite(vec)):
        raise UserError("Identidade (xvector) inválida: esperava 2048 números.")
    return vec


def remember_reference(audio: str) -> tuple[str, str]:
    raw = audio.split(",", 1)[1] if audio.startswith("data:") else audio
    rid = hashlib.sha1(raw.encode("ascii")).hexdigest()[:16]
    if rid not in REFS:
        judge, (emb,) = ENGINE.embed([checked_wav(audio)])
        while len(REFS) >= 64:
            REFS.pop(next(iter(REFS)))
        REFS[rid] = (np.asarray(emb, dtype=np.float64), judge)
    return rid, REFS[rid][1]


def scores_for(rid: str | None, wavs: list[tuple[np.ndarray, int]]) -> tuple[list[float] | None, str | None]:
    """Similaridade de cada áudio com a referência `rid` (cosseno dos embeddings normalizados)."""
    if not rid:
        return None, None
    if rid not in REFS:
        raise KeyError(rid)
    ref, judge = REFS[rid]
    _, embs = ENGINE.embed(wavs)
    return [round(float(np.dot(np.asarray(e), ref)), 4) for e in embs], judge


class Handler(BaseHTTPRequestHandler):
    server_version = "SpeedoruVoz/2"

    def log_message(self, fmt, *args):
        pass

    def _send(self, status: int, body: dict) -> None:
        raw = json.dumps(body, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(raw)

    def _refuse_browser(self) -> bool:
        # página de navegador (qualquer site aberto na rede) não usa este servidor: só o estúdio e o
        # build_engineer, que não mandam Origin
        if self.headers.get("Origin"):
            self._send(403, {"error": "pedido de navegador recusado"})
            return True
        return False

    def _body(self) -> dict:
        n = int(self.headers.get("Content-Length") or 0)
        if n > MAX_BODY:
            raise UserError(f"Pedido grande demais ({n // 2 ** 20} MB; máximo {MAX_BODY // 2 ** 20} MB).")
        body = json.loads(self.rfile.read(n).decode("utf-8")) if n else {}
        if not isinstance(body, dict):
            raise UserError("Corpo do pedido inválido.")
        return body

    def do_GET(self):
        if self._refuse_browser():
            return
        if self.path.rstrip("/") == "/health":
            return self._send(200, {**ENGINE.info(), "protocol": PROTOCOL, "busy": ENGINE.lock.locked(),
                                    "uptime_s": round(time.time() - STARTED),
                                    "features": ["tts", "tts_batch", "reference", "timbre", "edges", "embed"]
                                                + (["design"] if ENGINE.can_design() else [])})
        self._send(404, {"error": "rota desconhecida"})

    def _synth_result(self, wav: np.ndarray, sr: int) -> tuple[dict, np.ndarray]:
        wav = normalize_rms(trim_silence(wav, sr))
        lead, tail = edges(wav, sr)
        return {"audio": encode_wav(wav, sr), "duration": round(len(wav) / sr, 2), "lead_s": lead,
                "tail_s": tail}, wav

    def do_POST(self):
        if self._refuse_browser():
            return
        try:
            body = self._body()
            route = self.path.rstrip("/")
            with ENGINE.lock:
                if route == "/identity":
                    wav, sr = checked_wav(body["audio"])
                    vec = ENGINE.identity(wav, sr)
                    return self._send(200, {"xvector": base64.b64encode(vec.tobytes()).decode("ascii"),
                                            "dim": int(vec.size), "duration": round(len(wav) / sr, 2)})
                if route == "/reference":
                    rid, judge = remember_reference(body["audio"])
                    return self._send(200, {"reference_id": rid, "judge": judge})
                if route == "/tts":
                    xvec = xvector_of(body["xvector"]) if body.get("xvector") else None
                    t0 = time.time()
                    seed = int(body.get("seed", 42))
                    if not 0 <= seed < 2 ** 32:
                        raise UserError("Seed fora do intervalo (0 a 4294967295).")
                    wav, sr, tries = ENGINE.synth(checked_text(body.get("text")), body.get("language", "Auto"), xvec,
                                                  str(body.get("instruct", ""))[:MAX_TEXT], seed,
                                                  body.get("sampling", "equilibrado"), body.get("speaker", ""),
                                                  retry=body.get("retry", True) is not False)
                    out, wav = self._synth_result(wav, sr)
                    out["hit_limit"] = bool(getattr(ENGINE, "last_hit_limit", False))
                    scores, judge = scores_for(body.get("reference_id"), [(wav, sr)])
                    if scores:
                        out.update(timbre=scores[0], judge=judge)
                    # o seed que gerou de fato (com retry, uma fala em loop é refeita com seed + 1000)
                    return self._send(200, {**out, "seed": seed + 1000 * (tries - 1), "tries": tries,
                                            "seconds": round(time.time() - t0, 1)})
                if route == "/tts_batch":
                    t0 = time.time()
                    raw_items = body.get("items") or []
                    if not raw_items or len(raw_items) > MAX_ITEMS:
                        raise UserError(f"De 1 a {MAX_ITEMS} falas por lote.")
                    items = [{"text": checked_text(it.get("text")), "language": it.get("language", "Auto"),
                              "instruct": str(it.get("instruct", ""))[:MAX_TEXT], "xvector": xvector_of(it["xvector"])}
                             for it in raw_items]
                    res = ENGINE.synth_batch(items, int(body.get("seed", 42)), body.get("sampling", "equilibrado"))
                    results, wavs = [], []
                    for r in res:
                        out, wav = self._synth_result(r["wav"], r["sr"])
                        results.append({**out, "hit_limit": r["hit_limit"]})
                        wavs.append((wav, r["sr"]))
                    scores, judge = scores_for(body.get("reference_id"), wavs)
                    if scores:
                        for out, s in zip(results, scores):
                            out.update(timbre=s, judge=judge)
                    return self._send(200, {"results": results, "seed": int(body.get("seed", 42)),
                                            "seconds": round(time.time() - t0, 1)})
                if route == "/embed":
                    audios = body.get("audios") or []
                    if len(audios) > 2 * MAX_ITEMS:
                        raise UserError(f"No máximo {2 * MAX_ITEMS} áudios por medida.")
                    wavs = [checked_wav(a) for a in audios]
                    judge, embs = ENGINE.embed(wavs)
                    out = {"judge": judge, "model": ECAPA_MODEL if judge == "ecapa" else SV_MODEL, "embeddings": embs}
                    if body.get("reference_id"):
                        out["scores"], _ = scores_for(body["reference_id"], wavs)
                    return self._send(200, out)
                if route == "/design":
                    t0 = time.time()
                    seed = int(body.get("seed", 42))
                    if not 0 <= seed < 2 ** 32:
                        raise UserError("Seed fora do intervalo (0 a 4294967295).")
                    instruct = str(body.get("instruct", "")).strip()
                    if not instruct:
                        raise UserError("Descreva a voz (idade, gênero, timbre, ritmo…).")
                    wav, sr, made = ENGINE.design(checked_text(body.get("text")), instruct[:2 * MAX_TEXT],
                                                  body.get("language", "Auto"), seed,
                                                  body.get("sampling", "equilibrado"))
                    wav = normalize_rms(trim_silence(wav, sr))
                    duration = len(wav) / sr
                    warning = None
                    if made.get("hit_limit"):
                        warning = "a geração não terminou (bateu no limite): tente outra seed"
                    elif duration < 3:
                        warning = f"referência de {duration:.1f} s é curta demais (o ideal é 5–15 s)"
                    elif duration > 25:
                        warning = f"referência de {duration:.1f} s é longa demais (o ideal é 5–15 s)"
                    return self._send(200, {"reference_audio": encode_wav(wav, sr), "duration": round(duration, 2),
                                            **made, "warning": warning, "seconds": round(time.time() - t0, 1)})
                if route == "/unload":
                    return self._send(200, {"unloaded": ENGINE.unload()})
            self._send(404, {"error": "rota desconhecida"})
        except KeyError as exc:
            if exc.args and isinstance(exc.args[0], str) and len(exc.args[0]) == 16:
                return self._send(409, {"error": "referência desconhecida (o servidor reiniciou?): mande de novo",
                                        "reference_unknown": True})
            self._send(400, {"error": f"campo faltando: {exc}"})
        except (UserError, ValueError) as exc:
            self._send(400, {"error": str(exc)})
        except Exception as exc:          # noqa: BLE001 — a resposta leva o erro para quem chamou
            traceback.print_exc()
            self._send(500, {"error": f"{type(exc).__name__}: {exc}"})


class Server(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = False          # no Windows, isso deixaria dois servidores na mesma porta


def main() -> int:
    global ENGINE
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    ap = argparse.ArgumentParser(description="Servidor de voz dos engenheiros (Qwen3-TTS, voz única com emoção).")
    ap.add_argument("--modelos", default=os.environ.get("SPEEDORU_QWEN3_TTS") or r"D:\modelos\qwen3-tts",
                    help="pasta com Qwen3-TTS-12Hz-1.7B-CustomVoice e Qwen3-TTS-12Hz-1.7B-Base")
    ap.add_argument("--porta", type=int, default=8766)
    ap.add_argument("--host", default="127.0.0.1",
                    help="onde escutar (padrão 127.0.0.1, só esta máquina; 0.0.0.0 = a rede local também)")
    ap.add_argument("--cache", default="", help="pasta do cache do Hugging Face (o verificador de timbre)")
    ap.add_argument("--dispositivo", default="auto")
    ap.add_argument("--desenhar", nargs=2, metavar=("PEDIDO.json", "SAIDA.wav"), help=argparse.SUPPRESS)
    args = ap.parse_args()
    if args.desenhar:           # (o processo à parte que o próprio servidor chama em /design)
        return design_job(Path(args.modelos), args.dispositivo, Path(args.desenhar[0]), Path(args.desenhar[1]))
    if args.cache:
        os.environ["HF_HOME"] = args.cache
    ENGINE = Engine(Path(args.modelos), args.dispositivo)
    info = ENGINE.info()
    if not all(info["models"].values()):
        print(f"⚠ Modelos faltando em {args.modelos}: {info['models']}", flush=True)
    try:
        srv = Server((args.host, args.porta), Handler)
    except OSError as exc:
        print(f"Não consegui abrir {args.host}:{args.porta}: {exc} (o servidor já está ligado?)", flush=True)
        return 1
    print(f"Servidor de voz em http://{args.host}:{args.porta} ({info['device']}"
          + (f", {info['gpu']['name']}" if info.get("gpu") else "") + ")", flush=True)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
