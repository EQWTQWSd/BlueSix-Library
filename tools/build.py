"""
BlueSix build pipeline
----------------------
1. Renders the monochrome tab icons (assets/svg/*.svg -> assets/icons/*.png, white on transparent)
2. Prepares the logo (assets/logo.png) and the soft glass shadow (assets/shadow.png)
3. Embeds every PNG as base64 into the library and writes:
     dist/BlueSix.lua        -> library only   (return Library)
     dist/BlueSix_Demo.lua   -> library + demo (paste straight into the executor)

Usage:  python tools/build.py
Requires: pip install pillow resvg-py
"""
import base64
import hashlib
import math
import os
import re
import struct
import sys
import wave

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "assets")
SVG_DIR = os.path.join(ASSETS, "svg")
ICON_DIR = os.path.join(ASSETS, "icons")
DIST = os.path.join(ROOT, "dist")
SRC = os.path.join(ROOT, "src")
LOGO_SRC = os.path.join(ROOT, "BlueSix icon.png")

ICON_PX = 128


# --------------------------------------------------------------------------
# Icon sources (24x24 grid, 2px round strokes, white)
# --------------------------------------------------------------------------
def gear_path(cx=12.0, cy=12.0, teeth=8, r_out=9.5, r_in=7.3, tooth=0.40):
    pts = []
    step = 2 * math.pi / teeth
    for i in range(teeth):
        a = i * step - math.pi / 2
        half = step * tooth / 2
        # Gentler chamfered 8-tooth geometry paired with round linejoin for a Lucide-style cog
        for ang, r in (
            (a - half * 1.15, r_in),
            (a - half * 0.65, r_out),
            (a + half * 0.65, r_out),
            (a + half * 1.15, r_in),
        ):
            pts.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
    return "M" + " L".join(f"{x:.3f} {y:.3f}" for x, y in pts) + " Z"


ICONS = {
    "profile": """
        <circle cx="12" cy="8" r="4"/>
        <path d="M4.5 21v-.5A6.5 6.5 0 0 1 11 14h2a6.5 6.5 0 0 1 6.5 6.5v.5"/>""",
    "home": """
        <path d="M3 10.6 12 3.2l9 7.4"/>
        <path d="M5.2 9v10.3c0 .9.7 1.7 1.7 1.7h3.4v-5.4c0-.6.5-1 1-1h1.4c.6 0 1 .4 1 1V21h3.4c1 0 1.7-.8 1.7-1.7V9"/>""",
    "aim": """
        <circle cx="12" cy="12" r="7.5"/>
        <path d="M12 2v4.2M12 17.8V22M2 12h4.2M17.8 12H22"/>
        <circle cx="12" cy="12" r="1.3" fill="#fff" stroke="none"/>""",
    "vision": """
        <path d="M2.2 12.4a1 1 0 0 1 0-.8C3.9 7.9 7.6 5.2 12 5.2s8.1 2.7 9.8 6.4a1 1 0 0 1 0 .8c-1.7 3.7-5.4 6.4-9.8 6.4s-8.1-2.7-9.8-6.4"/>
        <circle cx="12" cy="12" r="3.1"/>""",
    "movement": """
        <path d="M12.5 5.5 19 12l-6.5 6.5"/>
        <path d="M18.6 12H8.5"/>
        <path d="M3 8h4M2 12h3M3 16h4"/>""",
    "music": """
        <path d="M9 18V5.6c0-.5.4-1 .9-1.1l9.5-1.8c.6-.1 1.1.4 1.1 1V16"/>
        <path d="M9 9.2l11.5-2.2"/>
        <circle cx="6" cy="18" r="3"/>
        <circle cx="17.5" cy="16" r="3"/>""",
    "playerlist": """
        <circle cx="9" cy="7.5" r="3.8"/>
        <path d="M2.5 21v-.6A5.9 5.9 0 0 1 8.4 14.5h1.2a5.9 5.9 0 0 1 5.9 5.9v.6"/>
        <path d="M15.5 3.9a3.8 3.8 0 0 1 0 7.2"/>
        <path d="M18.2 14.9a5.9 5.9 0 0 1 3.3 5.3v.8"/>""",
    "logs": """
        <path d="M14.5 2.8H7a2 2 0 0 0-2 2v14.4a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V7.3z"/>
        <path d="M14.2 3v3.8c0 .6.5 1 1 1H19"/>
        <path d="M8.7 12.5h6.6M8.7 16.5h6.6M8.7 8.5h2.4"/>""",
    "serverlogs": """
        <rect x="3" y="3" width="18" height="7.6" rx="2.2"/>
        <rect x="3" y="13.4" width="18" height="7.6" rx="2.2"/>
        <path d="M7 6.8h.01M7 17.2h.01" stroke-width="2.8"/>
        <path d="M11.5 6.8h5.5M11.5 17.2h5.5"/>""",
    "settings": f"""
        <path d="{gear_path()}"/>
        <circle cx="12" cy="12" r="3.1"/>""",
    "fashion": """
        <path d="M12 3l1.9 5.3L19 10.2l-5.1 1.9L12 17.5l-1.9-5.4L5 10.2l5.1-1.9z"/>
        <path d="M18.5 15.5l.8 2.2 2.2.8-2.2.8-.8 2.2-.8-2.2-2.2-.8 2.2-.8z"/>""",
    "avatar": """
        <path d="M20.38 3.46 16 2a4 4 0 0 1-8 0L3.62 3.46a2 2 0 0 0-1.34 2.23l.58 3.47a1 1 0 0 0 .99.84H6v10a2 2 0 0 0 2 2h8a2 2 0 0 0 2-2V10h2.15a1 1 0 0 0 .99-.84l.58-3.47a2 2 0 0 0-1.34-2.23z"/>""",
    "m_prev": """
        <polygon points="18 20 8 12 18 4 18 20" fill="#fff" stroke="#fff" stroke-width="1.5"/>
        <line x1="6" y1="5" x2="6" y2="19" stroke-width="2.2"/>""",
    "m_next": """
        <polygon points="6 4 16 12 6 20 6 4" fill="#fff" stroke="#fff" stroke-width="1.5"/>
        <line x1="18" y1="5" x2="18" y2="19" stroke-width="2.2"/>""",
    "m_play": """
        <polygon points="7 4 19 12 7 20 7 4" fill="#fff" stroke="#fff" stroke-width="1.6"/>""",
    "m_pause": """
        <rect x="6" y="4.5" width="4.2" height="15" rx="1.4" fill="#fff" stroke="none"/>
        <rect x="13.8" y="4.5" width="4.2" height="15" rx="1.4" fill="#fff" stroke="none"/>""",
    "m_stop": """
        <rect x="5.5" y="5.5" width="13" height="13" rx="2.4" fill="#fff" stroke="none"/>""",
    "m_repeat": """
        <path d="M17 3l3.5 3.5L17 10"/>
        <path d="M3.5 11V9.5A3 3 0 0 1 6.5 6.5h14"/>
        <path d="M7 21l-3.5-3.5L7 14"/>
        <path d="M20.5 13v1.5a3 3 0 0 1-3 3h-14"/>""",
    "m_list": """
        <line x1="4" y1="6.5" x2="14.5" y2="6.5"/>
        <line x1="4" y1="12" x2="14.5" y2="12"/>
        <line x1="4" y1="17.5" x2="10.5" y2="17.5"/>
        <path d="M18 16.5V9.5l3.5-.8"/>
        <circle cx="16.2" cy="16.5" r="2.1" fill="#fff" stroke="none"/>""",
    "m_plus": """
        <line x1="12" y1="5" x2="12" y2="19" stroke-width="2.2"/>
        <line x1="5" y1="12" x2="19" y2="12" stroke-width="2.2"/>""",
    "m_trash": """
        <path d="M4.5 7h15"/>
        <path d="M9.5 7V5a1.5 1.5 0 0 1 1.5-1.5h2A1.5 1.5 0 0 1 14.5 5v2"/>
        <path d="M6.8 7l.8 11.8a1.7 1.7 0 0 0 1.7 1.7h5.4a1.7 1.7 0 0 0 1.7-1.7L17.2 7"/>
        <line x1="10.2" y1="11" x2="10.2" y2="16.2"/>
        <line x1="13.8" y1="11" x2="13.8" y2="16.2"/>""",
    "spy": """
        <path d="M19.07 4.93a10 10 0 0 1 0 14.14"/>
        <path d="M4.93 19.07a10 10 0 0 1 0-14.14"/>
        <path d="M16.24 7.76a6 6 0 0 1 0 8.48"/>
        <path d="M7.76 16.24a6 6 0 0 1 0-8.48"/>
        <circle cx="12" cy="12" r="2.2" fill="#fff" stroke="none"/>""",
    "explorer": """
        <rect x="3" y="3" width="7.5" height="5" rx="1.4"/>
        <rect x="13" y="9.5" width="8" height="5" rx="1.4"/>
        <rect x="13" y="16" width="8" height="5" rx="1.4"/>
        <path d="M6.75 8v10.5H13"/>
        <path d="M6.75 12H13"/>""",
    "code": """
        <path d="M8.5 7 3.5 12l5 5"/>
        <path d="M15.5 7 20.5 12l-5 5"/>
        <path d="M13.5 5 10.5 19"/>""",
    "w_back": """
        <path d="M15 18l-6-6 6-6"/>""",
    "w_fwd": """
        <path d="M9 18l6-6-6-6"/>""",
    "w_reload": """
        <path d="M20 11a8 8 0 1 0 2 5.3"/>
        <path d="M20 4v7h-7"/>""",
    "w_star": """
        <polygon points="12 3.2 14.8 8.9 21 9.8 16.5 14.2 17.6 20.4 12 17.4 6.4 20.4 7.5 14.2 3 9.8 9.2 8.9 12 3.2"/>""",
    "w_enter": """
        <path d="M19 6v6a3 3 0 0 1-3 3H6"/>
        <path d="M10 11l-4 4 4 4"/>""",
    "w_backspace": """
        <path d="M21 6H9.2a2 2 0 0 0-1.5.7L3 12l4.7 5.3a2 2 0 0 0 1.5.7H21a1 1 0 0 0 1-1V7a1 1 0 0 0-1-1z"/>
        <path d="M17 9.5l-5 5M12 9.5l5 5"/>""",
    "w_up": """
        <path d="M18 15l-6-6-6 6"/>""",
    "w_down": """
        <path d="M6 9l6 6 6-6"/>""",
}


def svg_doc(body):
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" '
        'fill="none" stroke="#ffffff" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">'
        f"{body}</svg>"
    )


def render_icons():
    import resvg_py

    os.makedirs(SVG_DIR, exist_ok=True)
    os.makedirs(ICON_DIR, exist_ok=True)
    for name, body in ICONS.items():
        svg_path = os.path.join(SVG_DIR, name + ".svg")
        # Only write the default SVG if the user has not customised it.
        if not os.path.exists(svg_path):
            with open(svg_path, "w", encoding="utf-8") as f:
                f.write(svg_doc(body))
        with open(svg_path, encoding="utf-8") as f:
            svg = f.read()
        png = bytes(resvg_py.svg_to_bytes(svg_string=svg, width=ICON_PX, height=ICON_PX))
        with open(os.path.join(ICON_DIR, name + ".png"), "wb") as f:
            f.write(png)
    print(f"  icons   : {len(ICONS)} rendered -> assets/icons")


# --------------------------------------------------------------------------
# Logo + shadow
# --------------------------------------------------------------------------
def build_logo():
    im = Image.open(LOGO_SRC).convert("RGBA")
    bbox = im.getchannel("A").getbbox()
    im = im.crop(bbox)
    side = max(im.size)
    pad = int(side * 0.04)
    canvas = Image.new("RGBA", (side + pad * 2, side + pad * 2), (0, 0, 0, 0))
    canvas.paste(im, ((canvas.width - im.width) // 2, (canvas.height - im.height) // 2), im)
    canvas = canvas.resize((256, 256), Image.LANCZOS)
    canvas.save(os.path.join(ASSETS, "logo.png"), optimize=True)
    print("  logo    : assets/logo.png (256x256)")


def build_shadow():
    # 512px 9-slice: rect 96..416, radius 35, blur sigma 16, hollow centre, white RGB + alpha.
    # At spread=44 (SliceScale=44/96) corner radius matches WINDOW_RADIUS=16.
    # Keep in sync with SHADOW = { Pad = 96, Slice = Rect.new(140,140,372,372) } in the library.
    size, pad, radius, sigma = 512, 96, 35, 16
    ss = 2  # supersample the masks
    mask = Image.new("L", (size * ss, size * ss), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (pad * ss, pad * ss, (size - pad) * ss, (size - pad) * ss), radius=radius * ss, fill=255)
    mask = mask.resize((size, size), Image.LANCZOS)
    blurred = mask.filter(ImageFilter.GaussianBlur(sigma))
    inner = Image.new("L", (size * ss, size * ss), 0)
    ins = 2
    ImageDraw.Draw(inner).rounded_rectangle(
        ((pad + ins) * ss, (pad + ins) * ss, (size - pad - ins) * ss, (size - pad - ins) * ss),
        radius=(radius - ins) * ss, fill=255)
    inner = inner.resize((size, size), Image.LANCZOS)
    alpha = blurred.copy()
    px_a, px_i = alpha.load(), inner.load()
    for y in range(size):
        for x in range(size):
            px_a[x, y] = int(px_a[x, y] * (1 - px_i[x, y] / 255))
    out = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    out.putalpha(alpha)
    out.save(os.path.join(ASSETS, "shadow.png"), optimize=True)
    print("  shadow  : assets/shadow.png (9-slice)")


def build_pill_shadow():
    # 256px 9-slice pill halo: pad 56, radius 72 (full semicircle ends), sigma 12, white RGB + alpha.
    # Keep in sync with PILL_SHADOW = { Pad = 56, Slice = Rect.new(124,124,132,132) } in the library.
    size, pad, radius, sigma = 256, 56, 72, 12
    ss = 2
    mask = Image.new("L", (size * ss, size * ss), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (pad * ss, pad * ss, (size - pad) * ss, (size - pad) * ss), radius=radius * ss, fill=255)
    mask = mask.resize((size, size), Image.LANCZOS)
    alpha = mask.filter(ImageFilter.GaussianBlur(sigma))
    out = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    out.putalpha(alpha)
    out.save(os.path.join(ASSETS, "pill_shadow.png"), optimize=True)
    print("  pill    : assets/pill_shadow.png (9-slice)")


SFX_DIR = os.path.join(ASSETS, "sfx")
SFX_RATE = 22050


def _write_wav(path, samples):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SFX_RATE)
        frames = bytearray()
        for s in samples:
            v = max(-1.0, min(1.0, s))
            frames += struct.pack("<h", int(v * 32767))
        wf.writeframes(bytes(frames))


def _env(t, dur, attack=0.004, decay=6.0):
    if t < attack:
        return t / max(attack, 1e-6)
    u = (t - attack) / max(dur - attack, 1e-6)
    return math.exp(-decay * u) * (1.0 - min(1.0, max(0.0, (t - (dur - 0.006)) / 0.006)))


def _sweep(dur, f0, f1, gain=0.4, attack=0.004, decay=5.5, harmonic=0.0):
    n = int(SFX_RATE * dur)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SFX_RATE
        u = t / dur
        freq = f0 + (f1 - f0) * (1 - (1 - u) ** 2)
        phase += 2 * math.pi * freq / SFX_RATE
        w = math.sin(phase) + harmonic * math.sin(2 * phase)
        out.append(w * _env(t, dur, attack, decay) * gain)
    return out


def _chime(notes, dur, gain=0.35, attack=0.004, decay=5.0):
    n = int(SFX_RATE * dur)
    out = [0.0] * n
    for start, freq, amp in notes:
        i0 = int(start * SFX_RATE)
        local_dur = max(0.02, dur - start)
        for i in range(i0, n):
            t = (i - i0) / SFX_RATE
            e = _env(t, local_dur, attack, decay)
            w = math.sin(2 * math.pi * freq * t) + 0.18 * math.sin(4 * math.pi * freq * t)
            out[i] += w * e * gain * amp
    return out


VFX_SRC = os.path.join(ROOT, "VFX PACK - BlueSix", "06_Wings_Feathers")
VFX_DIR = os.path.join(ASSETS, "vfx")


def build_wings():
    os.makedirs(VFX_DIR, exist_ok=True)
    names = ("wing_angel", "wing_dragon", "wing_bat")
    count = 0
    for name in names:
        src = os.path.join(VFX_SRC, name + ".png")
        if not os.path.exists(src):
            continue
        im = Image.open(src).convert("RGBA")
        # Tight-crop to alpha bbox so wing root sits flush on the player's back (zero dead margin)
        bbox = im.getchannel("A").getbbox()
        if bbox:
            pad = 4
            l = max(0, bbox[0] - pad)
            t = max(0, bbox[1] - pad)
            r_x = min(im.width, bbox[2] + pad)
            b_y = min(im.height, bbox[3] + pad)
            im = im.crop((l, t, r_x, b_y))
        # Fit vertically inside 256x256 while anchoring the wing root flush to the LEFT edge (x = 2)
        w0, h0 = im.size
        ratio = min(252.0 / max(w0, 1), 248.0 / max(h0, 1))
        nw, nh = max(1, int(w0 * ratio)), max(1, int(h0 * ratio))
        im_fit = im.resize((nw, nh), Image.LANCZOS)
        canvas = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
        canvas.paste(im_fit, (2, (256 - nh) // 2), im_fit)
        im = canvas
        r, g, b, a = im.split()
        # Convert to normalized white/silver luminance preserving alpha so ImageColor3 tints cleanly
        px_r, px_g, px_b, px_a = r.load(), g.load(), b.load(), a.load()
        out = Image.new("RGBA", im.size, (0, 0, 0, 0))
        px_o = out.load()
        peak = 1
        for y in range(256):
            for x in range(256):
                if px_a[x, y] > 16:
                    lum = int(0.299 * px_r[x, y] + 0.587 * px_g[x, y] + 0.114 * px_b[x, y])
                    if lum > peak:
                        peak = lum
        scale = 255.0 / max(peak, 64)
        for y in range(256):
            for x in range(256):
                al = px_a[x, y]
                if al > 0:
                    lum = 0.299 * px_r[x, y] + 0.587 * px_g[x, y] + 0.114 * px_b[x, y]
                    # Lift midtones slightly so Neon glow stays vivid and crisp
                    v = int(min(255, max(0, (lum * scale) ** 0.72 * (255 ** 0.28))))
                    px_o[x, y] = (v, v, v, al)
        # Rotate 90° clockwise + flip left/right so leading bone is on TOP and feathers hang DOWN/OUT
        # Verified directly against 11:47:11 live Roblox screenshot:
        #   TOP(y=0)    -> Attachment0 (shoulder root)
        #   BOTTOM(y=H) -> Attachment1 (outer tip)
        #   LEFT(x=0)   -> UP (+upV, leading bone)
        #   RIGHT(x=W)  -> DOWN (-upV, feathered tips)
        out = out.transpose(Image.ROTATE_270).transpose(Image.FLIP_LEFT_RIGHT)
        out.save(os.path.join(VFX_DIR, name + ".png"), optimize=True)
        count += 1
    print(f"  wings   : {count} normalized -> assets/vfx")


RING_SRC = os.path.join(ROOT, "VFX PACK - BlueSix", "01_Rings_Magic")


def build_halos():
    os.makedirs(VFX_DIR, exist_ok=True)
    mapping = {
        "halo_ring": "circle_01.png",
        "halo_aura": "circle_02.png",
        "halo_god": "magic_02.png",
        "halo_celestial": "magic_04.png",
        "halo_sigil": "magic_05.png",
    }
    count = 0
    for out_name, fn in mapping.items():
        src = os.path.join(RING_SRC, fn)
        if not os.path.exists(src):
            continue
        im = Image.open(src).convert("RGBA").resize((256, 256), Image.LANCZOS)
        r, g, b, a = im.split()
        px_r, px_g, px_b, px_a = r.load(), g.load(), b.load(), a.load()
        out = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
        px_o = out.load()
        peak = 1
        for y in range(256):
            for x in range(256):
                if px_a[x, y] > 16:
                    lum = int(0.299 * px_r[x, y] + 0.587 * px_g[x, y] + 0.114 * px_b[x, y])
                    if lum > peak:
                        peak = lum
        scale = 255.0 / max(peak, 64)
        for y in range(256):
            for x in range(256):
                al = px_a[x, y]
                if al > 0:
                    lum = 0.299 * px_r[x, y] + 0.587 * px_g[x, y] + 0.114 * px_b[x, y]
                    v = int(min(255, max(0, (lum * scale) ** 0.72 * (255 ** 0.28))))
                    px_o[x, y] = (v, v, v, al)
        out.save(os.path.join(VFX_DIR, out_name + ".png"), optimize=True)
        count += 1
    print(f"  halos   : {count} normalized -> assets/vfx")


NATURE_SRC = os.path.join(ROOT, "VFX PACK - BlueSix", "08_Snow_Nature")


def build_weather():
    os.makedirs(VFX_DIR, exist_ok=True)
    mapping = {
        "fx_snow1": "snow_01.png",
        "fx_snow2": "snow_02.png",
        "fx_snow3": "snow_03.png",
        "fx_leaf": "leaf_01.png",
        "fx_flower": "flower_01.png",
        "fx_firefly": "firefly_01.png",
    }
    count = 0
    for out_name, fn in mapping.items():
        src = os.path.join(NATURE_SRC, fn)
        if not os.path.exists(src):
            continue
        im = Image.open(src).convert("RGBA").resize((128, 128), Image.LANCZOS)
        r, g, b, a = im.split()
        px_r, px_g, px_b, px_a = r.load(), g.load(), b.load(), a.load()
        out = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
        px_o = out.load()
        peak = 1
        for y in range(128):
            for x in range(128):
                if px_a[x, y] > 16:
                    lum = int(0.299 * px_r[x, y] + 0.587 * px_g[x, y] + 0.114 * px_b[x, y])
                    if lum > peak:
                        peak = lum
        scale = 255.0 / max(peak, 64)
        for y in range(128):
            for x in range(128):
                al = px_a[x, y]
                if al > 0:
                    lum = 0.299 * px_r[x, y] + 0.587 * px_g[x, y] + 0.114 * px_b[x, y]
                    v = int(min(255, max(0, (lum * scale) ** 0.72 * (255 ** 0.28))))
                    px_o[x, y] = (v, v, v, al)
        out.save(os.path.join(VFX_DIR, out_name + ".png"), optimize=True)
        count += 1
    print(f"  weather : {count} normalized -> assets/vfx")


def build_sfx():
    specs = {
        "hover":      _sweep(0.035, 1650, 1420, gain=0.14, attack=0.002, decay=11.0),
        "click":      _sweep(0.055, 880,  420,  gain=0.34, attack=0.002, decay=8.5, harmonic=0.15),
        "toggle_on":  _chime([(0.0, 587.3, 0.8), (0.035, 880.0, 1.0)], 0.14, gain=0.28, decay=6.0),
        "toggle_off": _chime([(0.0, 659.3, 0.8), (0.035, 440.0, 0.9)], 0.13, gain=0.26, decay=6.5),
        "tab":        _sweep(0.070, 620,  940,  gain=0.20, attack=0.005, decay=7.0, harmonic=0.12),
        "open":       _sweep(0.180, 260,  580,  gain=0.26, attack=0.014, decay=3.8, harmonic=0.20),
        "close":      _sweep(0.170, 540,  220,  gain=0.24, attack=0.008, decay=4.2, harmonic=0.15),
        "notify":     _chime([(0.0, 784.0, 0.85), (0.065, 1174.7, 1.0)], 0.24, gain=0.28, decay=5.2),
        "ready":      _chime([(0.0, 523.3, 0.7), (0.06, 659.3, 0.85), (0.12, 784.0, 1.0), (0.18, 1046.5, 0.9)], 0.42, gain=0.30, decay=4.2),
        "error":      _chime([(0.0, 240.0, 1.0), (0.075, 185.0, 0.9)], 0.18, gain=0.30, decay=6.0),
    }
    for name, samples in specs.items():
        _write_wav(os.path.join(SFX_DIR, name + ".wav"), samples)
    print(f"  sfx     : {len(specs)} synthesized -> assets/sfx")


# --------------------------------------------------------------------------
# Bundle
# --------------------------------------------------------------------------
def collect_assets():
    files = {
        "logo": os.path.join(ASSETS, "logo.png"),
        "shadow": os.path.join(ASSETS, "shadow.png"),
        "pill_shadow": os.path.join(ASSETS, "pill_shadow.png"),
    }
    for fn in sorted(os.listdir(ICON_DIR)):
        if fn.lower().endswith(".png"):
            files[os.path.splitext(fn)[0]] = os.path.join(ICON_DIR, fn)
    if os.path.isdir(VFX_DIR):
        for fn in sorted(os.listdir(VFX_DIR)):
            if fn.lower().endswith(".png"):
                files[os.path.splitext(fn)[0]] = os.path.join(VFX_DIR, fn)
    data, h = {}, hashlib.sha1()
    for name, path in files.items():
        with open(path, "rb") as f:
            raw = f.read()
        h.update(name.encode()); h.update(raw)
        data[name] = base64.b64encode(raw).decode("ascii")

    sfx = {}
    if os.path.isdir(SFX_DIR):
        for fn in sorted(os.listdir(SFX_DIR)):
            if fn.lower().endswith(".wav"):
                name = os.path.splitext(fn)[0]
                with open(os.path.join(SFX_DIR, fn), "rb") as f:
                    raw = f.read()
                h.update(b"sfx:"); h.update(name.encode()); h.update(raw)
                sfx[name] = base64.b64encode(raw).decode("ascii")
    return data, sfx, h.hexdigest()[:10]


def _long_bracket_open(src, pos):
    if pos >= len(src) or src[pos] != "[":
        return None
    j = pos + 1
    while j < len(src) and src[j] == "=":
        j += 1
    if j < len(src) and src[j] == "[":
        return j - pos - 1  # number of '='
    return None


def _is_heading_line(lines, idx, text):
    """Return clean '-- Title' if full-line comment is a section/category heading, else None."""
    s = text.strip()
    # Rule line itself (-- ---- or -- ====)
    if re.match(r"^--[-=\s]{3,}$", s):
        return None
    # Preceded by a rule line (-- --- / -- ===)
    prev_rule = idx > 0 and bool(re.match(r"^--[-=\s]{3,}$", lines[idx - 1].strip()))
    next_rule = idx + 1 < len(lines) and bool(re.match(r"^--[-=\s]{3,}$", lines[idx + 1].strip()))
    if prev_rule or next_rule:
        title = s[2:].strip(" -=")
        return f"-- {title}" if title else None
    # Single-line decorative header: '-- === Title ===' or '-- Title ---'
    m = re.match(r"^--\s*={2,}\s*(.+?)\s*={2,}\s*$", s)
    if m:
        return f"-- {m.group(1).strip()}"
    m = re.match(r"^--\s*(.+?)\s*-{3,}\s*$", s)
    if m and m.group(1).strip():
        return f"-- {m.group(1).strip()}"
    return None


def strip_comments_keep_headings(src):
    """Strip all Luau comments except section/category heading comments, preserving strings verbatim."""
    lines = src.splitlines()
    # Compute byte/char offsets for each line start to query heading context safely
    out = []
    i, n = 0, len(src)
    line_idx = 0
    at_line_start = True

    while i < n:
        ch = src[i]
        # Short string literals
        if ch in ('"', "'"):
            q = ch
            j = i + 1
            while j < n:
                c = src[j]
                if c == "\\":
                    j += 2
                    continue
                if c == q:
                    j += 1
                    break
                if c == "\n":
                    line_idx += 1
                j += 1
            out.append(src[i:j])
            i = j
            at_line_start = False
            continue

        # Long string literals [=[ ... ]=]
        if ch == "[":
            eq = _long_bracket_open(src, i)
            if eq is not None:
                close = "]" + ("=" * eq) + "]"
                end = src.find(close, i + eq + 2)
                end = n if end == -1 else end + len(close)
                chunk = src[i:end]
                out.append(chunk)
                line_idx += chunk.count("\n")
                i = end
                at_line_start = False
                continue

        # Comments
        if ch == "-" and i + 1 < n and src[i + 1] == "-":
            eq = _long_bracket_open(src, i + 2)
            if eq is not None:
                close = "]" + ("=" * eq) + "]"
                end = src.find(close, i + 2 + eq + 2)
                end = n if end == -1 else end + len(close)
                chunk = src[i:end]
                line_idx += chunk.count("\n")
                i = end
                if at_line_start:
                    # Drop the trailing newline if the whole line was just the block comment
                    if i < n and src[i] == "\n":
                        i += 1
                        line_idx += 1
                continue
            # Single-line comment
            nl = src.find("\n", i)
            end = n if nl == -1 else nl
            text = src[i:end]
            if at_line_start:
                heading = _is_heading_line(lines, line_idx, text)
                if heading is not None:
                    out.append(heading)
                    if nl != -1:
                        out.append("\n")
                        line_idx += 1
                    i = end + (1 if nl != -1 else 0)
                else:
                    # Remove leading indent added on this line before the dropped comment
                    while out and out[-1] in (" ", "\t"):
                        out.pop()
                    # Also strip trailing whitespace in last emitted chunk if it ended with line start spaces
                    if out and out[-1] and out[-1][-1] in (" ", "\t") and "\n" not in out[-1]:
                        out[-1] = out[-1].rstrip(" \t")
                    i = end + (1 if nl != -1 else 0)
                    if nl != -1:
                        line_idx += 1
                at_line_start = True
            else:
                # Trailing inline comment: drop comment and trailing horizontal whitespace
                if out:
                    out[-1] = out[-1].rstrip(" \t")
                i = end
                at_line_start = False
            continue

        out.append(ch)
        if ch == "\n":
            line_idx += 1
            at_line_start = True
        elif ch not in (" ", "\t", "\r"):
            at_line_start = False
        i += 1

    cleaned = "".join(out)
    # Trim trailing whitespace on lines and collapse excessive blank lines
    cleaned = "\n".join(ln.rstrip(" \t") for ln in cleaned.split("\n"))
    cleaned = re.sub(r"\n{3,}", "\n\n", cleaned).strip("\n") + "\n"
    return cleaned


def bundle():
    os.makedirs(DIST, exist_ok=True)
    assets, sfx, version = collect_assets()
    entries = ",\n".join(f'\t["{k}"] = "{v}"' for k, v in assets.items())
    sfx_entries = ",\n".join(f'\t["{k}"] = "{v}"' for k, v in sfx.items())
    asset_block = (
        f'local EMBEDDED_ASSETS, ASSET_VERSION = {{\n{entries}\n}}, "{version}"\n'
        f'local EMBEDDED_SOUNDS = {{\n{sfx_entries}\n}}'
    )

    with open(os.path.join(SRC, "BlueSixLib.lua"), encoding="utf-8") as f:
        lib = f.read()
    marker = re.compile(r"^local EMBEDDED_ASSETS, ASSET_VERSION = .*--@@BLUESIX_ASSETS@@$", re.M)
    if not marker.search(lib):
        sys.exit("asset marker not found in src/BlueSixLib.lua")
    lib_built = marker.sub(lambda _: asset_block, lib, count=1)
    with open(os.path.join(DIST, "BlueSix.lua"), "w", encoding="utf-8", newline="\n") as f:
        f.write(lib_built)

    with open(os.path.join(SRC, "Example.lua"), encoding="utf-8") as f:
        demo = f.read()
    loader = re.compile(r"^local BlueSix = .*--@@LOAD_LIBRARY@@$", re.M)
    if not loader.search(demo):
        sys.exit("loader marker not found in src/Example.lua")
    inline = "local BlueSix = (function()\n" + lib_built + "\nend)()"
    demo_built = loader.sub(lambda _: inline, demo, count=1)
    with open(os.path.join(DIST, "BlueSix_Demo.lua"), "w", encoding="utf-8", newline="\n") as f:
        f.write(demo_built)
    api_built = strip_comments_keep_headings(demo_built)
    with open(os.path.join(DIST, "BlueSix_API.lua"), "w", encoding="utf-8", newline="\n") as f:
        f.write(api_built)

    kb = lambda p: os.path.getsize(p) / 1024
    print(f"  bundle  : dist/BlueSix.lua ({kb(os.path.join(DIST, 'BlueSix.lua')):.0f} KB), "
          f"dist/BlueSix_Demo.lua ({kb(os.path.join(DIST, 'BlueSix_Demo.lua')):.0f} KB), "
          f"dist/BlueSix_API.lua ({kb(os.path.join(DIST, 'BlueSix_API.lua')):.0f} KB), asset version {version}")


if __name__ == "__main__":
    print("BlueSix build")
    render_icons()
    build_logo()
    build_shadow()
    build_pill_shadow()
    build_wings()
    build_halos()
    build_weather()
    build_sfx()
    if "--assets-only" not in sys.argv:
        bundle()
    print("done.")
