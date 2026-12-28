#!/usr/bin/env python3
"""Gera as variantes do chiado de sintonia (síntese própria) e o
lib/services/tuning_noise_data.dart com os WAVs em base64.

Caráter medido na referência do Bruno (30s), foco na transição: o
chiado pré-estação é contínuo e bem mais claro que a estação —
centroide ~1.450 Hz, energia espalhada de 300 Hz a 5,5 kHz (hiss
~20% em 2,5-5,5 kHz, chegando a ~50% nos trechos mais estridentes),
nível estável subindo de leve; quando a estação entra o chiado
resolve na hora, sem fade longo. Bruno achou a v3 pouco estridente:
esta versão reforça hiss agudo áspero e apito fino, mantendo a
resolução rápida no fim, como se a estação travasse.
"""
import base64, io, struct, wave
import numpy as np
from scipy.signal import butter, sosfilt

SR = 16000

def variante(dur, seed):
    rng = np.random.default_rng(seed)
    n = int(SR * dur); t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    # espectro do pré-chiado: espalhado 300 Hz-5,5 kHz, teto ~6 kHz
    corpo = sosfilt(butter(3, 1900, 'low', fs=SR, output='sos'), noise)
    corpo = sosfilt(butter(2, 90, 'high', fs=SR, output='sos'), corpo)
    corpo /= np.abs(corpo).max()
    # hiss agudo áspero bem presente: é o que dá o estridente
    hiss = sosfilt(butter(3, [2300, 6200], 'band', fs=SR, output='sos'),
                   rng.standard_normal(n))
    hiss /= np.abs(hiss).max()
    # apito heteródino fino varrendo, tremulado junto com o hiss
    f0, f1 = (3300, 4800) if seed % 2 else (4800, 3400)
    fase = 2 * np.pi * np.cumsum(np.linspace(f0, f1, n)) / SR
    apito = np.sin(fase) * (0.65 + 0.35 * np.sin(2 * np.pi * 31 * t + seed))
    x = 0.52 * corpo + 0.58 * hiss + 0.16 * apito
    # nível estável com inchaço lento e subida leve até travar
    x *= (0.82 + 0.18 * np.sin(2 * np.pi * 2.2 * t + seed)) * (0.85 + 0.3 * t / dur)
    # envelope: ataque rápido, resolução rápida no fim (estação entra)
    env = np.minimum(1, t / 0.03)
    resolve = np.clip((dur - t) / 0.05, 0, 1)
    x *= np.minimum(env, resolve ** 0.6)
    # estalinhos discretos
    for _ in range(2):
        i = rng.integers(n // 5, 3 * n // 5)
        x[i:i+20] += rng.standard_normal(20) * np.linspace(0.18, 0, 20)
    x = np.tanh(x * 1.55)
    x *= 0.85 / np.abs(x).max()
    x[:60] *= np.linspace(0, 1, 60); x[-60:] *= np.linspace(1, 0, 60)
    return (x * 32767).astype('<i2')

def wav_b64(samples):
    buf = io.BytesIO()
    with wave.open(buf, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(samples.tobytes())
    return base64.b64encode(buf.getvalue()).decode()

if __name__ == '__main__':
    variantes = [wav_b64(variante(d, s)) for d, s in
                 [(0.30, 11), (0.35, 23), (0.40, 37)]]
    linhas = '\n'.join(f"  '{v}'," for v in variantes)
    dart = ("/// Variantes do chiado de sintonia em base64 (WAV mono 16 kHz),\n"
            "/// geradas por tools/gerar-chiado.py — síntese própria.\n"
            "const List<String> kTuningNoiseWavBase64 = [\n"
            f"{linhas}\n];\n")
    with open('lib/services/tuning_noise_data.dart', 'w') as f:
        f.write(dart)
    print('ok', [len(v) for v in variantes])
