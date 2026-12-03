"""Gera os sons do pit stop (WAV mono 16 bits, 44,1 kHz) em assets/audio/car/.

    python tools/generate_pit_sounds.py

Tudo é sintetizado (não há gravações):
  * wheel_gun.wav — parafusadeira pneumática de F1 soltando ou apertando a porca da roda (0,3 s):
    um silvo agudo que dispara de ~900 Hz a ~2,7 kHz, rasgado pelas marteladas do impacto (66 por
    segundo), cortando de uma vez com o ar escapando.
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "car")
RNG = np.random.default_rng(20261202)


def save(name, x, peak=0.89):
    x = np.asarray(x, dtype=np.float64)
    x = x - x.mean()
    x *= peak / max(np.abs(x).max(), 1e-9)
    data = (np.clip(x, -1.0, 1.0) * 32767).astype("<i2")
    path = os.path.join(OUT, name)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(os.path.relpath(path), "%.2f s" % (len(data) / SR))


def bandpass_noise(n, low, high):
    """Ruído branco filtrado entre duas frequências (no domínio da frequência)."""
    spec = np.fft.rfft(RNG.standard_normal(n))
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    spec[(freqs < low) | (freqs > high)] = 0.0
    return np.fft.irfft(spec, n)


def wheel_gun(duration=0.30, hits_per_second=66.0):
    """Parafusadeira de F1: o motor de ar dispara para um giro altíssimo em poucos centésimos (um
    silvo agudo que sobe), as marteladas do impacto vêm tão rápidas que viram um zumbido rasgado,
    e tudo corta de uma vez, com o ar escapando."""
    n = int(duration * SR)
    t = np.arange(n) / SR
    # Silvo do motor de ar: sobe de ~900 Hz para ~2,7 kHz em 0,05 s
    spin = 900.0 + 1800.0 * (1.0 - np.exp(-t / 0.028))
    phase = 2 * np.pi * np.cumsum(spin) / SR
    whine = sum(np.sin(k * phase) / k ** 0.8 for k in range(1, 6))
    # As marteladas recortam o silvo (zumbido rasgado)
    rasp = 0.45 + 0.55 * (np.sin(2 * np.pi * hits_per_second * t) > -0.2)
    air = bandpass_noise(n, 3000.0, 12000.0)
    hits = np.zeros(n)
    period = 1.0 / hits_per_second
    start = 0.02
    while start < duration - 0.03:
        i = int(start * SR)
        length = min(int(0.012 * SR), n - i)
        tt = np.arange(length) / SR
        ring = (np.sin(2 * np.pi * 3400.0 * tt) + 0.8 * np.sin(2 * np.pi * 5200.0 * tt)
                + 0.6 * np.sin(2 * np.pi * 7100.0 * tt)) * np.exp(-tt / 0.003)
        click = RNG.standard_normal(length) * np.exp(-tt / 0.0008)
        hits[i:i + length] += (ring + 1.2 * click) * RNG.uniform(0.8, 1.0)
        start += period * RNG.uniform(0.96, 1.04)
    env = np.minimum(1.0, t / 0.004) * np.minimum(1.0, (duration - t) / 0.02)
    tail = bandpass_noise(n, 4000.0, 13000.0) * np.clip((t - (duration - 0.07)) / 0.03, 0.0, 1.0)
    return (0.55 * whine * rasp + 0.30 * air + 0.85 * hits + 0.4 * tail) * env


def main():
    os.makedirs(OUT, exist_ok=True)
    save("wheel_gun.wav", wheel_gun())


if __name__ == "__main__":
    main()
