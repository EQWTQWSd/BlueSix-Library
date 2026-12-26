"""
BlueSix Spy & Workspace Explorer standalone build pipeline
---------------------------------------------------------
Completely separate from BlueSix-Library (tools/build.py).
1. Renders 56 monochrome 2D icons (assets/spy_svg/*.svg -> assets/spy_icons/*.png, 64x64 white)
2. Embeds PNGs as Base64 into src/SpyExplorer.lua (--@@SPY_ICONS@@)
3. Writes standalone dist/BlueSix_SpyExplorer.lua (still loads BlueSix.lua externally via loadstring)

Usage: python tools/build_spy.py
Requires: pip install resvg-py
"""
import base64
import hashlib
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SVG_DIR = os.path.join(ROOT, "assets", "spy_svg")
ICON_DIR = os.path.join(ROOT, "assets", "spy_icons")
SRC_FILE = os.path.join(ROOT, "src", "SpyExplorer.lua")
OUT_FILE = os.path.join(ROOT, "dist", "BlueSix_SpyExplorer.lua")

ICON_PX = 64

SPY_ICONS = {
    # Tabs (4)
    "spy_tab": """
        <path d="M19.07 4.93a10 10 0 0 1 0 14.14"/>
        <path d="M4.93 19.07a10 10 0 0 1 0-14.14"/>
        <path d="M16.24 7.76a6 6 0 0 1 0 8.48"/>
        <path d="M7.76 16.24a6 6 0 0 1 0-8.48"/>
        <circle cx="12" cy="12" r="2.1" fill="#fff" stroke="none"/>""",
    "exp_tab": """
        <rect x="3" y="3" width="7.5" height="5" rx="1.4"/>
        <rect x="13" y="9.5" width="8" height="5" rx="1.4"/>
        <rect x="13" y="16" width="8" height="5" rx="1.4"/>
        <path d="M6.75 8v10.5H13"/>
        <path d="M6.75 12H13"/>""",
    "scan_tab": """
        <circle cx="11" cy="11" r="6.5"/>
        <line x1="16" y1="16" x2="21" y2="21"/>
        <path d="M8.5 11a2.5 2.5 0 0 1 2.5-2.5"/>""",
    "cfg_tab": """
        <line x1="4" y1="6.5" x2="20" y2="6.5"/>
        <line x1="4" y1="12" x2="20" y2="12"/>
        <line x1="4" y1="17.5" x2="20" y2="17.5"/>
        <circle cx="9" cy="6.5" r="2.2" fill="#fff" stroke="none"/>
        <circle cx="15" cy="12" r="2.2" fill="#fff" stroke="none"/>
        <circle cx="11" cy="17.5" r="2.2" fill="#fff" stroke="none"/>""",

    # Actions (14)
    "act_play": """
        <polygon points="7 4.5 19 12 7 19.5 7 4.5" fill="#fff" stroke="#fff" stroke-width="1.4"/>""",
    "act_pause": """
        <rect x="6.2" y="4.5" width="4" height="15" rx="1.3" fill="#fff" stroke="none"/>
        <rect x="13.8" y="4.5" width="4" height="15" rx="1.3" fill="#fff" stroke="none"/>""",
    "act_copy": """
        <rect x="9" y="9" width="11" height="11" rx="2"/>
        <path d="M5 15H4.5A1.5 1.5 0 0 1 3 13.5v-9A1.5 1.5 0 0 1 4.5 3h9A1.5 1.5 0 0 1 15 4.5V5"/>""",
    "act_trash": """
        <path d="M4.5 7h15"/>
        <path d="M9.5 7V5a1.5 1.5 0 0 1 1.5-1.5h2A1.5 1.5 0 0 1 14.5 5v2"/>
        <path d="M6.8 7l.8 11.8a1.7 1.7 0 0 0 1.7 1.7h5.4a1.7 1.7 0 0 0 1.7-1.7L17.2 7"/>
        <line x1="10.2" y1="11" x2="10.2" y2="16"/>
        <line x1="13.8" y1="11" x2="13.8" y2="16"/>""",
    "act_search": """
        <circle cx="10.8" cy="10.8" r="6.3"/>
        <line x1="15.5" y1="15.5" x2="20.5" y2="20.5"/>""",
    "act_refresh": """
        <path d="M20 11a8 8 0 1 0-2.3 5.6"/>
        <path d="M20 5v6h-6"/>""",
    "act_block": """
        <circle cx="12" cy="12" r="8.2"/>
        <line x1="6.3" y1="6.3" x2="17.7" y2="17.7"/>""",
    "act_mute": """
        <path d="M11 5.5 6.5 9H3.5v6h3l4.5 3.5z"/>
        <line x1="16" y1="9.5" x2="21" y2="14.5"/>
        <line x1="21" y1="9.5" x2="16" y2="14.5"/>""",
    "act_code": """
        <path d="M8.5 7 3.5 12l5 5"/>
        <path d="M15.5 7 20.5 12l-5 5"/>
        <path d="M13.5 5 10.5 19"/>""",
    "act_tp": """
        <path d="M12 3a6 6 0 0 1 6 6c0 4.5-6 11.5-6 11.5S6 13.5 6 9a6 6 0 0 1 6-6z"/>
        <circle cx="12" cy="9" r="2.2"/>""",
    "act_clone": """
        <rect x="8.5" y="8.5" width="11.5" height="11.5" rx="2"/>
        <path d="M5.5 15.5h-.5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h8.5a2 2 0 0 1 2 2v.5"/>
        <line x1="14.2" y1="11.5" x2="14.2" y2="17"/>
        <line x1="11.5" y1="14.2" x2="17" y2="14.2"/>""",
    "act_fold": """
        <path d="M7 5l5 4.5L17 5"/>
        <path d="M7 19l5-4.5 5 4.5"/>""",
    "act_save": """
        <path d="M5 4h11l4 4v11a1.5 1.5 0 0 1-1.5 1.5h-13A1.5 1.5 0 0 1 4 19V5.5A1.5 1.5 0 0 1 5 4z"/>
        <rect x="8" y="4" width="6.5" height="5" rx="0.8"/>
        <rect x="7.5" y="13" width="9" height="7.5" rx="0.8"/>""",
    "act_live": """
        <circle cx="12" cy="12" r="2.8" fill="#fff" stroke="none"/>
        <path d="M7.5 16.5a6.4 6.4 0 0 1 0-9"/>
        <path d="M16.5 7.5a6.4 6.4 0 0 1 0 9"/>""",
    "act_resize": """
        <line x1="6" y1="6" x2="18" y2="18"/>
        <polyline points="11.5 6 6 6 6 11.5"/>
        <polyline points="12.5 18 18 18 18 12.5"/>""",
    "act_pick": """
        <circle cx="12" cy="12" r="6.2"/>
        <circle cx="12" cy="12" r="1.9" fill="#fff" stroke="none"/>
        <path d="M12 2.5v3.2M12 18.3v3.2M2.5 12h3.2M18.3 12h3.2"/>""",

    # Roblox Classes (19)
    "cls_workspace": """
        <circle cx="12" cy="12" r="8.5"/>
        <ellipse cx="12" cy="12" rx="3.8" ry="8.5"/>
        <line x1="3.7" y1="12" x2="20.3" y2="12"/>""",
    "cls_players": """
        <circle cx="9.2" cy="8" r="3.4"/>
        <path d="M3 19.5a6.2 6.2 0 0 1 12.4 0"/>
        <circle cx="16.8" cy="9.2" r="2.4"/>
        <path d="M17.2 14a4.5 4.5 0 0 1 3.8 4.5"/>""",
    "cls_folder": """
        <path d="M3.5 7.5A2 2 0 0 1 5.5 5.5h4l2 2h7A2 2 0 0 1 20.5 9.5v7.5a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z"/>""",
    "cls_model": """
        <path d="M12 3 4 7.5v9L12 21l8-4.5v-9L12 3z"/>
        <path d="M4 7.5 12 12l8-4.5"/>
        <line x1="12" y1="12" x2="12" y2="21"/>""",
    "cls_part": """
        <rect x="4.5" y="4.5" width="15" height="15" rx="2.5"/>
        <line x1="4.5" y1="10" x2="19.5" y2="10"/>""",
    "cls_re": """
        <path d="M13.2 2.8 5.2 13h6.3l-1 8.2L18.8 11h-6.3z" fill="#fff" stroke="#fff" stroke-width="1.2"/>""",
    "cls_rf": """
        <path d="M4.5 9.5h11.5"/>
        <path d="M12.5 5.8 16.5 9.5l-4 3.7"/>
        <path d="M19.5 14.5H8"/>
        <path d="M11.5 10.8 7.5 14.5l4 3.7"/>""",
    "cls_ur": """
        <path d="M5 17 12 5l7 12H5z"/>
        <line x1="12" y1="10" x2="12" y2="13.5"/>
        <circle cx="12" cy="15.3" r="0.9" fill="#fff" stroke="none"/>""",
    "cls_be": """
        <circle cx="12" cy="12" r="4.2"/>
        <path d="M12 3v3M12 18v3M3 12h3M18 12h3"/>""",
    "cls_bf": """
        <rect x="4" y="4" width="6.5" height="6.5" rx="1.4"/>
        <rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.4"/>
        <path d="M10.5 7.2h3.5a2 2 0 0 1 2 2v4.3"/>""",
    "cls_localscript": """
        <path d="M14 3H6.5A1.5 1.5 0 0 0 5 4.5v15A1.5 1.5 0 0 0 6.5 21h11a1.5 1.5 0 0 0 1.5-1.5V8z"/>
        <path d="M14 3v5h5"/>
        <path d="M10 12.5 8 14.5l2 2M14 12.5l2 2-2 2"/>""",
    "cls_modulescript": """
        <path d="M12 3 4 7l8 4 8-4-8-4z"/>
        <path d="M4 12l8 4 8-4"/>
        <path d="M4 17l8 4 8-4"/>""",
    "cls_script": """
        <path d="M14 3H6.5A1.5 1.5 0 0 0 5 4.5v15A1.5 1.5 0 0 0 6.5 21h11a1.5 1.5 0 0 0 1.5-1.5V8z"/>
        <path d="M14 3v5h5"/>
        <line x1="8.5" y1="12.5" x2="15.5" y2="12.5"/>
        <line x1="8.5" y1="16" x2="13.5" y2="16"/>""",
    "cls_gui": """
        <rect x="3" y="4.5" width="18" height="15" rx="2"/>
        <line x1="3" y1="9.2" x2="21" y2="9.2"/>
        <line x1="9" y1="9.2" x2="9" y2="19.5"/>""",
    "cls_nil": """
        <path d="M12 3.5a6.5 6.5 0 0 0-6.5 6.5v9l2.6-2 2.6 2 2.6-2 2.6 2 2.6-2v-9A6.5 6.5 0 0 0 12 3.5z"/>
        <circle cx="9.7" cy="10.5" r="1.1" fill="#fff" stroke="none"/>
        <circle cx="14.3" cy="10.5" r="1.1" fill="#fff" stroke="none"/>""",
    "cls_service": """
        <rect x="3.5" y="4" width="17" height="6.8" rx="1.8"/>
        <rect x="3.5" y="13.2" width="17" height="6.8" rx="1.8"/>
        <circle cx="7.2" cy="7.4" r="1.1" fill="#fff" stroke="none"/>
        <circle cx="7.2" cy="16.6" r="1.1" fill="#fff" stroke="none"/>""",
    "cls_sound": """
        <path d="M10.5 6 6 9.5H3.5v5H6l4.5 3.5z"/>
        <path d="M14.5 9a4 4 0 0 1 0 6"/>
        <path d="M17.5 6.2a7.6 7.6 0 0 1 0 11.6"/>""",
    "cls_light": """
        <circle cx="12" cy="12" r="4.2"/>
        <path d="M12 2.5v2.2M12 19.3v2.2M2.5 12h2.2M19.3 12h2.2M5.3 5.3l1.6 1.6M17.1 17.1l1.6 1.6M18.7 5.3l-1.6 1.6M6.9 17.1l-1.6 1.6"/>""",
    "cls_tool": """
        <path d="M14.7 6.3a4 4 0 0 0-5.4 5.4l-5.8 5.8a1.8 1.8 0 0 0 2.5 2.5l5.8-5.8a4 4 0 0 0 5.4-5.4l-2.3 2.3-2.5-.5-.5-2.5z"/>""",

    # Explorer Tree Disclosure (3)
    "exp_right": """
        <path d="M9 5.5 15.5 12 9 18.5" stroke-width="2.6"/>""",
    "exp_down": """
        <path d="M5.5 9 12 15.5 18.5 9" stroke-width="2.6"/>""",
    "exp_leaf": """
        <circle cx="12" cy="12" r="2.6" fill="#fff" stroke="none"/>""",

    # Extended Roblox Explorer Classes (13)
    "cls_lighting": """
        <circle cx="12" cy="12" r="4.5" fill="#fff" stroke="none"/>
        <path d="M12 2.5v2.4M12 19.1v2.4M2.5 12h2.4M19.1 12h2.4M5.3 5.3l1.7 1.7M17 17l1.7 1.7M18.7 5.3 17 7M7 17l-1.7 1.7"/>""",
    "cls_storage": """
        <rect x="3" y="4" width="18" height="4.8" rx="1.4"/>
        <path d="M4.8 8.8v9.4a2 2 0 0 0 2 2h10.4a2 2 0 0 0 2-2V8.8"/>
        <line x1="9.5" y1="13" x2="14.5" y2="13"/>""",
    "cls_starter": """
        <rect x="3.5" y="6.5" width="13.5" height="13.5" rx="2"/>
        <path d="M7.5 6.5V5a2 2 0 0 1 2-2H19a2 2 0 0 1 2 2v9.5a2 2 0 0 1-2 2h-2"/>
        <path d="M10.2 11v4.6M7.9 13.3h4.6"/>""",
    "cls_teams": """
        <line x1="5.5" y1="3.5" x2="5.5" y2="21"/>
        <path d="M5.5 4.5h12.5l-2.6 4.2 2.6 4.3H5.5z" fill="#fff" fill-opacity="0.22"/>""",
    "cls_chat": """
        <path d="M4 5.5a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H9.2L4.5 20.5V16.5H6a2 2 0 0 1-2-2z"/>
        <circle cx="8.8" cy="10" r="1.1" fill="#fff" stroke="none"/>
        <circle cx="12" cy="10" r="1.1" fill="#fff" stroke="none"/>
        <circle cx="15.2" cy="10" r="1.1" fill="#fff" stroke="none"/>""",
    "cls_camera": """
        <path d="M3.5 8.5a2 2 0 0 1 2-2H8l1.6-2h4.8L16 6.5h2.5a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z"/>
        <circle cx="12" cy="13" r="3.4"/>""",
    "cls_humanoid": """
        <circle cx="12" cy="5.5" r="2.6"/>
        <path d="M6.5 10.5h11"/>
        <path d="M12 8.5v6.5"/>
        <path d="M12 15l-3.2 5.5M12 15l3.2 5.5"/>""",
    "cls_value": """
        <path d="M4 7.5 12 3.5l8 4v9l-8 4-8-4z"/>
        <line x1="9.2" y1="10.2" x2="14.8" y2="10.2"/>
        <line x1="9.2" y1="13.8" x2="14.8" y2="13.8"/>
        <line x1="10.8" y1="8.2" x2="9.8" y2="15.8"/>
        <line x1="14.2" y1="8.2" x2="13.2" y2="15.8"/>""",
    "cls_vfx": """
        <path d="M12 2.8 14.3 9.7 21.2 12l-6.9 2.3L12 21.2l-2.3-6.9L2.8 12l6.9-2.3z" fill="#fff" fill-opacity="0.25"/>""",
    "cls_prompt": """
        <circle cx="12" cy="12" r="8"/>
        <circle cx="12" cy="12" r="3.2" fill="#fff" stroke="none"/>
        <path d="M12 2v2.5M12 19.5V22M2 12h2.5M19.5 12H22"/>""",
    "cls_anim": """
        <rect x="3.5" y="4.5" width="17" height="15" rx="2"/>
        <line x1="8" y1="4.5" x2="8" y2="19.5"/>
        <line x1="16" y1="4.5" x2="16" y2="19.5"/>
        <polygon points="10.5 9.2 14.8 12 10.5 14.8" fill="#fff" stroke="none"/>""",
    "cls_material": """
        <rect x="3.5" y="3.5" width="7.2" height="7.2" rx="1.6" fill="#fff" fill-opacity="0.35"/>
        <rect x="13.3" y="3.5" width="7.2" height="7.2" rx="1.6"/>
        <rect x="3.5" y="13.3" width="7.2" height="7.2" rx="1.6"/>
        <rect x="13.3" y="13.3" width="7.2" height="7.2" rx="1.6" fill="#fff" fill-opacity="0.35"/>""",
    "cls_coregui": """
        <path d="M12 3 4.5 6.2v5.6c0 4.6 3.1 8.1 7.5 9.4 4.4-1.3 7.5-4.8 7.5-9.4V6.2z"/>
        <path d="M9.5 12l2 2 3.8-4"/>""",
    "cls_accessory": """
        <path d="M5.5 14.5C5.5 10.1 8.4 6.5 12 6.5s6.5 3.6 6.5 8"/>
        <path d="M2.8 14.5h18.4c.5 0 .8.4.8.9 0 1.4-4.5 2.6-10 2.6s-10-1.2-10-2.6c0-.5.3-.9.8-.9z" fill="#fff" fill-opacity="0.28"/>
        <circle cx="12" cy="5.2" r="1.4" fill="#fff" stroke="none"/>""",
}


def svg_doc(body):
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" '
        'fill="none" stroke="#ffffff" stroke-width="2.15" stroke-linecap="round" stroke-linejoin="round">'
        f"{body}</svg>"
    )


def render_icons():
    import resvg_py

    os.makedirs(SVG_DIR, exist_ok=True)
    os.makedirs(ICON_DIR, exist_ok=True)
    h = hashlib.sha1()
    data = {}
    for name in sorted(SPY_ICONS.keys()):
        svg_path = os.path.join(SVG_DIR, name + ".svg")
        svg_text = svg_doc(SPY_ICONS[name])
        with open(svg_path, "w", encoding="utf-8") as f:
            f.write(svg_text)
        png_bytes = resvg_py.svg_to_bytes(svg_string=svg_text, width=ICON_PX, height=ICON_PX)
        png_path = os.path.join(ICON_DIR, name + ".png")
        with open(png_path, "wb") as f:
            f.write(png_bytes)
        h.update(name.encode())
        h.update(png_bytes)
        data[name] = base64.b64encode(png_bytes).decode("ascii")
    print(f"  icons   : {len(data)} rendered -> assets/spy_icons ({ICON_PX}x{ICON_PX})")
    return data, h.hexdigest()[:10]


def strip_luau_comments(src):
    out = []
    i = 0
    n = len(src)

    def match_long_bracket(pos):
        if pos >= n or src[pos] != "[":
            return None
        j = pos + 1
        while j < n and src[j] == "=":
            j += 1
        if j < n and src[j] == "[":
            return j - pos - 1
        return None

    while i < n:
        ch = src[i]
        if ch in ('"', "'"):
            quote = ch
            out.append(ch)
            i += 1
            while i < n:
                c = src[i]
                out.append(c)
                i += 1
                if c == "\\" and i < n:
                    out.append(src[i])
                    i += 1
                elif c == quote:
                    break
        elif ch == "[":
            eq = match_long_bracket(i)
            if eq is not None:
                close = "]" + ("=" * eq) + "]"
                end = src.find(close, i + eq + 2)
                if end == -1:
                    out.append(src[i:])
                    break
                out.append(src[i : end + len(close)])
                i = end + len(close)
            else:
                out.append(ch)
                i += 1
        elif ch == "-" and i + 1 < n and src[i + 1] == "-":
            eq = match_long_bracket(i + 2)
            if eq is not None:
                close = "]" + ("=" * eq) + "]"
                end = src.find(close, i + eq + 4)
                if end == -1:
                    break
                i = end + len(close)
            else:
                nl = src.find("\n", i + 2)
                if nl == -1:
                    break
                i = nl
        else:
            out.append(ch)
            i += 1

    cleaned = "".join(out)
    cleaned = re.sub(r"[ \t]+\n", "\n", cleaned)
    cleaned = re.sub(r"\n{3,}", "\n\n", cleaned).strip() + "\n"
    return cleaned


def count_luau_comments(src):
    count = 0
    i = 0
    n = len(src)

    def match_long_bracket(pos):
        if pos >= n or src[pos] != "[":
            return None
        j = pos + 1
        while j < n and src[j] == "=":
            j += 1
        if j < n and src[j] == "[":
            return j - pos - 1
        return None

    while i < n:
        ch = src[i]
        if ch in ('"', "'"):
            q = ch
            i += 1
            while i < n:
                c = src[i]
                i += 1
                if c == "\\" and i < n:
                    i += 1
                elif c == q:
                    break
        elif ch == "[":
            eq = match_long_bracket(i)
            if eq is not None:
                close = "]" + ("=" * eq) + "]"
                end = src.find(close, i + eq + 2)
                if end == -1:
                    break
                i = end + len(close)
            else:
                i += 1
        elif ch == "-" and i + 1 < n and src[i + 1] == "-":
            count += 1
            eq = match_long_bracket(i + 2)
            if eq is not None:
                close = "]" + ("=" * eq) + "]"
                end = src.find(close, i + eq + 4)
                if end == -1:
                    break
                i = end + len(close)
            else:
                nl = src.find("\n", i + 2)
                if nl == -1:
                    break
                i = nl
        else:
            i += 1
    return count


def build_spy():
    if not os.path.exists(SRC_FILE):
        sys.exit(f"source file missing: {SRC_FILE}")
    icons, version = render_icons()
    entries = ",\n".join(f'\t["{k}"] = "{v}"' for k, v in icons.items())
    block = f'local SPY_ICONS, SPY_ICON_VER = {{\n{entries}\n}}, "{version}"'

    with open(SRC_FILE, encoding="utf-8") as f:
        src = f.read()
    marker = re.compile(r"^local SPY_ICONS, SPY_ICON_VER = .*--@@SPY_ICONS@@$", re.M)
    if not marker.search(src):
        sys.exit("SPY_ICONS marker not found in src/SpyExplorer.lua")
    built = marker.sub(lambda _: block, src, count=1)
    built = strip_luau_comments(built)
    leftover = count_luau_comments(built)
    assert leftover == 0, f"Comment stripper left {leftover} comment(s)!"

    os.makedirs(os.path.dirname(OUT_FILE), exist_ok=True)
    with open(OUT_FILE, "w", encoding="utf-8", newline="\n") as f:
        f.write(built)
    print(f"  bundle  : dist/BlueSix_SpyExplorer.lua ({os.path.getsize(OUT_FILE) / 1024:.1f} KB), icon version {version}, comments: {leftover}")


if __name__ == "__main__":
    print("BlueSix SpyExplorer standalone build")
    build_spy()
    print("done.")
