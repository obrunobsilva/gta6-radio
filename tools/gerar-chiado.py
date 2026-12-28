#!/usr/bin/env python3
"""Gera as 3 variantes do chiado de sintonia (síntese própria).

Caráter medido no áudio de referência do Bruno (6,2s de sintonia):
hiss agudo e áspero concentrado em 2,5–5,5 kHz com pico perto de
4,6 kHz, apito heteródino fino nessa região, murmúrio grave de
estação passando por baixo (100–700 Hz, inchando e sumindo) e
estalinhos. As variantes são curtas (0,58–0,74s): só o caráter,
sem os segundos de espera da referência.

Saída: assets/audio/chiado-*.wav (mono, 16000 Hz) e o mesmo áudio em
base64 em lib/services/tuning_noise_data.dart — o app lê do código,
então o git pull traz tudo sem asset binário no repositório.
"""
import base64
import math
import random
import struct
import wave
from pathlib import Path

SR = 16000
ROOT = Path(__file__).resolve().parent.parent

# (duração, apito sobe?, fundamental do murmúrio, semente)
VARIANTS = [
    (0.30, True, 130.0, 11),
    (0.35, False, 185.0, 23),
    (0.40, True, 105.0, 37),
]


class Biquad:
    """Filtro de 2ª ordem (RBJ) com estado próprio."""

    def __init__(self, kind, freq, q):
        w = 2 * math.pi * freq / SR
        alpha = math.sin(w) / (2 * q)
        cos = math.cos(w)
        if kind == "highpass":
            b0, b1, b2 = (1 + cos) / 2, -(1 + cos), (1 + cos) / 2
        elif kind == "lowpass":
            b0, b1, b2 = (1 - cos) / 2, 1 - cos, (1 - cos) / 2
        else:  # bandpass, ganho de pico constante
            b0, b1, b2 = alpha, 0.0, -alpha
        a0 = 1 + alpha
        self.b = (b0 / a0, b1 / a0, b2 / a0)
        self.a = (-2 * cos / a0, (1 - alpha) / a0)
        self.x1 = self.x2 = self.y1 = self.y2 = 0.0

    def __call__(self, x):
        y = (self.b[0] * x + self.b[1] * self.x1 + self.b[2] * self.x2
             - self.a[0] * self.y1 - self.a[1] * self.y2)
        self.x2, self.x1 = self.x1, x
        self.y2, self.y1 = self.y1, y
        return y


def synth(duration, whistle_up, murmur_f0, seed):
    rng = random.Random(seed)
    n = int(duration * SR)
    # Hiss: corta abaixo de 2,2 kHz, pico em 4,2 kHz, teto em 5,8 kHz —
    # a faixa áspera medida na referência, nada de varredura nos médios.
    hiss_hp = Biquad("highpass", 2200, 0.7)
    hiss_bp = Biquad("bandpass", 4200, 0.9)
    hiss_lp = Biquad("lowpass", 5800, 0.7)
    # Murmúrio: ressonância de formante ~450 Hz sobre o zumbido grave.
    murmur_bp = Biquad("bandpass", 450, 1.2)
    murmur_lp = Biquad("lowpass", 700, 0.7)
    # Tremulação rápida do hiss e quedas, como na referência.
    flutter = [rng.uniform(0.55, 1.0) for _ in range(48)]
    dips = [(rng.uniform(0.2, 0.85), rng.uniform(0.015, 0.04))
            for _ in range(3)]
    clicks = [rng.uniform(0.1, 0.9) for _ in range(5)]
    out = []
    whistle_phase = 0.0
    murmur_phase = 0.0
    for i in range(n):
        t = i / n
        white = rng.uniform(-1, 1)
        hiss = hiss_lp(hiss_bp(hiss_hp(white))) * 1.7
        # Tremulação interpolada + quedas breves de intensidade.
        pos = t * (len(flutter) - 1)
        k = int(pos)
        gain = flutter[k] + (flutter[k + 1] - flutter[k]) * (pos - k)
        for center, width in dips:
            gain *= 1 - 0.8 * math.exp(-((t - center) / width) ** 2)
        hiss *= gain
        # Apito heteródino: varre entre ~3,3 e ~4,65 kHz, fino e áspero
        # (tremulado junto com o hiss, não um tom limpo constante).
        lo, hi = (3300.0, 4650.0) if whistle_up else (4900.0, 4500.0)
        wf = lo * (hi / lo) ** t
        whistle_phase += 2 * math.pi * wf / SR
        whistle = 0.13 * math.sin(whistle_phase) * (0.4 + 0.6 * gain)
        # Murmúrio de estação passando: fundamental grave deslizando,
        # harmônicos fracos, incha no meio e some — voz abafada ao fundo.
        f0 = murmur_f0 * (1 + 0.25 * math.sin(2 * math.pi * 2.3 * t + seed))
        murmur_phase += 2 * math.pi * f0 / SR
        buzz = (math.sin(murmur_phase)
                + 0.55 * math.sin(2 * murmur_phase)
                + 0.35 * math.sin(3 * murmur_phase)
                + 0.2 * math.sin(4 * murmur_phase))
        murmur_env = math.sin(math.pi * min(1.0, t * 1.15)) ** 2
        murmur = murmur_lp(murmur_bp(buzz + 0.5 * white)) * 0.9
        murmur *= murmur_env * (0.7 + 0.3 * gain)
        y = hiss + whistle + murmur
        # Estalinhos discretos.
        for c in clicks:
            dt = t - c
            if 0 <= dt < 0.003:
                y += 0.5 * math.exp(-dt * SR / 10) * rng.uniform(-1, 1)
        # Saturação leve: a referência é áspera e quase clipando.
        y = math.tanh(1.1 * y)
        # Envelope: ataque rápido (8 ms), queda de 70 ms, pontas em zero.
        env = min(1.0, i / (0.008 * SR), (n - i) / (0.07 * SR))
        out.append(y * env * env * (3 - 2 * env))
    peak = max(abs(s) for s in out)
    return [s / peak * 0.85 for s in out]


def wav_bytes(samples):
    frames = b"".join(
        struct.pack("<h", max(-32767, min(32767, int(s * 32767))))
        for s in samples
    )
    import io
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(frames)
    return buf.getvalue()


def main():
    audio_dir = ROOT / "assets" / "audio"
    audio_dir.mkdir(parents=True, exist_ok=True)
    encoded = []
    for idx, (duration, up, f0, seed) in enumerate(VARIANTS, 1):
        data = wav_bytes(synth(duration, up, f0, seed))
        (audio_dir / f"chiado-{idx}.wav").write_bytes(data)
        encoded.append(base64.b64encode(data).decode())
        print(f"chiado-{idx}.wav: {duration:.2f}s, {len(data)} bytes")
    lines = [
        "// GERADO por tools/gerar-chiado.py — não editar na mão.",
        "// Chiado de sintonia pré-gerado (WAV mono 16000 Hz em base64):",
        "// zero síntese na troca de estação, zero peso no menu.",
        "const List<String> kTuningNoiseWavBase64 = [",
    ]
    for b64 in encoded:
        chunks = [b64[i:i + 100] for i in range(0, len(b64), 100)]
        lines += [f"      '{c}'" for c in chunks[:-1]]
        lines[-len(chunks) + 1] = f"  '{chunks[0]}'"
        lines.append(f"      '{chunks[-1]}',")
    lines.append("];")
    out = ROOT / "lib" / "services" / "tuning_noise_data.dart"
    out.write_text("\n".join(lines) + "\n")
    print(f"{out.relative_to(ROOT)}: {out.stat().st_size} bytes")


if __name__ == "__main__":
    main()
