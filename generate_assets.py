#!/usr/bin/env python3
"""Generate crisp PBR albedo + normal textures, alpha-cutout foliage, and layered WAV SFX for Drop Zone Godot 4."""
import math
import os
import random
import struct
import wave
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = "/home/antigravity/dropzone-godot/assets"
TEX_DIR = os.path.join(ROOT, "textures")
SFX_DIR = os.path.join(ROOT, "sfx")
os.makedirs(TEX_DIR, exist_ok=True)
os.makedirs(SFX_DIR, exist_ok=True)

rng = random.Random(42)

def save_normal_from_luma(img, out_path, strength=2.2):
    gray = img.convert("L").resize((256, 256), Image.BILINEAR)
    w, h = gray.size
    px = gray.load()
    nimg = Image.new("RGB", (w, h))
    npx = nimg.load()
    for y in range(h):
        ym = (y - 1) % h
        yp = (y + 1) % h
        for x in range(w):
            xm = (x - 1) % w
            xp = (x + 1) % w
            gx = (px[xp, y] - px[xm, y]) / 255.0 * strength
            gy = (px[x, yp] - px[x, ym]) / 255.0 * strength
            nx, ny, nz = -gx, -gy, 1.0
            ln = math.sqrt(nx*nx + ny*ny + nz*nz)
            npx[x, y] = (
                int((nx / ln * 0.5 + 0.5) * 255),
                int((ny / ln * 0.5 + 0.5) * 255),
                int((nz / ln * 0.5 + 0.5) * 255),
            )
    nimg.save(out_path)

def speckle(draw, s, count, colors, a=1, b=5):
    for _ in range(count):
        col = rng.choice(colors)
        x = rng.randrange(s)
        y = rng.randrange(s)
        w = rng.randint(a, b)
        h = rng.randint(a, b)
        draw.rectangle([x, y, x + w, y + h], fill=col)

def make_textures():
    S = 512

    # Grass (rich Erangel-style olive meadow with subtle blotches)
    im = Image.new("RGB", (S, S), (72, 92, 44))
    d = ImageDraw.Draw(im, "RGBA")
    for i in range(140):
        x, y, r = rng.randrange(S), rng.randrange(S), rng.randint(24, 68)
        col = (118, 114, 52, 46) if i % 3 == 0 else (56, 78, 30, 52)
        d.ellipse([x - r, y - r, x + r, y + r], fill=col)
    speckle(d, S, 9000, [(48, 66, 26, 120), (102, 122, 54, 110), (144, 130, 62, 90)], 2, 5)
    im = im.filter(ImageFilter.GaussianBlur(0.5))
    im.save(os.path.join(TEX_DIR, "grass.png"))
    save_normal_from_luma(im, os.path.join(TEX_DIR, "grass_n.png"), 2.4)

    # Dirt yard
    im = Image.new("RGB", (S, S), (138, 116, 82))
    d = ImageDraw.Draw(im, "RGBA")
    for i in range(90):
        x, y, r = rng.randrange(S), rng.randrange(S), rng.randint(20, 60)
        col = (166, 142, 104, 42) if i % 2 == 0 else (104, 84, 56, 48)
        d.ellipse([x - r, y - r, x + r, y + r], fill=col)
    speckle(d, S, 10000, [(92, 74, 48, 130), (170, 146, 108, 110), (76, 62, 42, 120)], 1, 5)
    im.save(os.path.join(TEX_DIR, "dirt.png"))
    save_normal_from_luma(im, os.path.join(TEX_DIR, "dirt_n.png"), 2.6)

    # Asphalt road with subtle tire tracks
    im = Image.new("RGB", (S, S), (66, 70, 74))
    d = ImageDraw.Draw(im, "RGBA")
    d.rectangle([int(S * 0.16), 0, int(S * 0.30), S], fill=(38, 40, 42, 75))
    d.rectangle([int(S * 0.70), 0, int(S * 0.84), S], fill=(38, 40, 42, 75))
    speckle(d, S, 14000, [(52, 55, 58, 150), (96, 100, 104, 120), (34, 36, 38, 140)], 1, 3)
    im.save(os.path.join(TEX_DIR, "asphalt.png"))
    save_normal_from_luma(im, os.path.join(TEX_DIR, "asphalt_n.png"), 1.8)

    # Concrete panels
    im = Image.new("RGB", (256, 256), (150, 146, 134))
    d = ImageDraw.Draw(im, "RGBA")
    speckle(d, 256, 3800, [(120, 116, 106, 120), (182, 178, 166, 110), (88, 84, 76, 100)], 1, 5)
    d.rectangle([1, 1, 254, 254], outline=(68, 64, 56, 140), width=3)
    im.save(os.path.join(TEX_DIR, "concrete.png"))
    save_normal_from_luma(im, os.path.join(TEX_DIR, "concrete_n.png"), 2.2)

    # Stucco plaster wall with base grime gradient
    im = Image.new("RGB", (256, 256), (196, 178, 146))
    d = ImageDraw.Draw(im, "RGBA")
    speckle(d, 256, 3600, [(168, 148, 116, 110), (218, 204, 174, 100), (126, 108, 82, 95)], 2, 6)
    for y in range(180, 256):
        a = int((y - 180) / 76.0 * 115)
        d.line([(0, y), (255, y)], fill=(54, 44, 30, a))
    im.save(os.path.join(TEX_DIR, "plaster.png"))
    save_normal_from_luma(im, os.path.join(TEX_DIR, "plaster_n.png"), 2.0)

    # Corrugated metal (warehouse / containers)
    def corrugated(base, hi, lo, label, out_name):
        im = Image.new("RGB", (256, 256), base)
        d = ImageDraw.Draw(im, "RGBA")
        for x in range(0, 256, 16):
            d.rectangle([x, 0, x + 5, 255], fill=hi)
            d.rectangle([x + 8, 0, x + 13, 255], fill=lo)
        speckle(d, 256, 650, [(124, 68, 36, 48), (40, 36, 32, 36)], 2, 8)
        d.rectangle([4, 4, 251, 251], outline=(24, 20, 18, 145), width=8)
        if label:
            d.text((22, 24), label, fill=(240, 236, 224, 200))
        im.save(os.path.join(TEX_DIR, out_name + ".png"))
        save_normal_from_luma(im, os.path.join(TEX_DIR, out_name + "_n.png"), 3.5)

    corrugated((110, 120, 128), (255, 255, 255, 40), (0, 0, 0, 58), "", "metal")
    corrugated((142, 46, 36), (255, 200, 180, 34), (0, 0, 0, 74), "DZ-408", "container_r")
    corrugated((42, 76, 108), (185, 225, 255, 34), (0, 0, 0, 74), "ERA-19", "container_b")
    corrugated((72, 88, 54), (215, 230, 185, 32), (0, 0, 0, 68), "MIL-04", "container_g")

    # Wood crate
    im = Image.new("RGB", (256, 256), (140, 102, 59))
    d = ImageDraw.Draw(im, "RGBA")
    for y in range(0, 256, 32):
        col = (118, 80, 42, 130) if (y // 32) % 2 else (164, 122, 70, 95)
        d.rectangle([0, y, 255, y + 29], fill=col)
        d.rectangle([0, y + 30, 255, y + 31], fill=(38, 24, 12, 175))
    d.rectangle([4, 4, 251, 251], outline=(52, 32, 16, 195), width=10)
    d.line([(8, 8), (248, 248)], fill=(52, 32, 16, 175), width=8)
    d.line([(248, 8), (8, 248)], fill=(52, 32, 16, 145), width=5)
    im.save(os.path.join(TEX_DIR, "wood.png"))
    save_normal_from_luma(im, os.path.join(TEX_DIR, "wood_n.png"), 3.0)

    # Sandbag
    im = Image.new("RGB", (256, 256), (156, 138, 100))
    d = ImageDraw.Draw(im, "RGBA")
    rh = 256 // 6
    for r in range(6):
        off = (r % 2) * 32
        for x in range(-32, 288, 64):
            col = (172, 152, 112) if r % 2 else (142, 126, 90)
            d.rounded_rectangle([x + off + 2, r * rh + 2, x + off + 60, (r + 1) * rh - 3], radius=8, fill=col, outline=(48, 38, 22), width=3)
    speckle(d, 256, 2000, [(92, 78, 52, 65), (195, 178, 136, 55)], 1, 3)
    im.save(os.path.join(TEX_DIR, "sandbag.png"))
    save_normal_from_luma(im, os.path.join(TEX_DIR, "sandbag_n.png"), 3.6)

    # Terracotta roof tile
    im = Image.new("RGB", (256, 256), (108, 52, 40))
    d = ImageDraw.Draw(im, "RGBA")
    for y in range(0, 256, 24):
        d.rectangle([0, y + 19, 255, y + 23], fill=(0, 0, 0, 82))
        ox = ((y // 24) % 2) * 16
        for x in range(-16, 272, 32):
            d.rounded_rectangle([x + ox + 1, y + 2, x + ox + 28, y + 19], radius=4, fill=(142, 68, 52, 130))
    im.save(os.path.join(TEX_DIR, "roof_tile.png"))
    save_normal_from_luma(im, os.path.join(TEX_DIR, "roof_tile_n.png"), 3.0)

    # Tree bark
    im = Image.new("RGB", (128, 256), (76, 54, 34))
    d = ImageDraw.Draw(im, "RGBA")
    for i in range(160):
        x = rng.randrange(128)
        w = rng.randint(2, 6)
        col = (36, 24, 14, 145) if i % 2 else (112, 82, 52, 110)
        d.rectangle([x, 0, x + w, 255], fill=col)
    im.save(os.path.join(TEX_DIR, "bark.png"))
    save_normal_from_luma(im, os.path.join(TEX_DIR, "bark_n.png"), 3.2)

    # Alpha-cutout branching tree leaf cluster
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im, "RGBA")
    d.line([(128, 240), (128, 56)], fill=(62, 44, 26, 255), width=6)
    d.line([(128, 170), (72, 112)], fill=(62, 44, 26, 255), width=4)
    d.line([(128, 155), (186, 102)], fill=(62, 44, 26, 255), width=4)
    cols = [(36, 66, 26, 255), (46, 82, 32, 255), (58, 98, 38, 255), (72, 114, 44, 255), (86, 126, 50, 255), (102, 138, 56, 255)]
    for i in range(180):
        ang = rng.uniform(0, math.tau)
        rad = (rng.random() ** 0.72) * 108
        cx = 128 + math.cos(ang) * rad
        cy = 116 + math.sin(ang) * rad * 0.9
        rw = rng.randint(10, 22)
        rh = rng.randint(6, 12)
        col = cols[i % len(cols)]
        d.ellipse([cx - rw, cy - rh, cx + rw, cy + rh], fill=col)
    im.save(os.path.join(TEX_DIR, "leaf_card.png"))

    # Alpha-cutout grass tuft
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im, "RGBA")
    for i in range(44):
        bx = rng.uniform(18, 238)
        h = rng.uniform(100, 235)
        lean = rng.uniform(-36, 36)
        w = rng.uniform(5, 11)
        tip = (168, 160, 72, 255) if i % 4 == 0 else (122, 152, 58, 255)
        mid = (84, 116, 42, 255) if i % 3 else (110, 126, 50, 255)
        base = (44, 64, 24, 255)
        # draw segmented tapered blade
        pts_l = [(bx - w / 2, 255), (bx + lean * 0.35 - w * 0.25, 255 - h * 0.55), (bx + lean, 255 - h)]
        pts_r = [(bx + lean, 255 - h), (bx + lean * 0.35 + w * 0.25, 255 - h * 0.55), (bx + w / 2, 255)]
        d.polygon([pts_l[0], pts_l[1], pts_r[1], pts_r[2]], fill=base)
        d.polygon([pts_l[1], pts_l[2], pts_r[1]], fill=tip if i % 2 else mid)
    im.save(os.path.join(TEX_DIR, "grass_card.png"))

    # Window glass frame
    im = Image.new("RGB", (128, 128), (24, 38, 48))
    d = ImageDraw.Draw(im, "RGBA")
    d.line([(0, 0), (128, 128)], fill=(120, 155, 180, 65), width=18)
    d.rectangle([3, 3, 124, 124], outline=(76, 60, 44), width=8)
    d.line([(64, 0), (64, 128)], fill=(76, 60, 44), width=6)
    d.line([(0, 64), (128, 64)], fill=(76, 60, 44), width=6)
    im.save(os.path.join(TEX_DIR, "window.png"))

    print("Textures generated:", len(os.listdir(TEX_DIR)))

# --- Layered procedural WAV SFX ---
SR = 22050

def write_wav(name, samples):
    path = os.path.join(SFX_DIR, name)
    peak = max((abs(s) for s in samples), default=1.0)
    scale = 0.88 / peak if peak > 0.88 else 1.0
    data = bytearray()
    for s in samples:
        v = max(-1.0, min(1.0, s * scale))
        data += struct.pack("<h", int(v * 32767))
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(data)

def add_noise(buf, start, dur, amp, lp=0.25, hp=0.0, decay=6.0):
    i0 = int(start * SR)
    n = int(dur * SR)
    prev = 0.0
    hp_prev = 0.0
    for k in range(n):
        idx = i0 + k
        if idx >= len(buf): break
        t = k / SR
        env = min(1.0, k / max(1, SR * 0.0025)) * math.exp(-decay * t / max(0.01, dur))
        x = rng.uniform(-1.0, 1.0)
        prev = prev + lp * (x - prev)
        val = prev
        if hp > 0.0:
            val = prev - hp_prev
            hp_prev = hp_prev + hp * (prev - hp_prev)
        buf[idx] += val * env * amp

def add_tone(buf, start, dur, f0, f1, amp, wave_type="tri"):
    i0 = int(start * SR)
    n = int(dur * SR)
    ph = 0.0
    for k in range(n):
        idx = i0 + k
        if idx >= len(buf): break
        p = k / max(1, n - 1)
        f = f0 * ((f1 / f0) ** p)
        ph += math.tau * f / SR
        env = math.exp(-5.0 * p)
        if wave_type == "sine":
            s = math.sin(ph)
        elif wave_type == "saw":
            s = 2.0 * ((ph / math.tau) % 1.0) - 1.0
        elif wave_type == "sq":
            s = 1.0 if math.sin(ph) >= 0 else -1.0
        else:
            s = 2.0 * abs(2.0 * ((ph / math.tau) % 1.0) - 1.0) - 1.0
        buf[idx] += s * env * amp

def make_sfx():
    # M416: crisp supersonic crack + body punch + short canyon tail
    b = [0.0] * int(SR * 0.42)
    add_noise(b, 0.0, 0.055, 0.85, lp=0.85, hp=0.22, decay=5.5)
    add_noise(b, 0.0, 0.16, 0.95, lp=0.35, decay=5.0)
    add_tone(b, 0.0, 0.085, 190, 44, 0.72, "tri")
    add_noise(b, 0.07, 0.30, 0.24, lp=0.14, decay=4.2)
    write_wav("m416.wav", b)

    # AKM: heavier mid-low bark + metallic clack
    b = [0.0] * int(SR * 0.48)
    add_noise(b, 0.0, 0.065, 0.9, lp=0.72, hp=0.18, decay=5.0)
    add_noise(b, 0.0, 0.21, 1.1, lp=0.26, decay=4.8)
    add_tone(b, 0.0, 0.11, 148, 34, 0.88, "saw")
    add_noise(b, 0.08, 0.34, 0.30, lp=0.12, decay=4.0)
    write_wav("akm.wav", b)

    # UMP45: tight SMG snap
    b = [0.0] * int(SR * 0.24)
    add_noise(b, 0.0, 0.08, 0.78, lp=0.45, hp=0.12, decay=6.0)
    add_tone(b, 0.0, 0.065, 225, 58, 0.56, "tri")
    add_noise(b, 0.04, 0.16, 0.18, lp=0.18, decay=5.0)
    write_wav("ump.wav", b)

    # K98k: booming sniper crack + rolling valley echo
    b = [0.0] * int(SR * 0.95)
    add_noise(b, 0.0, 0.07, 1.0, lp=0.9, hp=0.28, decay=4.2)
    add_noise(b, 0.0, 0.36, 1.35, lp=0.22, decay=4.2)
    add_tone(b, 0.0, 0.18, 120, 28, 1.1, "saw")
    add_noise(b, 0.14, 0.55, 0.42, lp=0.11, decay=3.5)
    add_noise(b, 0.35, 0.55, 0.22, lp=0.09, decay=3.5)
    write_wav("k98.wav", b)

    # S1897: deep shotgun blast
    b = [0.0] * int(SR * 0.70)
    add_noise(b, 0.0, 0.32, 1.35, lp=0.16, decay=4.0)
    add_noise(b, 0.0, 0.13, 0.85, lp=0.52, hp=0.1, decay=4.8)
    add_tone(b, 0.0, 0.15, 92, 26, 1.1, "saw")
    add_noise(b, 0.12, 0.50, 0.32, lp=0.10, decay=3.8)
    write_wav("s1897.wav", b)

    # Bolt / pump
    b = [0.0] * int(SR * 0.45)
    add_tone(b, 0.0, 0.04, 680, 420, 0.35, "sq")
    add_noise(b, 0.07, 0.09, 0.45, lp=0.68, hp=0.35, decay=5.5)
    add_noise(b, 0.24, 0.09, 0.45, lp=0.58, hp=0.30, decay=5.5)
    add_tone(b, 0.35, 0.05, 520, 310, 0.35, "sq")
    write_wav("bolt.wav", b)

    b = [0.0] * int(SR * 0.32)
    add_noise(b, 0.0, 0.08, 0.55, lp=0.52, hp=0.22, decay=5.5)
    add_tone(b, 0.01, 0.04, 420, 210, 0.35, "sq")
    add_noise(b, 0.15, 0.08, 0.58, lp=0.62, hp=0.26, decay=5.5)
    add_tone(b, 0.16, 0.045, 360, 620, 0.36, "sq")
    write_wav("pump.wav", b)

    # Reload stages
    b = [0.0] * int(SR * 0.14); add_tone(b, 0.0, 0.055, 380, 190, 0.45, "sq"); add_noise(b, 0.02, 0.07, 0.35, lp=0.5, hp=0.2); write_wav("rel_out.wav", b)
    b = [0.0] * int(SR * 0.14); add_tone(b, 0.0, 0.06, 260, 460, 0.5, "sq"); add_noise(b, 0.01, 0.06, 0.4, lp=0.45, hp=0.18); write_wav("rel_in.wav", b)
    b = [0.0] * int(SR * 0.18); add_noise(b, 0.0, 0.08, 0.55, lp=0.65, hp=0.28); add_tone(b, 0.05, 0.055, 580, 320, 0.5, "sq"); write_wav("rel_rack.wav", b)

    # Hitmarkers
    b = [0.0] * int(SR * 0.12); add_tone(b, 0.0, 0.07, 940, 390, 0.65, "tri"); write_wav("hit_body.wav", b)
    b = [0.0] * int(SR * 0.18); add_tone(b, 0.0, 0.12, 1850, 740, 0.72, "sine"); add_tone(b, 0.015, 0.07, 2900, 1200, 0.35, "tri"); write_wav("hit_head.wav", b)

    # Impacts, shell ping, pickup, material footsteps & landings, explosion
    b = [0.0] * int(SR * 0.09); add_tone(b, 0.0, 0.04, 4200, 3600, 0.28, "sine"); write_wav("shell_ping.wav", b)
    b = [0.0] * int(SR * 0.14); add_tone(b, 0.0, 0.045, 560, 560, 0.4, "sine"); add_tone(b, 0.045, 0.09, 840, 840, 0.45, "sine"); write_wav("pickup.wav", b)
    b = [0.0] * int(SR * 0.10); add_noise(b, 0.0, 0.06, 0.38, lp=0.18, decay=6.5); write_wav("step.wav", b)
    b = [0.0] * int(SR * 0.22); add_noise(b, 0.0, 0.15, 0.55, lp=0.12, decay=5.5); add_tone(b, 0.0, 0.11, 110, 42, 0.5, "tri"); write_wav("land.wav", b)

    # Material-specific footsteps (2 subtle variations each) & landings
    for idx in (1, 2):
        sfx_suf = "" if idx == 1 else "_2"
        # Grass: soft organic blade rustle + muted turf thud
        b = [0.0] * int(SR * 0.16)
        add_noise(b, 0.0, 0.12, 0.42, lp=0.42, hp=0.22, decay=5.2)
        add_noise(b, 0.01, 0.08, 0.35, lp=0.16, decay=6.0)
        add_tone(b, 0.0, 0.045, 92 + idx * 8, 42, 0.24, "sine")
        write_wav(f"step_grass{sfx_suf}.wav", b)

        # Road (asphalt): gritty heel-toe crunch + firm rubber boot tap
        b = [0.0] * int(SR * 0.13)
        add_noise(b, 0.0, 0.055, 0.48, lp=0.55, hp=0.18, decay=7.0)
        add_noise(b, 0.025, 0.065, 0.36, lp=0.48, hp=0.24, decay=6.5)
        add_tone(b, 0.0, 0.04, 155 + idx * 12, 58, 0.42, "tri")
        write_wav(f"step_road{sfx_suf}.wav", b)

        # Concrete: crisp hard-sole slap + short stone click
        b = [0.0] * int(SR * 0.12)
        add_noise(b, 0.0, 0.035, 0.56, lp=0.72, hp=0.28, decay=8.0)
        add_tone(b, 0.0, 0.035, 220 + idx * 18, 76, 0.48, "tri")
        add_noise(b, 0.02, 0.05, 0.22, lp=0.45, decay=7.0)
        write_wav(f"step_concrete{sfx_suf}.wav", b)

        # Wood: hollow resonant plank knock + subtle creak
        b = [0.0] * int(SR * 0.16)
        add_tone(b, 0.0, 0.085, 195 + idx * 15, 118, 0.58, "sine")
        add_tone(b, 0.005, 0.065, 340 + idx * 20, 210, 0.30, "tri")
        add_noise(b, 0.0, 0.04, 0.36, lp=0.42, hp=0.14, decay=7.5)
        write_wav(f"step_wood{sfx_suf}.wav", b)

    # Metal catwalk/container step
    b = [0.0] * int(SR * 0.15)
    add_tone(b, 0.0, 0.11, 520, 290, 0.42, "sine")
    add_tone(b, 0.0, 0.07, 980, 640, 0.22, "tri")
    add_noise(b, 0.0, 0.04, 0.42, lp=0.65, hp=0.25, decay=7.0)
    write_wav("step_metal.wav", b)

    # Material-specific landings
    b = [0.0] * int(SR * 0.24); add_noise(b, 0.0, 0.18, 0.58, lp=0.34, hp=0.14, decay=4.5); add_tone(b, 0.0, 0.11, 95, 36, 0.48, "sine"); write_wav("land_grass.wav", b)
    b = [0.0] * int(SR * 0.22); add_noise(b, 0.0, 0.14, 0.62, lp=0.52, hp=0.16, decay=5.8); add_tone(b, 0.0, 0.10, 140, 46, 0.58, "tri"); write_wav("land_road.wav", b)
    b = [0.0] * int(SR * 0.20); add_noise(b, 0.0, 0.10, 0.68, lp=0.68, hp=0.22, decay=6.5); add_tone(b, 0.0, 0.09, 185, 58, 0.60, "tri"); write_wav("land_concrete.wav", b)
    b = [0.0] * int(SR * 0.24); add_tone(b, 0.0, 0.14, 175, 88, 0.68, "sine"); add_tone(b, 0.01, 0.10, 310, 170, 0.36, "tri"); add_noise(b, 0.0, 0.08, 0.45, lp=0.38, decay=6.0); write_wav("land_wood.wav", b)
    b = [0.0] * int(SR * 0.24); add_tone(b, 0.0, 0.18, 420, 210, 0.52, "sine"); add_noise(b, 0.0, 0.10, 0.52, lp=0.58, hp=0.2, decay=5.5); write_wav("land_metal.wav", b)

    b = [0.0] * int(SR * 0.90); add_noise(b, 0.0, 0.78, 1.0, lp=0.10, decay=3.8); add_tone(b, 0.0, 0.38, 105, 24, 0.85, "saw"); write_wav("boom.wav", b)
    b = [0.0] * int(SR * 0.12); add_noise(b, 0.0, 0.08, 0.36, lp=0.35, hp=0.12); add_tone(b, 0.0, 0.06, 2200, 820, 0.22, "sine"); write_wav("impact_metal.wav", b)
    b = [0.0] * int(SR * 0.10); add_noise(b, 0.0, 0.065, 0.32, lp=0.22); write_wav("impact_dirt.wav", b)
    print("SFX generated:", len(os.listdir(SFX_DIR)))

if __name__ == "__main__":
    make_textures()
    make_sfx()
