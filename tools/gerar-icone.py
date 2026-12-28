#!/usr/bin/env python3
"""Ícone GTA 6 Rádio v2 — recriação no estilo do logo oficial do GTA VI:
GTA branco display pesado, VI gigante com pôr do sol Vice City e palmeiras
dentro das letras, RÁDIO abaixo. Arte própria, nenhum logo baixado."""
import math, os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT_CANDIDATES = [
    "/usr/share/fonts/truetype/noto/NotoSans-Black.ttf",
    "C:/Windows/Fonts/arialbd.ttf",
    "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
]
FONT = next((f for f in FONT_CANDIDATES if os.path.exists(f)), FONT_CANDIDATES[0])
S = 1024
SS = 2  # supersampling

def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))

def vgrad(size, stops):
    img = Image.new("RGB", (size, size))
    d = ImageDraw.Draw(img)
    for y in range(size):
        t = y / size
        for i in range(len(stops) - 1):
            if stops[i][0] <= t <= stops[i + 1][0]:
                tt = (t - stops[i][0]) / (stops[i + 1][0] - stops[i][0])
                c = lerp(stops[i][1], stops[i + 1][1], tt)
                break
        else:
            c = stops[-1][1]
        d.line([(0, y), (size, y)], fill=c)
    return img

def text_mask(text, font_size, stretch_y=1.0, spacing=0):
    """Máscara do texto (branco sobre transparente), com esticão vertical."""
    f = ImageFont.truetype(FONT, font_size * SS)
    tmp = ImageDraw.Draw(Image.new("RGBA", (10, 10)))
    if spacing:
        w = sum(tmp.textlength(ch, font=f) for ch in text) + spacing * SS * (len(text) - 1)
    else:
        w = tmp.textlength(text, font=f)
    asc, desc = f.getmetrics()
    h = asc + desc
    img = Image.new("RGBA", (int(w) + 8 * SS, h + 8 * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if spacing:
        x = 4 * SS
        for ch in text:
            d.text((x, 4 * SS), ch, font=f, fill=(255, 255, 255, 255))
            x += d.textlength(ch, font=f) + spacing * SS
    else:
        d.text((4 * SS, 4 * SS), text, font=f, fill=(255, 255, 255, 255))
    # recorta pelo bbox real
    bbox = img.getchannel("A").getbbox()
    img = img.crop(bbox)
    if stretch_y != 1.0:
        img = img.resize((img.width, int(img.height * stretch_y)), Image.LANCZOS)
    return img

def outline_of(mask, width, color):
    """Contorno grosso: dilata a máscara desenhando deslocamentos em círculo."""
    pad = width * SS + 4
    out = Image.new("RGBA", (mask.width + pad * 2, mask.height + pad * 2), (0, 0, 0, 0))
    solid = Image.new("RGBA", mask.size, color)
    solid.putalpha(mask.getchannel("A"))
    for ang in range(0, 360, 10):
        dx = int(math.cos(math.radians(ang)) * width * SS)
        dy = int(math.sin(math.radians(ang)) * width * SS)
        out.alpha_composite(solid, (pad + dx, pad + dy))
    # preenchimento interno do contorno
    out.alpha_composite(solid, (pad, pad))
    return out, pad

def palm(d, x, y, h, lean=1):
    """Silhueta de palmeira: tronco curvo + folhas."""
    dark = (26, 4, 48, 255)
    pts = []
    for i in range(21):
        t = i / 20
        pts.append((x + lean * (t * t) * h * 0.28, y - t * h))
    d.line(pts, fill=dark, width=max(3, int(h * 0.045 * SS)))
    tx, ty = pts[-1]
    for ang in (-165, -130, -95, -60, -25, 5):
        a = math.radians(ang)
        L = h * 0.42
        ex, ey = tx + math.cos(a) * L, ty + math.sin(a) * L * 0.55 + L * 0.28
        mx, my = tx + math.cos(a) * L * 0.55, ty + math.sin(a) * L * 0.5 - L * 0.12
        d.line([(tx, ty), (mx, my), (ex, ey)], fill=dark,
               width=max(2, int(h * 0.032 * SS)), joint="curve")

def vi_art(font_size):
    """VI preenchido com pôr do sol + palmeiras, contorno branco e escuro."""
    mask = text_mask("VI", font_size, stretch_y=1.12)
    w, h = mask.size
    # céu pôr do sol
    sky = vgrad(max(w, h), [(0.0, (58, 16, 120)), (0.38, (150, 45, 190)),
                            (0.62, (236, 47, 150)), (0.82, (255, 110, 90)),
                            (1.0, (255, 170, 70))]).crop((0, 0, w, h)).convert("RGBA")
    d = ImageDraw.Draw(sky)
    # sol
    r = int(h * 0.20)
    cx, cy = int(w * 0.52), int(h * 0.58)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(255, 224, 150, 255))
    # mar/terra embaixo
    d.rectangle([0, int(h * 0.80), w, h], fill=(40, 8, 74, 255))
    # palmeiras
    palm(d, int(w * 0.16), int(h * 0.98), int(h * 0.52) // SS, lean=1)
    palm(d, int(w * 0.86), int(h * 0.98), int(h * 0.44) // SS, lean=-1)
    palm(d, int(w * 0.68), int(h * 0.98), int(h * 0.30) // SS, lean=1)
    sky.putalpha(mask.getchannel("A"))
    # contornos: branco grosso, depois escuro fino por fora
    white, pad1 = outline_of(mask, 13, (255, 255, 255, 255))
    dark_mask = white  # máscara dilatada
    dark, pad2 = outline_of(dark_mask, 5, (18, 2, 38, 255))
    out = dark
    out.alpha_composite(white, (pad2, pad2))
    out.alpha_composite(sky, (pad2 + pad1, pad2 + pad1))
    return out

def word_art(text, font_size, fill, stretch_y=1.25, spacing=0, outline_w=7):
    mask = text_mask(text, font_size, stretch_y=stretch_y, spacing=spacing)
    dark, pad = outline_of(mask, outline_w, (18, 2, 38, 255))
    solid = Image.new("RGBA", mask.size, fill)
    solid.putalpha(mask.getchannel("A"))
    dark.alpha_composite(solid, (pad, pad))
    return dark

def compose(scale=1.0):
    """Camada de logo transparente 1024 (supersampled), conteúdo escalado."""
    W = S * SS
    layer = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    gta = word_art("GTA", int(185 * scale), (255, 255, 255, 255))
    vi = vi_art(int(470 * scale))
    radio = word_art("RÁDIO", int(96 * scale), (255, 226, 130, 255),
                     stretch_y=1.1, spacing=int(26 * scale), outline_w=6)
    gap1, gap2 = int(6 * scale) * SS, int(14 * scale) * SS
    total = gta.height + gap1 + vi.height + gap2 + radio.height
    y = (W - total) // 2
    for art, gap in ((gta, gap1), (vi, gap2), (radio, 0)):
        layer.alpha_composite(art, ((W - art.width) // 2, y))
        y += art.height + gap
    return layer.resize((S, S), Image.LANCZOS)

# Fundo: noite Vice City escura com brilho rosa embaixo (como o logo oficial)
bg = vgrad(S, [(0.0, (16, 4, 42)), (0.55, (43, 10, 84)), (0.85, (94, 20, 110)),
               (1.0, (150, 35, 110))]).convert("RGBA")

full = bg.copy()
full.alpha_composite(compose(1.0))
fg = compose(0.74)  # zona segura do adaptativo

os.makedirs(f"{ROOT}/assets/icon", exist_ok=True)
full.save(f"{ROOT}/assets/icon/app_icon.png")
fg.save(f"{ROOT}/assets/icon/app_icon_foreground.png")
bg.save(f"{ROOT}/assets/icon/app_icon_background.png")

DENS = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
for name, f in DENS.items():
    d = f"{ROOT}/android/app/src/main/res/mipmap-{name}"
    os.makedirs(d, exist_ok=True)
    legacy = int(48 * f)
    full.resize((legacy, legacy), Image.LANCZOS).save(f"{d}/ic_launcher.png")
    full.resize((legacy, legacy), Image.LANCZOS).save(f"{d}/ic_launcher_round.png")
    adapt = int(108 * f)
    fg.resize((adapt, adapt), Image.LANCZOS).save(f"{d}/ic_launcher_foreground.png")
    bg.resize((adapt, adapt), Image.LANCZOS).save(f"{d}/ic_launcher_background.png")
print("ok v2")
