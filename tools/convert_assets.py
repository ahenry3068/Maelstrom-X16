#!/usr/bin/env python3
"""Convert Maelstrom's Mac resource-fork assets into Commander X16 / VERA data.

Inputs (from the Maelstrom source tree, copied into ../orig):
    Maelstrom_Sprites   Mac resource fork with icl8/ICN# (32x32) and ics8/ics# (16x16) icons
    colortable.h        Maelstrom's 256-colour Mac palette
    init.cpp            ship velocity / thrust / shot origin tables

Outputs (into ../bin and ../src):
    bin/pal.bin     512 bytes, VERA palette (load to VRAM $1FA00)
    bin/rocks.s4    rock frames, 4bpp, palette bank ROCK_PAL_BANK (load to VRAM $00000)
    bin/spr8.bin    every other 32x32 frame, 8bpp, packed 8 per 8K bank (load to hiram bank 1)
    bin/thr8.bin    16x16 thrust frames, 8bpp, packed 32 per 8K bank (load after SPR8)
    bin/spans.bin   per-row opaque spans (left,right) of ship, rock, steel, mine, enemy, nova, vortex frames
    bin/sprvram.bin shots, status icons, explosion (4bpp, bank 14), shield: VRAM $0D200-$0FFFF
    bin/sndfull.bin all 35 sounds, signed 8-bit PCM at 11063 Hz (hiram from bank 64, needs 1 MB+)
    bin/sndlite.bin the most important sounds at 5722 Hz (hiram banks 59-63, fits 512 KB)
    bin/NAME.til    title images as 8bpp 8x8 tiles; NAME.pal their colours (logo, gameover, zap)
    bin/NAME.spr    splash and About pages as 64x64 4bpp sprite blocks; NAME.pal their colours
    bin/about2x.bin About page 2's spinning rock frames and icons
    bin/intro.bin   the intro picture shrunk to a 320x240 8bpp bitmap; intro.pal its colours
    bin/font.bin    Geneva 9 bold in 8x16 cells (ASCII, reverse video, box lines, stars)
    src/assets.p8   generated Prog8 constants and tables
    report.txt      colour statistics per sprite set

Palette layout (VERA indices):
    0           black: background and sprite transparency
    1           white (text)
    2..         star colours, then every colour used by 8bpp sprites
    240..255    4bpp bank 15: rock colours (index 240 itself unused: nibble 0 = transparent)
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from macres import MacResource  # noqa: E402
from nfnt import NFNT  # noqa: E402

ROOT = os.path.dirname(HERE)
ORIG = os.path.join(ROOT, "orig")
BIN = os.path.join(ROOT, "bin")
SRC = os.path.join(ROOT, "src")

# (name, base resource id, frame count, small?) -- straight from init.cpp LoadSprite calls
ROCK_SETS = [("ROCK1", 500, 60, False), ("ROCK2", 400, 40, False), ("ROCK3", 300, 20, True)]
SETS8 = [
    ("SHIP", 200, 48), ("EXPLO", 600, 12),
    ("MULT2", 2000, 1), ("MULT3", 2002, 1), ("MULT4", 2004, 1), ("MULT5", 2006, 1),
    ("STEEL", 700, 40), ("PRIZE", 800, 30), ("BONUS", 900, 10), ("POINT", 1000, 6),
    ("VORTEX", 1100, 10), ("MINE", 1200, 40), ("SHIELD", 1300, 2), ("NOVA", 1400, 18),
    ("SHIPEXP", 1500, 21), ("SHRAP1", 1800, 50), ("SHRAP2", 1900, 42), ("DAMAGED", 1600, 10),
    ("ENEMY1", 1700, 40), ("ENEMY2", 2100, 40),
]
SETS8_SMALL = [("THRUST1", 400, 48), ("THRUST2", 500, 48)]
STAR_MAC = [0xEB, 0xEC, 0xED, 0xEE, 0xEF, 0xD9, 0xDA, 0xDB, 0xDC, 0xDD,
            0xE4, 0xE5, 0xE6, 0xE7, 0xE8, 0xF7, 0xF8, 0xF9, 0xFA, 0xFB]
ROCK_PAL_BANK = 15
# status-bar icons (Maelstrom_Icon#N.cicn, 8x8 Mac-palette pixels + mask), resident 8bpp 8x8 sprites
ICONS = [(128, "ICON_GUNS", 0xD280), (129, "ICON_BRAKES", 0xD2C0), (130, "ICON_MULT2", 0xD300),
         (131, "ICON_MULT3", 0xD340), (132, "ICON_MULT4", 0xD380), (134, "ICON_MULT5", 0xD3C0),
         (133, "ICON_LUCK", 0xFE00), (135, "ICON_TRIPLE", 0xFE40), (136, "ICON_LONG", 0xFE80)]
EXPLO_PAL_BANK = 14
SPRVRAM_BASE = 0xD200
# Mac colours of the 4x4 shot bitmaps (player.cpp gPlayerShotColors / gEnemyShotColors)
PLAYER_SHOT = [0xF0,0xCC,0xCC,0xF0, 0xCC,0x96,0xC6,0xCC, 0xCC,0xC6,0xC6,0xCC, 0xF0,0xCC,0xCC,0xF0]
ENEMY_SHOT = [0xDC,0xDA,0xDA,0xDC, 0xDA,0x17,0x23,0xDA, 0xDA,0x23,0x23,0xDA, 0xDC,0xDA,0xDA,0xDC]
# status-bar colours: name -> 8-bit RGB (ourGrey is 30000>>8,30000>>8,0xFF in game.cpp)
UI_COLORS = [('GREY', (117,117,255)), ('DKGREY', (85,85,85)), ('RED', (255,0,0)), ('GREEN', (0,204,0)), ('YELLOW', (255,255,0)), ('MIDGREY', (117,117,117))]
HIRAM_FIRST_BANK = 1
# sound: VERA PCM rate register values and the sample rates they give (48828.125 * r / 128)
SND_FULL_RATE_REG = 29
SND_LITE_RATE_REG = 15
SND_FULL_BANK = 64          # needs 1 MB+ of banked RAM
SND_LITE_BANK = 60          # banks 60-63 on a 512 KB machine
SND_LITE_BYTES = 4 * 8192
SND_FIRST_ID = 100
# title images: (resource id, output name, screen column, screen row) -- tile-aligned placement
IMAGES = [(129, "logo", 9, 7), (128, "gameover", 21, 16), (102, "zap", 23, 26)]
# full-size pictures as 64x64 4bpp sprite blocks (palette bank 14): (id, name, mask rect or None)
BLOCK_PICTURES = [(999, "splash", None), (133, "about1", None), (134, "about2", None),
                  (135, "about3", (166, 282, 338, 62))]   # page 3: the original blanks its port credit here
BLOCK_PAL_BANK = 14
ABOUT_ROCK_STEP = 5          # page 2's spinning rock uses every 5th big-rock frame
# page 2 icons, in the original's order: shield, brakes / long, triple / guns, luck
ABOUT_ICONS = [137, 129, 136, 135, 128, 133]
IMAGE_PAL_FIRST = 8          # palette slots 8..223 hold an image's colours while it is shown (after the UI colours)
IMAGE_PAL_LAST = 223
# X16 keynum names (x16-rom inc/keycode.inc), shown on the controls screen
KEY_NAMES = {1: "Backtick", 2: "1", 3: "2", 4: "3", 5: "4", 6: "5", 7: "6", 8: "7", 9: "8", 10: "9", 11: "0",
    12: "-", 13: "=", 15: "Backspace", 16: "Tab", 17: "Q", 18: "W", 19: "E", 20: "R", 21: "T", 22: "Y",
    23: "U", 24: "I", 25: "O", 26: "P", 27: "[", 28: "]", 29: "Backslash", 30: "Caps Lock", 31: "A", 32: "S",
    33: "D", 34: "F", 35: "G", 36: "H", 37: "J", 38: "K", 39: "L", 40: ";", 41: "'", 43: "Return",
    44: "Left Shift", 46: "Z", 47: "X", 48: "C", 49: "V", 50: "B", 51: "N", 52: "M", 53: ",", 54: ".",
    55: "/", 57: "Right Shift", 58: "Left Ctrl", 59: "Left Gui", 60: "Left Alt", 61: "Space",
    62: "Right Alt", 63: "Right Gui", 64: "Right Ctrl", 65: "Menu", 75: "Insert", 76: "Delete",
    79: "Left Arrow", 80: "Home", 81: "End", 83: "Up Arrow", 84: "Down Arrow", 85: "Page Up",
    86: "Page Down", 89: "Right Arrow", 90: "Num Lock", 91: "Keypad 7", 92: "Keypad 4", 93: "Keypad 1",
    95: "Keypad /", 96: "Keypad 8", 97: "Keypad 5", 98: "Keypad 2", 99: "Keypad 0", 100: "Keypad *",
    101: "Keypad 9", 102: "Keypad 6", 103: "Keypad 3", 104: "Keypad .", 105: "Keypad -", 106: "Keypad +",
    108: "Keypad Enter", 110: "Esc", 112: "F1", 113: "F2", 114: "F3", 115: "F4", 116: "F5", 117: "F6",
    118: "F7", 119: "F8", 120: "F9", 121: "F10", 122: "F11", 123: "F12", 124: "Print Screen",
    125: "Scroll Lock", 126: "Pause"}
SND_LAST_ID = 136
# lite set, most important first (Maelstrom_Globals.h ids)
SND_LITE_ORDER = [100, 102, 104, 105, 132, 108, 109, 114, 112, 120, 121, 116, 107, 128, 119, 111, 124, 126, 101,
                  106, 122, 123, 118, 125, 135, 134, 115, 127, 113, 103]


def load_palette():
    txt = open(os.path.join(ORIG, "colortable.h")).read()
    ents = re.findall(r"\{ 0x(..), 0x(..), 0x(..), 0x..\ }", txt)[:256]
    assert len(ents) == 256
    return [tuple(int(v, 16) for v in e) for e in ents]


def q12(rgb):
    """8-bit RGB -> VERA 4-bit-per-channel, rounded."""
    return tuple(min(15, (v + 8) // 17) for v in rgb)


def read_frame(res, base, i, small):
    w = 16 if small else 32
    img = res.get("ics8" if small else "icl8", base + i)
    msk = res.get("ics#" if small else "ICN#", base + i)[(32 if small else 128):]
    px = []
    for p in range(w * w):
        opaque = (msk[p // 8] >> (7 - p % 8)) & 1
        px.append(img[p] if opaque else None)
    return w, px


def hit_rect(frames, w):
    """Union of opaque pixels over all frames, same as LoadSprite()."""
    l, t, r, b = w, w, 0, 0
    for px in frames:
        for p, v in enumerate(px):
            if v is not None:
                x, y = p % w, p // w
                l, t, r, b = min(l, x), min(t, y), max(r, x), max(b, y)
    return l, t, r, b


def reduce_colours(pixels_rgb, n):
    """Pick n 12-bit colours for a list of 8-bit RGB pixels (median cut, count weighted).
    Returns (palette list of 12-bit tuples, dict 8-bit rgb -> palette index 0..n-1)."""
    from collections import Counter
    counts = Counter(pixels_rgb)
    boxes = [list(counts.items())]
    while len(boxes) < n:
        # split the box with the largest weighted channel range
        best, best_score = None, -1
        for bi, box in enumerate(boxes):
            if len(box) < 2:
                continue
            for ch in range(3):
                vals = [c[ch] for c, _ in box]
                score = (max(vals) - min(vals)) * sum(w for _, w in box)
                if score > best_score:
                    best, best_score, best_ch = bi, score, ch
        if best is None:
            break
        box = sorted(boxes.pop(best), key=lambda cw: cw[0][best_ch])
        total = sum(w for _, w in box)
        acc, cut = 0, 1
        for i, (_, w) in enumerate(box):
            acc += w
            if acc >= total / 2:
                cut = max(1, min(len(box) - 1, i + 1))
                break
        boxes += [box[:cut], box[cut:]]
    pal, mapping = [], {}
    for box in boxes:
        total = sum(w for _, w in box)
        avg = tuple(sum(c[ch] * w for c, w in box) / total for ch in range(3))
        pal.append(q12(tuple(int(round(v)) for v in avg)))
        for c, _ in box:
            mapping[c] = len(pal) - 1
    return pal, mapping


def spans(px, w):
    """64 bytes: for each of 32 rows the leftmost and rightmost opaque x, or (255, 0) if empty."""
    out = bytearray()
    for y in range(32):
        xs = [x for x in range(w) if y < w and px[y * w + x] is not None]
        out += bytes([min(xs), max(xs)]) if xs else bytes([255, 0])
    return out


def read_sounds(path):
    """Mac 'snd ' resources -> {id: (rate_hz, bytes of unsigned 8-bit samples)}."""
    import struct
    res = MacResource(open(path, "rb").read())
    out = {}
    for (t, rid), d in res.res.items():
        if t != "snd ":
            continue
        (ver,) = struct.unpack(">H", d[0:2])
        p = 2
        if ver == 1:
            (nt,) = struct.unpack(">H", d[p:p + 2])
            p += 2 + nt * 6
        else:
            p += 2
        _ncmd, _cmd, _p1, off = struct.unpack(">HHHI", d[p:p + 10])
        _so, n, rate, _ls, _le = struct.unpack(">IIIII", d[off:off + 20])
        data = d[off + 22:off + 22 + n]
        out[rid] = (rate / 65536.0, data)
    return out


def resample_signed(data, src_hz, dst_hz):
    """Linear resample unsigned 8-bit samples, return signed 8-bit (two's complement) bytes."""
    n_out = int(len(data) * dst_hz / src_hz)
    out = bytearray(n_out)
    for i in range(n_out):
        pos = i * src_hz / dst_hz
        a = int(pos)
        f = pos - a
        s0 = data[min(a, len(data) - 1)]
        s1 = data[min(a + 1, len(data) - 1)]
        v = int(round(s0 + (s1 - s0) * f)) - 128
        out[i] = v & 0xFF
    return bytes(out)


def pack_sounds(sounds, ids, dst_hz, first_bank, limit=None):
    """Concatenate resampled sounds into one hiram blob; return (blob, {id: (bank, addr, len)})."""
    blob = bytearray()
    table = {}
    for rid in ids:
        src_hz, data = sounds[rid]
        pcm = resample_signed(data, src_hz, dst_hz)
        if limit is not None and len(blob) + len(pcm) > limit:
            continue
        off = len(blob)
        table[rid] = (first_bank + off // 8192, 0xA000 + off % 8192, len(pcm))
        blob += pcm
    return bytes(blob), table


def convert_image(path, pal_first, pal_last):
    """8-bit BMP -> (tiles bytes for 8x8 8bpp tiles row-major, palette bytes, w_tiles, h_tiles).
    Colour 0 stays transparent black; every other colour gets a slot from pal_first."""
    from PIL import Image
    im = Image.open(path).convert("RGB")
    w, h = im.size
    wt, ht = (w + 7) // 8, (h + 7) // 8
    px = [im.getpixel((i % w, i // w)) for i in range(w * h)]
    nslots = pal_last - pal_first + 1
    opaque = [c for c in px if q12(c) != (0, 0, 0)]
    distinct = sorted({q12(c) for c in opaque})
    if len(distinct) <= nslots:
        pal = distinct
        idx_of = {c: i for i, c in enumerate(pal)}
        lookup = lambda c: idx_of[q12(c)]
    else:
        pal, mapping = reduce_colours(opaque, nslots)
        lookup = lambda c: mapping[c]
    tiles = bytearray()
    for ty in range(ht):
        for tx in range(wt):
            for y in range(8):
                for x in range(8):
                    X, Y = tx * 8 + x, ty * 8 + y
                    if X >= w or Y >= h:
                        tiles.append(0)
                        continue
                    c = px[Y * w + X]
                    tiles.append(0 if q12(c) == (0, 0, 0) else pal_first + lookup(c))
    palb = bytearray()
    for r, g, b in pal:
        palb += bytes([(g << 4) | b, r])
    return bytes(tiles), bytes(palb), wt, ht, len(pal)


def to_screencodes(text):
    """ASCII -> X16 upper/graphics charset screen codes (letters shown as capitals)."""
    out = bytearray()
    for ch in text.upper():
        o = ord(ch)
        if 0x41 <= o <= 0x5A:
            out.append(o - 0x40)
        elif 0x20 <= o <= 0x3F:
            out.append(o)
        else:
            out.append(0x20)
    return bytes(out)


def convert_blocks(path, mask_rect):
    """Picture -> (block data, palette bytes, cols, rows, block map). 64x64 4bpp blocks in
    reading order, all-black blocks left out (map entry 255). Colour 0 = black."""
    from PIL import Image
    im = Image.open(path).convert("RGB")
    if mask_rect:
        x0, y0, w0, h0 = mask_rect
        for yy in range(y0, y0 + h0):
            for xx in range(x0, x0 + w0):
                im.putpixel((xx, yy), (0, 0, 0))
    w, h = im.size
    cols, rows = (w + 63) // 64, (h + 63) // 64
    colours = sorted({q12(im.getpixel((x, y))) for x in range(w) for y in range(h)} - {(0, 0, 0)})
    if len(colours) > 15:
        sys.exit(f"{path}: {len(colours)} colours, too many for 4bpp")
    nib = {c: i + 1 for i, c in enumerate(colours)}
    data = bytearray()
    bmap = []
    for by in range(rows):
        for bx in range(cols):
            blk = bytearray()
            for y in range(64):
                for x in range(0, 64, 2):
                    v = []
                    for dx in (0, 1):
                        X, Y = bx * 64 + x + dx, by * 64 + y
                        c = q12(im.getpixel((X, Y))) if X < w and Y < h else (0, 0, 0)
                        v.append(0 if c == (0, 0, 0) else nib[c])
                    blk.append((v[0] << 4) | v[1])
            if any(blk):
                bmap.append(len(data) // 2048)
                data += blk
            else:
                bmap.append(255)
    palb = bytearray()
    for r, g, b in colours:
        palb += bytes([(g << 4) | b, r])
    return bytes(data), bytes(palb), cols, rows, bmap


def convert_bitmap_320(path, pal_first, pal_last):
    """Picture shrunk to 320x240 (8bpp bitmap) with its own palette from slot pal_first."""
    from PIL import Image
    im = Image.open(path).convert("RGB").resize((320, 240), Image.LANCZOS)
    n = pal_last - pal_first + 1
    q = im.quantize(colors=n, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    pal = q.getpalette()[:n * 3]
    used = sorted(set(q.getpixel((x, y)) for x in range(320) for y in range(240)))
    remap = {}
    palb = bytearray()
    for k, idx in enumerate(used):
        r, g, b = q12(tuple(pal[idx * 3:idx * 3 + 3]))
        remap[idx] = pal_first + k
        palb += bytes([(g << 4) | b, r])
    data = bytes(remap[q.getpixel((x, y))] for y in range(240) for x in range(320))
    return data, bytes(palb), len(used)


# character codes of the 8x16 text font (bin/font.bin); 32-126 ASCII, +128 the same in reverse video
FONT_CODES = {"BOX_TL": 1, "BOX_TR": 2, "BOX_BL": 3, "BOX_BR": 4, "BOX_H": 5, "BOX_V": 6, "BLOCK": 7,
              "LINE_BOTTOM": 8, "STAR0": 16}


def make_font(fonts_path):
    """Geneva 9 in the original's bold (drawn twice, one pixel apart) in 8x16 cells -> 4096 bytes."""
    import random
    res = MacResource(open(fonts_path, "rb").read())
    f = NFNT(res.get("NFNT", 3736))            # Geneva 9 (FOND 3)
    top = 2                                     # rows 2..13 hold the 12-row font
    cells = [[[0] * 8 for _ in range(16)] for _ in range(256)]
    for ch in range(32, 127):
        g = f.glyph(ch)
        if g is None:
            continue
        rows, _w, _off = g
        iw = len(rows[0])
        bold = iw + 1 <= 7                     # wider ones keep the plain shape so they fit the cell
        ink_w = iw + 1 if bold else iw
        x0 = max(0, (7 - ink_w) // 2)
        for y in range(f.fRectHeight):
            for x in range(iw):
                if rows[y][x]:
                    for d in ((0, 1) if bold else (0,)):
                        xx = x0 + x + d
                        if xx < 8:
                            cells[ch][top + y][xx] = 1
        # reverse video for key caps: rows 1-14 filled, the letter cut out
        for y in range(16):
            for x in range(8):
                cells[ch + 128][y][x] = (1 - cells[ch][y][x]) if 1 <= y <= 14 else 0
    c = FONT_CODES
    for x in range(8):
        cells[c["BOX_H"]][7][x] = 1
        cells[c["LINE_BOTTOM"]][15][x] = 1
    for y in range(16):
        cells[c["BOX_V"]][y][3] = 1
    for x in range(3, 8):
        cells[c["BOX_TL"]][7][x] = 1
        cells[c["BOX_BL"]][7][x] = 1
    for x in range(0, 4):
        cells[c["BOX_TR"]][7][x] = 1
        cells[c["BOX_BR"]][7][x] = 1
    for y in range(7, 16):
        cells[c["BOX_TL"]][y][3] = 1
        cells[c["BOX_TR"]][y][3] = 1
    for y in range(0, 8):
        cells[c["BOX_BL"]][y][3] = 1
        cells[c["BOX_BR"]][y][3] = 1
    for y in range(3, 13):
        for x in range(0, 7):
            cells[c["BLOCK"]][y][x] = 1
    rnd = random.Random(1992)
    for k in range(16):
        cells[c["STAR0"] + k][rnd.randrange(16)][rnd.randrange(8)] = 1
    out = bytearray()
    for cell in cells:
        for row in cell:
            out.append(sum(b << (7 - i) for i, b in enumerate(row)))
    return bytes(out)


def parse_table(src, name):
    """Parse `name[i].h = expr;` / `.v` assignments from init.cpp into a list of (h, v)."""
    hs, vs = {}, {}
    for idx, comp, expr in re.findall(name + r"\[(\d+)\]\.([hv])\s*=\s*([^;]+);", src):
        val = eval(expr.replace("SCALE_FACTOR", "16").replace("xx", "30"), {"__builtins__": {}})
        (hs if comp == "h" else vs)[int(idx)] = val
    n = max(hs) + 1
    return [(hs[i], vs[i]) for i in range(n)]


def p8_array(kind, name, values, per_line=16):
    lines = []
    for i in range(0, len(values), per_line):
        lines.append("        " + ", ".join(str(v) for v in values[i:i + per_line]))
    return f"    {kind}[{len(values)}] {name} = [\n" + ",\n".join(lines) + "\n    ]\n"


def main():
    os.makedirs(BIN, exist_ok=True)
    os.makedirs(SRC, exist_ok=True)
    mac = load_palette()
    res = MacResource(open(os.path.join(ORIG, "Maelstrom_Sprites"), "rb").read())
    report = []

    # ---- read all frames
    rock_frames = {n: [read_frame(res, b, i, s)[1] for i in range(c)] for n, b, c, s in ROCK_SETS}
    big8 = {n: [read_frame(res, b, i, False)[1] for i in range(c)] for n, b, c in SETS8}
    small8 = {n: [read_frame(res, b, i, True)[1] for i in range(c)] for n, b, c in SETS8_SMALL}

    # ---- palette: 4bpp rock bank
    rock_cols = sorted({q12(mac[v]) for fr in rock_frames.values() for px in fr for v in px if v is not None})
    if len(rock_cols) > 15:
        sys.exit(f"rock sets use {len(rock_cols)} colours, more than 15: cannot be 4bpp")
    rock_nib = {c: i + 1 for i, c in enumerate(rock_cols)}

    # ---- palette: everything else in slots 1..(ROCK_PAL_BANK*16-1)
    vera = [None] * 256
    vera[0] = (0, 0, 0)
    vera[1] = (15, 15, 15)
    slot_of = {(15, 15, 15): 1}
    nxt = 2

    def need(c):
        nonlocal nxt
        if c not in slot_of:
            if nxt >= EXPLO_PAL_BANK * 16:
                sys.exit("palette overflow: too many distinct 8bpp colours")
            slot_of[c] = nxt
            vera[nxt] = c
            nxt += 1
        return slot_of[c]

    ui_slots = {name: need(q12(rgb)) for name, rgb in UI_COLORS}
    star_slots = [need(q12(mac[m])) for m in STAR_MAC]
    for m in PLAYER_SHOT + ENEMY_SHOT:
        need(q12(mac[m]))
    used8 = sorted({v for d in (big8, small8) for fr in d.values() for px in fr for v in px if v is not None})
    icon_px = {}
    for cid, name, _a in ICONS:
        raw = open(os.path.join(ORIG, f"Maelstrom_Icon#{cid}.cicn"), "rb").read()
        w = (raw[0] << 8) | raw[1]
        h = (raw[2] << 8) | raw[3]
        assert w == 8 and h == 8, name
        pix = raw[4:4 + 64]
        msk = raw[4 + 64:4 + 64 + 8]
        icon_px[name] = [pix[i] if (msk[i // 8] >> (7 - i % 8)) & 1 else None for i in range(64)]
        used8 = sorted(set(used8) | {v for v in icon_px[name] if v is not None})
    for m in used8:
        need(q12(mac[m]))
    for c, nib in rock_nib.items():
        vera[ROCK_PAL_BANK * 16 + nib] = c
    # explosion: 23 colours, reduced to 15 for a 4bpp bank so all 12 frames can stay in VRAM
    explo_frames = big8["EXPLO"]
    explo_pal, explo_map = reduce_colours([mac[v] for px in explo_frames for v in px if v is not None], 15)
    for i, c in enumerate(explo_pal):
        vera[EXPLO_PAL_BANK * 16 + 1 + i] = c
    for i in range(256):
        if vera[i] is None:
            vera[i] = (0, 0, 0)
    with open(os.path.join(BIN, "pal.bin"), "wb") as f:
        for r, g, b in vera:
            f.write(bytes([(g << 4) | b, r]))
    report.append(f"palette: {nxt} slots used below the 4bpp banks, explosion bank {EXPLO_PAL_BANK} uses {len(explo_pal)}, rock bank {ROCK_PAL_BANK} uses {len(rock_cols)} colours")

    # ---- rocks, 4bpp, into VRAM
    vram_off = 0
    rock_info = {}
    with open(os.path.join(BIN, "rocks.s4"), "wb") as f:
        for name, _b, cnt, small in ROCK_SETS:
            w = 16 if small else 32
            rock_info[name] = (vram_off, cnt, w, hit_rect(rock_frames[name], w))
            for px in rock_frames[name]:
                out = bytearray()
                for p in range(0, w * w, 2):
                    a, b = px[p], px[p + 1]
                    na = 0 if a is None else rock_nib[q12(mac[a])]
                    nb = 0 if b is None else rock_nib[q12(mac[b])]
                    out.append((na << 4) | nb)
                f.write(out)
                vram_off += len(out)
    rocks_end = vram_off
    report.append(f"rocks.s4: {rocks_end} bytes of VRAM ($00000-${rocks_end - 1:05X})")

    def to8(v):
        return 0 if v is None else slot_of[q12(mac[v])]

    # ---- 32x32 8bpp sets, packed contiguously into hiram (8 frames per bank)
    info8 = {}
    gframe = 0
    with open(os.path.join(BIN, "spr8.bin"), "wb") as f:
        for name, _b, cnt in SETS8:
            info8[name] = (gframe, cnt, hit_rect(big8[name], 32))
            for px in big8[name]:
                f.write(bytes(to8(v) for v in px))
            gframe += cnt
    big_total = gframe
    thr_bank = HIRAM_FIRST_BANK + (big_total * 1024 + 8191) // 8192
    info16 = {}
    sframe = 0
    with open(os.path.join(BIN, "thr8.bin"), "wb") as f:
        for name, _b, cnt in SETS8_SMALL:
            info16[name] = (sframe, cnt)
            for px in small8[name]:
                f.write(bytes(to8(v) for v in px))
            sframe += cnt
    thr_last = thr_bank + (sframe * 256 - 1) // 8192
    last_bank = thr_last

    # ---- collision spans for ship and rocks, in hiram after the thrust frames
    span_bank = last_bank + 1
    span_sets = [("SHIP", big8["SHIP"], 32), ("ROCK1", rock_frames["ROCK1"], 32),
                 ("ROCK2", rock_frames["ROCK2"], 32), ("ROCK3", rock_frames["ROCK3"], 16),
                 ("STEEL", big8["STEEL"], 32), ("MINE", big8["MINE"], 32), ("ENEMY1", big8["ENEMY1"], 32),
                 ("ENEMY2", big8["ENEMY2"], 32), ("NOVA", big8["NOVA"], 32), ("VORTEX", big8["VORTEX"], 32)]
    span_first = {}
    nspan = 0
    with open(os.path.join(BIN, "spans.bin"), "wb") as f:
        for name, frames, w in span_sets:
            span_first[name] = nspan
            for px in frames:
                f.write(spans(px, w))
                nspan += 1
    last_bank = span_bank + (nspan * 64 - 1) // 8192
    report.append(f"spans.bin: {nspan} frames x 64 bytes, hiram banks {span_bank}-{last_bank}")

    # ---- resident sprite VRAM block at SPRVRAM_BASE: shots, (ship/thrust slots), explosion, shield
    lay = {"PSHOT": 0xD200, "ESHOT": 0xD240, "EXPLO": 0xDE00, "SHIELD": 0xF600}
    for _cid, name, addr in ICONS:
        lay[name] = addr
    blk = bytearray(0x10000 - SPRVRAM_BASE)

    def put(addr, data):
        blk[addr - SPRVRAM_BASE:addr - SPRVRAM_BASE + len(data)] = data

    for key, cols in (("PSHOT", PLAYER_SHOT), ("ESHOT", ENEMY_SHOT)):
        sh = bytearray(64)
        for y in range(4):
            for x in range(4):
                sh[y * 8 + x] = slot_of[q12(mac[cols[y * 4 + x]])]
        put(lay[key], sh)
    ex = bytearray()
    for px in explo_frames:
        for p in range(0, 1024, 2):
            na = 0 if px[p] is None else explo_map[mac[px[p]]] + 1
            nb = 0 if px[p + 1] is None else explo_map[mac[px[p + 1]]] + 1
            ex.append((na << 4) | nb)
    put(lay["EXPLO"], ex)
    put(lay["SHIELD"], bytes(to8(v) for px in big8["SHIELD"] for v in px))
    for _cid, name, addr in ICONS:
        put(addr, bytes(to8(v) for v in icon_px[name]))
    with open(os.path.join(BIN, "sprvram.bin"), "wb") as f:
        f.write(blk)
    report.append(f"sprvram.bin: VRAM ${SPRVRAM_BASE:05X}-$0FFFF (shots, status icons, explosion 4bpp, shield)")

    # ---- title images: tiles (load after tile 0) and palette (load to palette slot IMAGE_PAL_FIRST)
    image_info = []
    for rid, name, col, row in IMAGES:
        tiles, palb, wt, ht, npal = convert_image(os.path.join(ORIG, f"Maelstrom_Titles#{rid}.bmp"),
                                                  IMAGE_PAL_FIRST, IMAGE_PAL_LAST)
        with open(os.path.join(BIN, f"{name}.til"), "wb") as f:
            f.write(tiles)
        with open(os.path.join(BIN, f"{name}.pal"), "wb") as f:
            f.write(palb)
        image_info.append((name, col, row, wt, ht))
        report.append(f"{name}.til/.pal: {wt}x{ht} tiles, {len(tiles)} bytes, {npal} colours")

    # ---- full-size pictures as sprite blocks, page 2 extras, intro bitmap
    block_info = []
    for rid, name, mask in BLOCK_PICTURES:
        data, palb, cols, rows, bmap = convert_blocks(os.path.join(ORIG, f"Maelstrom_Titles#{rid}.bmp"), mask)
        with open(os.path.join(BIN, f"{name}.spr"), "wb") as f:
            f.write(data)
        with open(os.path.join(BIN, f"{name}.pal"), "wb") as f:
            f.write(palb)
        block_info.append((name, cols, rows, bmap, len(data)))
        report.append(f"{name}.spr/.pal: {cols}x{rows} blocks, {len(data) // 2048} used, {len(data)} bytes, {len(palb) // 2} colours")
    # page 2: a spinning rock (every ABOUT_ROCK_STEP-th big-rock frame, rock palette) and six icons
    a2_end = [b for b in block_info if b[0] == "about2"][0][4]
    ex = bytearray()
    rock_sel = list(range(0, len(rock_frames["ROCK1"]), ABOUT_ROCK_STEP))
    for k in rock_sel:
        px = rock_frames["ROCK1"][k]
        for p in range(0, 1024, 2):
            na = 0 if px[p] is None else rock_nib[q12(mac[px[p]])]
            nb = 0 if px[p + 1] is None else rock_nib[q12(mac[px[p + 1]])]
            ex.append((na << 4) | nb)
    a2_icons = len(ex)
    for cid in ABOUT_ICONS:
        raw = open(os.path.join(ORIG, f"Maelstrom_Icon#{cid}.cicn"), "rb").read()
        pix, msk = raw[4:68], raw[68:76]
        ex += bytes(to8(pix[i] if (msk[i // 8] >> (7 - i % 8)) & 1 else None) for i in range(64))
    with open(os.path.join(BIN, "about2x.bin"), "wb") as f:
        f.write(ex)
    a2x_vram = a2_end
    a2_slots = (a2x_vram + len(ex) + 1023) & ~1023
    report.append(f"about2x.bin: {len(rock_sel)} rock frames + 6 icons at VRAM ${a2x_vram:05X}, object frames from ${a2_slots:05X}")
    data, palb, ncol = convert_bitmap_320(os.path.join(ORIG, "Maelstrom_Titles#130.bmp"), IMAGE_PAL_FIRST, 223)
    with open(os.path.join(BIN, "intro.bin"), "wb") as f:
        f.write(data)
    with open(os.path.join(BIN, "intro.pal"), "wb") as f:
        f.write(palb)
    report.append(f"intro.bin/.pal: 320x240 8bpp, {ncol} colours")

    # ---- the text font
    with open(os.path.join(BIN, "font.bin"), "wb") as f:
        f.write(make_font(os.path.join(ORIG, "Maelstrom_Fonts")))
    report.append("font.bin: Geneva 9 bold in 8x16 cells, 4096 bytes")

    # ---- default high scores from the original Maelstrom-Scores file
    import struct
    sc = open(os.path.join(ORIG, "Maelstrom-Scores"), "rb").read()
    default_scores = []
    for i in range(10):
        e = sc[i * 28:(i + 1) * 28]
        nm = e[:20].split(b"\0")[0].decode("latin1")[:15]
        wave, score = struct.unpack(">II", e[20:28])
        default_scores.append((nm, wave, score))

    # ---- sounds: full set (1 MB+ machines) and lite set (512 KB)
    sounds = read_sounds(os.path.join(ORIG, "Maelstrom_Sounds"))
    full_hz = 48828.125 * SND_FULL_RATE_REG / 128
    lite_hz = 48828.125 * SND_LITE_RATE_REG / 128
    full_blob, full_tab = pack_sounds(sounds, sorted(sounds), full_hz, SND_FULL_BANK)
    lite_blob, lite_tab = pack_sounds(sounds, SND_LITE_ORDER, lite_hz, SND_LITE_BANK, SND_LITE_BYTES)
    with open(os.path.join(BIN, "sndfull.bin"), "wb") as f:
        f.write(full_blob)
    with open(os.path.join(BIN, "sndlite.bin"), "wb") as f:
        f.write(lite_blob)
    full_last = SND_FULL_BANK + (len(full_blob) - 1) // 8192
    report.append(f"sndfull.bin: {len(sounds)} sounds, {len(full_blob)} bytes at {full_hz:.0f} Hz, hiram banks {SND_FULL_BANK}-{full_last}")
    report.append(f"sndlite.bin: {len(lite_tab)} sounds, {len(lite_blob)} bytes at {lite_hz:.0f} Hz, hiram banks {SND_LITE_BANK}-{SND_LITE_BANK + (len(lite_blob) - 1) // 8192}")
    report.append("  lite ids: " + " ".join(str(i) for i in lite_tab))
    report.append(f"spr8.bin: {big_total} frames, {big_total} KB, hiram banks {HIRAM_FIRST_BANK}-{thr_bank - 1}")
    report.append(f"thr8.bin: {sframe} frames, {sframe * 256} bytes, hiram banks {thr_bank}-{thr_last}")
    report.append("")
    report.append("per-set colours (12-bit distinct):")
    for name, fr in list(rock_frames.items()) + list(big8.items()) + list(small8.items()):
        cols = {q12(mac[v]) for px in fr for v in px if v is not None}
        report.append(f"  {name:8} frames={len(fr):3} colours={len(cols):3}")

    # ---- tables from init.cpp
    init_src = open(os.path.join(ORIG, "init.cpp")).read()
    vel = parse_table(init_src, "gVelocityTable")
    thr = parse_table(init_src, "gThrustOrigins")
    shot = parse_table(init_src, "gShotOrigins")
    assert len(vel) == len(thr) == len(shot) == 48

    # ---- generated Prog8 source
    o = []
    o.append("; GENERATED by tools/convert_assets.py -- do not edit by hand\n")
    o.append("assets {\n    %option ignore_unused\n")
    o.append(f"    const ubyte HIRAM_FIRST = {HIRAM_FIRST_BANK}\n")
    o.append(f"    const ubyte THRUST_BANK = {thr_bank}\n")
    o.append(f"    const ubyte LAST_BANK = {last_bank}\n")
    o.append(f"    const uword ROCKS_VRAM_END = ${rocks_end:04x}\n")
    o.append(f"    const ubyte ROCK_PAL_BANK = {ROCK_PAL_BANK}\n")
    o.append(f"    const ubyte EXPLO_PAL_BANK = {EXPLO_PAL_BANK}\n")
    o.append(f"    const ubyte SPAN_BANK = {span_bank}\n")
    o.append(f"    const uword SPRVRAM_BASE = ${SPRVRAM_BASE:04x}\n")
    for k, v in lay.items():
        o.append(f"    const uword {k}_VRAM = ${v:04x}\n")
    o.append(f"    const ubyte EXPLO_FRAMES4 = {len(explo_frames)}\n")
    o.append(f"    const ubyte SHIELD_FRAMES4 = {len(big8['SHIELD'])}\n")
    o.append("    ; first span record (64 bytes each) per set; record N is at bank SPAN_BANK + N/128, $A000 + (N%128)*64\n")
    for k, v in span_first.items():
        o.append(f"    const uword {k}_SPAN = {v}\n")
    o.append("    ; status colours\n")
    for k, v in ui_slots.items():
        o.append(f"    const ubyte COLOR_{k} = {v}\n")
    o.append("    const ubyte COLOR_WHITE = 1\n\n")
    o.append("    ; 4bpp rocks resident in VRAM bank 0: start address, frames, size, hit rect (l,t,r,b)\n")
    for name, (off, cnt, w, (l, t, r, b)) in rock_info.items():
        o.append(f"    const uword {name}_VRAM = ${off:04x}\n")
        o.append(f"    const ubyte {name}_FRAMES = {cnt}\n")
        o.append(f"    const ubyte {name}_SIZE = {w}\n")
        o.append(f"    const ubyte {name}_HIT_L = {l}\n    const ubyte {name}_HIT_T = {t}\n")
        o.append(f"    const ubyte {name}_HIT_R = {r}\n    const ubyte {name}_HIT_B = {b}\n")
    o.append("\n    ; 8bpp 32x32 sets in hiram: first global frame number, frames, hit rect\n")
    o.append("    ; frame G lives in bank HIRAM_FIRST + G/8, at $A000 + (G%8)*1024\n")
    for name, (first, cnt, (l, t, r, b)) in info8.items():
        o.append(f"    const uword {name}_FIRST = {first}\n    const ubyte {name}_FRAMES = {cnt}\n")
        o.append(f"    const ubyte {name}_HIT_L = {l}\n    const ubyte {name}_HIT_T = {t}\n")
        o.append(f"    const ubyte {name}_HIT_R = {r}\n    const ubyte {name}_HIT_B = {b}\n")
    o.append("\n    ; 8bpp 16x16 thrust sets: frame S lives in bank THRUST_BANK + S/32, at $A000 + (S%32)*256\n")
    for name, (first, cnt) in info16.items():
        o.append(f"    const ubyte {name}_FIRST = {first}\n    const ubyte {name}_FRAMES = {cnt}\n")
    o.append("\n    ; sounds, indexed by id - SND_FIRST_ID (Maelstrom_Globals.h); len 0 = not in this set\n")
    o.append(f"    const ubyte SND_FIRST_ID = {SND_FIRST_ID}\n    const ubyte SND_COUNT = {SND_LAST_ID - SND_FIRST_ID + 1}\n")
    o.append(f"    const ubyte SND_FULL_RATE = {SND_FULL_RATE_REG}\n    const ubyte SND_LITE_RATE = {SND_LITE_RATE_REG}\n")
    o.append(f"    const ubyte SND_FULL_BANK = {SND_FULL_BANK}\n    const ubyte SND_FULL_LAST = {full_last}\n")
    o.append(f"    const ubyte SND_LITE_BANK = {SND_LITE_BANK}\n")
    for name, tab in (("full", full_tab), ("lite", lite_tab)):
        ids = range(SND_FIRST_ID, SND_LAST_ID + 1)
        o.append(p8_array("ubyte", f"snd_{name}_bank", [tab.get(i, (0, 0, 0))[0] for i in ids]))
        o.append(p8_array("uword", f"snd_{name}_addr", [tab.get(i, (0, 0, 0))[1] for i in ids], 10))
        o.append(p8_array("uword", f"snd_{name}_len", [tab.get(i, (0, 0, 0))[2] for i in ids], 10))
    o.append("\n    ; title images: name, screen column/row, size in 8x8 tiles\n")
    o.append(f"    const ubyte IMAGE_PAL_FIRST = {IMAGE_PAL_FIRST}\n")
    for name, col, row, wt, ht in image_info:
        u = name.upper()
        o.append(f"    const ubyte {u}_COL = {col}\n    const ubyte {u}_ROW = {row}\n")
        o.append(f"    const ubyte {u}_W = {wt}\n    const ubyte {u}_H = {ht}\n")
    o.append("\n    ; full-size pictures as 64x64 4bpp sprite blocks: block map gives the block's place in the file, 255 = blank\n")
    o.append(f"    const ubyte BLOCK_PAL_BANK = {BLOCK_PAL_BANK}\n")
    for name, cols, rows, bmap, size in block_info:
        u = name.upper()
        o.append(f"    const ubyte {u}_COLS = {cols}\n    const ubyte {u}_ROWS = {rows}\n")
        o.append(p8_array("ubyte", f"{name}_map", bmap, 16))
    o.append(f"    const uword ABOUT2X_VRAM = ${a2x_vram & 0xFFFF:04x}     ; in VRAM bank {a2x_vram >> 16}\n")
    o.append(f"    const ubyte ABOUT2X_BANK = {a2x_vram >> 16}\n")
    o.append(f"    const ubyte ABOUT_ROCK_FRAMES = {len(rock_sel)}\n")
    o.append(f"    const uword ABOUT_ICONS_OFS = {a2_icons}\n")
    o.append(f"    const uword ABOUT2_SLOTS = ${a2_slots & 0xFFFF:04x}     ; 1K object frames, VRAM bank {a2_slots >> 16}\n")
    o.append(f"    const ubyte ABOUT2_SLOTS_BANK = {a2_slots >> 16}\n")
    o.append("\n    ; default high scores (the original Maelstrom-Scores file): 24-byte records of\n")
    o.append("    ; name (15 ASCII characters + 0), score as 7 decimal digits, wave\n")
    rec = bytearray()
    for nm, wave, score in default_scores:
        rec += nm.encode("latin1")[:15].ljust(16, b"\0")
        rec += bytes(int(d) for d in f"{score:07d}")
        rec.append(wave)
    o.append(p8_array("ubyte", "default_scores", list(rec), 24))
    o.append("\n    ; character codes of the 8x16 font (32-126 ASCII, +128 reverse video)\n")
    for k, v in FONT_CODES.items():
        o.append(f"    const ubyte CH_{k} = {v}\n")
    o.append("\n    ; X16 keynum names for the controls screen\n")
    names = []
    for k in range(128):
        names.append(KEY_NAMES.get(k, "Key " + str(k)))
    o.append("    str[128] keynames = [\n")
    o.append(",\n".join("        iso:\"" + n + "\"" for n in names))
    o.append("\n    ]\n")
    o.append("\n    ; VERA palette slots of the original 20 star colours\n")
    o.append(p8_array("ubyte", "star_colors", star_slots, 20))
    o.append("\n    ; ship tables indexed by phase 0..47, from init.cpp (thrust/shot origins are 12.4 fixed point)\n")
    o.append(p8_array("byte", "vel_h", [h for h, _ in vel]))
    o.append(p8_array("byte", "vel_v", [v for _, v in vel]))
    o.append(p8_array("word", "thrust_h", [h for h, _ in thr], 12))
    o.append(p8_array("word", "thrust_v", [v for _, v in thr], 12))
    o.append(p8_array("word", "shot_h", [h for h, _ in shot], 12))
    o.append(p8_array("word", "shot_v", [v for _, v in shot], 12))
    o.append("}\n")
    with open(os.path.join(SRC, "assets.p8"), "w") as f:
        f.write("".join(o))

    with open(os.path.join(ROOT, "report.txt"), "w") as f:
        f.write("\n".join(report) + "\n")
    print("\n".join(report))


if __name__ == "__main__":
    main()
