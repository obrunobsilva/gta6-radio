#!/usr/bin/env python3
"""Gera as 3 variantes do chiado de sintonia (síntese própria).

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

# (duração, varredura sobe?, semente)
VARIANTS = [(0.58, True, 11), (0.66, False, 23), (0.74, True, 37)]


def synth(duration, sweep_up, seed):
    rng = random.Random(seed)
    n = int(duration * SR)
    # Quedas curtas de volume e estalinhos em pontos sorteados.
    dips = [(rng.uniform(0.25, 0.85), rng.uniform(0.02, 0.045)) for _ in range(3)]
    clicks = [rng.uniform(0.15, 0.9) for _ in range(4)]
    out = []
    x1 = x2 = y1 = y2 = 0.0
    phase = 0.0
    pink = 0.0
    for i in range(n):
        t = i / n
        # Passa-banda varrendo 700 <-> 2800 Hz (exponencial, como dial).
        lo, hi = (700.0, 2800.0) if sweep_up else (2800.0, 700.0)
        fc = lo * (hi / lo) ** t
        w = 2 * math.pi * fc / SR
        alpha = math.sin(w) / (2 * 1.1)  # Q ~ 1.1
        b0, b2 = alpha, -alpha
        a0 = 1 + alpha
        a1, a2 = -2 * math.cos(w), 1 - alpha
        white = rng.uniform(-1, 1)
        pink += 0.08 * (white - pink)  # corpo grave de alto-falante
        x = white + 1.6 * pink
        y = (b0 * x + b2 * x2 - a1 * y1 - a2 * y2) / a0
        x2, x1 = x1, x
        y2, y1 = y1, y
        # Apito heteródino varrendo ao contrário, bem de fundo.
        hf = (2400.0 * (900.0 / 2400.0) ** t) if sweep_up else (
            900.0 * (2400.0 / 900.0) ** t)
        phase += 2 * math.pi * hf / SR
        y += 0.05 * math.sin(phase)
        # Quedas breves, como passar por frequência morta.
        for center, width in dips:
            y *= 1 - 0.75 * math.exp(-((t - center) / width) ** 2)
        # Estalinhos discretos.
        for c in clicks:
            dt = t - c
            if 0 <= dt < 0.004:
                y += 0.35 * math.exp(-dt * SR / 12) * rng.uniform(-1, 1)
        # Envelope suave: ataque 30 ms, queda 130 ms, pontas em zero.
        env = min(1.0, i / (0.03 * SR), (n - i) / (0.13 * SR))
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
    for idx, (duration, sweep_up, seed) in enumerate(VARIANTS, 1):
        data = wav_bytes(synth(duration, sweep_up, seed))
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
