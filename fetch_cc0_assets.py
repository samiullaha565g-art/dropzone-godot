#!/usr/bin/env python3
"""Download CC0 HDRI sky, 1K PBR texture sets (Diffuse+Normal+Roughness), and real 3D nature/prop models from Poly Haven."""
import json
import os
import urllib.request
from concurrent.futures import ThreadPoolExecutor

OUT = "/home/antigravity/dropzone-godot/assets"
HDRI_DIR = os.path.join(OUT, "hdri")
TEX_DIR = os.path.join(OUT, "pbr")
MOD_DIR = os.path.join(OUT, "models", "cc0")
for d in (HDRI_DIR, TEX_DIR, MOD_DIR):
    os.makedirs(d, exist_ok=True)

HEADERS = {"User-Agent": "DropZoneGodotProto/0.2"}

def fetch_json(url):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=20) as r:
        return json.loads(r.read().decode("utf-8"))

def download(url, dest):
    if os.path.exists(dest) and os.path.getsize(dest) > 1000:
        return
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=45) as r, open(dest, "wb") as f:
        while True:
            chunk = r.read(65536)
            if not chunk: break
            f.write(chunk)

def get_hdri():
    hdri_id = "kloofendal_48d_partly_cloudy_puresky"
    meta = fetch_json(f"https://api.polyhaven.com/files/{hdri_id}")
    info = meta["hdri"]["1k"]["hdr"]
    dest = os.path.join(HDRI_DIR, "sky_day_1k.hdr")
    print(f"Downloading HDRI {hdri_id} 1k ({info['size']//1024} KB)...")
    download(info["url"], dest)
    # Also grab golden-hour sky for HDR preset!
    gh_id = "meadow_2"
    meta2 = fetch_json(f"https://api.polyhaven.com/files/{gh_id}")
    info2 = meta2["hdri"]["1k"]["hdr"]
    dest2 = os.path.join(HDRI_DIR, "sky_meadow_1k.hdr")
    print(f"Downloading HDRI {gh_id} 1k ({info2['size']//1024} KB)...")
    download(info2["url"], dest2)

def get_texture(tex_id, out_name):
    meta = fetch_json(f"https://api.polyhaven.com/files/{tex_id}")
    sub = os.path.join(TEX_DIR, out_name)
    os.makedirs(sub, exist_ok=True)
    tasks = []
    for key, fname in [("Diffuse", "albedo.jpg"), ("nor_gl", "normal.jpg"), ("Rough", "rough.jpg"), ("AO", "ao.jpg")]:
        block = meta.get(key, {})
        res_block = block.get("1k", {})
        fmt = res_block.get("jpg") or res_block.get("png")
        if fmt:
            tasks.append((fmt["url"], os.path.join(sub, fname)))
    for url, dest in tasks:
        download(url, dest)
    print(f"  PBR OK: {out_name} ({len(tasks)} maps from {tex_id})")

def get_model(mod_id):
    meta = fetch_json(f"https://api.polyhaven.com/files/{mod_id}")
    gltf_block = meta.get("gltf", {}).get("1k", {}).get("gltf")
    if not gltf_block:
        print(f"  SKIP model {mod_id} (no 1k gltf)")
        return
    sub = os.path.join(MOD_DIR, mod_id)
    os.makedirs(sub, exist_ok=True)
    main_dest = os.path.join(sub, f"{mod_id}.gltf")
    download(gltf_block["url"], main_dest)
    includes = gltf_block.get("include", {})
    for rel, info in includes.items():
        download(info["url"], os.path.join(sub, rel))
    print(f"  MODEL OK: {mod_id} (+{len(includes)} files)")

def main():
    get_hdri()
    textures = [
        ("leafy_grass", "grass"),
        ("dry_ground_01", "dirt"),
        ("asphalt_02", "asphalt"),
        ("concrete_wall_008", "concrete"),
        ("plastered_wall", "plaster"),
        ("corrugated_iron", "metal"),
        ("wood_planks", "wood"),
        ("hessian_230", "sandbag"),
        ("clay_roof_tiles_02", "roof_tile"),
        ("bark_brown_01", "bark"),
        ("gravel_ground_01", "gravel"),
    ]
    print("Downloading 1K PBR texture sets...")
    with ThreadPoolExecutor(max_workers=4) as ex:
        list(ex.map(lambda p: get_texture(p[0], p[1]), textures))

    models = [
        "fir_sapling",
        "pine_sapling_medium",
        "grass_medium_01",
        "fern_02",
        "boulder_01",
        "old_military_crate",
        "concrete_road_barrier",
        "Barrel_01",
        "ammo_box",
        "medical_box",
    ]
    print("Downloading 1K CC0 3D models...")
    with ThreadPoolExecutor(max_workers=3) as ex:
        list(ex.map(get_model, models))
    print("DONE!")

if __name__ == "__main__":
    main()
