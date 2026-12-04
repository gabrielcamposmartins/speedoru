"""Gera os alertas sonoros do HUD (WAV mono 16 bits, 44,1 kHz) em assets/audio/ui/.

    python tools/generate_alert_sounds.py

Tudo é sintetizado (não há gravações). São avisos curtos e discretos, para tocar baixo por cima
do motor (scripts/ui/hud_alerts.gd):
  * fastest_lap.wav — volta mais rápida da corrida: quatro sininhos subindo (mi maior), com cauda.
  * drs_ready.wav — dá para abrir o DRS: bipe duplo agudo e seco, como o do rádio dos carros.
  * battery_full.wav — bateria cheia: três tons subindo depressa, o último fica soando.
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "ui")


def save(name, x, peak):
    x = np.asarray(x, dtype=np.float64)
    x = x - x.mean()
    x *= peak / max(np.abs(x).max(), 1e-9)
    # Entrada e saída sem estalo (2 ms)
    edge = int(0.002 * SR)
    x[:edge] *= np.linspace(0.0, 1.0, edge)
    x[-edge:] *= np.linspace(1.0, 0.0, edge)
    data = (np.clip(x, -1.0, 1.0) * 32767).astype("<i2")
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(os.path.relpath(path), "%.2f s" % (len(data) / SR))


def bell(freq, duration, decay, bright=0.35):
    """Sininho: a fundamental, a oitava e um parcial desafinado (2,76×), cada um sumindo mais
    depressa que o anterior."""
    t = np.arange(int(duration * SR)) / SR
    x = np.sin(2 * np.pi * freq * t) * np.exp(-t / decay)
    x += bright * np.sin(2 * np.pi * freq * 2.0 * t) * np.exp(-t / (decay * 0.5))
    x += bright * 0.5 * np.sin(2 * np.pi * freq * 2.76 * t) * np.exp(-t / (decay * 0.25))
    attack = np.minimum(t / 0.004, 1.0)
    return x * attack


def place(total, parts):
    """Soma trechos [(início em s, amostras, ganho)] numa faixa de `total` segundos."""
    out = np.zeros(int(total * SR))
    for start, x, gain in parts:
        i = int(start * SR)
        n = min(len(x), len(out) - i)
        out[i:i + n] += x[:n] * gain
    return out


def fastest_lap():
    # Mi6, Sol#6, Si6, Mi7: arpejo de mi maior, 70 ms entre as notas
    notes = [1318.5, 1661.2, 1975.5, 2637.0]
    parts = [(0.07 * k, bell(f, 0.75, 0.16 + 0.03 * k), 1.0 - 0.1 * k) for k, f in enumerate(notes)]
    # Um brilho bem leve por cima da última nota
    parts.append((0.21, bell(5274.0, 0.4, 0.06, 0.0), 0.12))
    return place(1.0, parts)


def beep(freq, duration):
    t = np.arange(int(duration * SR)) / SR
    env = np.minimum(t / 0.003, 1.0) * np.minimum((duration - t) / 0.008, 1.0)
    # Senoide com um pouco de 2º e 3º harmônicos (bipe de rádio, não de despertador)
    return (np.sin(2 * np.pi * freq * t) + 0.22 * np.sin(4 * np.pi * freq * t) + 0.08 * np.sin(6 * np.pi * freq * t)) * env


def drs_ready():
    # Dois bipes de 45 ms, o segundo uma terça acima
    return place(0.2, [(0.0, beep(1760.0, 0.045), 1.0), (0.085, beep(2217.5, 0.06), 1.0)])


def battery_full():
    # Lá5, Dó#6, Mi6 em 55 ms cada (carga subindo) e o Lá6 final soando
    parts = [(0.055 * k, beep(f, 0.05), 0.7) for k, f in enumerate([880.0, 1108.7, 1318.5])]
    parts.append((0.165, bell(1760.0, 0.45, 0.11, 0.2), 1.0))
    return place(0.62, parts)


if __name__ == "__main__":
    save("fastest_lap.wav", fastest_lap(), 0.6)
    save("drs_ready.wav", drs_ready(), 0.5)
    save("battery_full.wav", battery_full(), 0.5)
