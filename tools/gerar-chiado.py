#!/usr/bin/env python3
"""Gera o chiado de sintonia contínuo (10 s) em base64.

Síntese a partir das medições do efeito aprovado pelo Bruno e da
referência dele: centroide ~1,4 kHz, ~53% da energia abaixo de
1 kHz, ~17% entre 2,5-5,5 kHz e ~23% abaixo de 300 Hz (murmúrio
grave de estação passando). Tudo é periódico no período do arquivo
(envelopes com ciclos inteiros, moldagem espectral circular), então
o loop emenda sem clique nem repetição perceptível no arrasto.

Uso: python3 tools/gerar-chiado.py
Saída: lib/services/tuning_noise_data.dart
"""

import base64
import io
import struct
import wave
from pathlib import Path

import numpy as np

SR = 16000
DUR = 10.0
N = int(SR * DUR)
rng = np.random.default_rng(20261228)
t = np.arange(N) / SR
freqs = np.fft.rfftfreq(N, 1 / SR)


def shaped_noise(anchors):
    """Ruído branco moldado por âncoras (Hz, dB), circular."""
    pts_f = np.array([a[0] for a in anchors], dtype=float)
    pts_db = np.array([a[1] for a in anchors], dtype=float)
    gain_db = np.interp(
        np.log2(np.maximum(freqs, 20.0)),
        np.log2(np.maximum(pts_f, 20.0)),
        pts_db,
    )
    spectrum = np.fft.rfft(rng.standard_normal(N))
    return np.fft.irfft(spectrum * 10 ** (gain_db / 20), N)


def periodic_envelope(cycles, depth):
    """Envelope suave e irregular, periódico em DUR."""
    env = np.zeros(N)
    for k in range(1, cycles + 1):
        amp = rng.uniform(0.4, 1.0) / k
        env += amp * np.sin(2 * np.pi * k * t / DUR + rng.uniform(0, 2 * np.pi))
    env /= np.abs(env).max()
    return 1.0 + depth * env


def wrapped_dips(count):
    """Quedinhas breves de nível, com cauda enrolada no loop."""
    env = np.ones(N)
    for _ in range(count):
        pos = rng.uniform(0, DUR)
        width = rng.uniform(0.05, 0.16)
        depth = rng.uniform(0.25, 0.5)
        dist = np.abs(t - pos)
        dist = np.minimum(dist, DUR - dist)
        env -= depth * np.exp(-0.5 * (dist / width) ** 2)
    return np.maximum(env, 0.35)


# Hiss principal: espectro largo, claro, sem nada acima de ~6,5 kHz.
hiss = shaped_noise(
    [
        (40, -22), (90, -13), (160, -7), (300, -7), (600, -8),
        (1000, -8), (1800, -9), (2500, -13), (3500, -14),
        (4600, -13), (5500, -19), (6500, -36), (8000, -70),
    ]
)
hiss /= np.sqrt((hiss**2).mean())
hiss *= periodic_envelope(cycles=9, depth=0.28) * wrapped_dips(14)

# Murmúrio grave de estação passando por baixo, inchando e sumindo.
murmur = shaped_noise(
    [(40, -30), (80, -4), (150, 0), (300, -3), (550, -10),
     (800, -24), (1200, -48), (8000, -80)]
)
murmur /= np.sqrt((murmur**2).mean())
swell = np.exp(periodic_envelope(cycles=5, depth=0.85) - 1.0)
murmur *= 0.34 * swell

# Apito heteródino fino ao fundo, varrendo e tremulando.
# 3900 Hz * 10 s = ciclos inteiros: a fase emenda no loop.
phase = 2 * np.pi * 3900 * t - (700 * DUR / 3) * (
    np.cos(2 * np.pi * 3 * t / DUR + 0.7) - np.cos(0.7)
)
whistle = np.sin(phase) * periodic_envelope(cycles=7, depth=0.45)

x = hiss + murmur + 0.10 * whistle

# Estalinhos discretos, com a cauda enrolada para não cortar no loop.
for _ in range(90):
    pos = int(rng.uniform(0, N))
    length = int(rng.uniform(0.002, 0.007) * SR)
    burst = rng.standard_normal(length) * np.exp(-np.arange(length) / (length / 3))
    burst = np.diff(np.concatenate([[0.0], burst]))
    amp = rng.uniform(0.10, 0.30)
    idx = (pos + np.arange(length)) % N
    x[idx] += amp * burst / (np.abs(burst).max() + 1e-9)

# Saturação leve: aspereza sem clipar feio.
x = np.tanh(0.4 * x) / np.tanh(0.4)
# RMS -15 dBFS: 5 dB acima do efeito aprovado, para o chiado não
# sumir atrás da cauda da música nas estações mais altas.
x *= 0.178 / np.sqrt((x**2).mean())
if np.abs(x).max() > 0.75:
    x *= 0.75 / np.abs(x).max()

pcm = np.clip(np.round(x * 32767), -32768, 32767).astype("<i2")
buf = io.BytesIO()
with wave.open(buf, "wb") as wav:
    wav.setnchannels(1)
    wav.setsampwidth(2)
    wav.setframerate(SR)
    wav.writeframes(pcm.tobytes())
encoded = base64.b64encode(buf.getvalue()).decode()
chunks = [encoded[i : i + 76] for i in range(0, len(encoded), 76)]

out = Path(__file__).resolve().parent.parent / "lib/services/tuning_noise_data.dart"
lines = [
    "// Chiado de sintonia contínuo (10 s), sintetizado a partir das",
    "// medições do efeito aprovado pelo Bruno: mesmo caráter, sem",
    "// loop perceptível no arrasto e emenda sem clique. WAV mono",
    "// 16 kHz em base64: o conector do GitHub só sobe texto, então",
    "// o áudio viaja dentro do código. Gerado por",
    "// tools/gerar-chiado.py; não editar na mão.",
    "",
    "/// Duração do chiado contínuo.",
    f"const Duration kTuningNoiseDuration = Duration(seconds: {int(DUR)});",
    "",
    "const String kTuningNoiseWavBase64 =",
]
lines += [f"    '{chunk}'" for chunk in chunks[:-1]]
lines.append(f"    '{chunks[-1]}';")
out.write_text("\n".join(lines) + "\n")

# Conferência espectral do que foi gerado.
power = np.abs(np.fft.rfft(x * np.hanning(N))) ** 2
total = power.sum()
band = lambda a, b: 100 * power[(freqs >= a) & (freqs < b)].sum() / total
print(f"arquivo: {out} ({len(encoded)} chars base64)")
print(f"pico {np.abs(x).max():.3f}  rms {20*np.log10(np.sqrt((x**2).mean())):.1f} dBFS")
print(f"centroide {(freqs*power).sum()/total:.0f} Hz  <300Hz {band(0,300):.1f}%  "
      f"<1kHz {band(0,1000):.1f}%  2,5-5,5kHz {band(2500,5500):.1f}%  "
      f">5,5kHz {band(5500,8000):.1f}%")
print(f"salto na emenda: {abs(x[0]-x[-1]):.4f} "
      f"(passo típico {np.median(np.abs(np.diff(x))):.4f})")
