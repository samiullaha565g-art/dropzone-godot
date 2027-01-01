# Drop Zone HD (Godot 4.8)

Native Android **Vulkan Mobile (ARM64)** battle royale shooter prototype built in **Godot 4.8** with PUBG Mobile-style controls, **realistic scanned human soldiers**, **ALS-style locomotion**, **real HDRI lighting**, and **photoscanned CC0 3D nature & props**.

## Download Android APK
- **Latest (v0.2.0):** [DropZone-Godot4-v0.2.apk](https://github.com/samiullaha565g-art/dropzone-godot/raw/main/builds/DropZone-Godot4-v0.2.apk) (`83 MB`, ARM64 Vulkan Mobile, `minSdk 24` / `targetSdk 36`, GPU ETC2/ASTC VRAM textures)
- Previous (v0.1.0): [v0.1.0-godot4 release](https://github.com/samiullaha565g-art/dropzone-godot/releases/tag/v0.1.0-godot4)

## What's New in v0.2.0
- **Realistic Human Soldiers:** Replaced sci-fi mannequin with 4 scanned human tactical avatars (`Military_Male_01..04.glb` from Microsoft Rocketbox, **MIT license**) and 25 shared human motion-capture clips (`anims_male.glb`), all retargeted to Godot 4.8 `Skeleton3D` with `BoneAttachment3D` weapon mounting.
- **ALS-Style `AnimationTree` Locomotion:** Built `AnimationNodeStateMachine` + speed-matched `AnimationNodeBlendSpace1D` (`idle_breathe`, `stroll`, `walk`, `run`, `walk_start`, `walk_stop`, `turn_left_90`, `turn_right_90`), plus layered procedural bone animations for:
  - Crouch idle / crouch walk
  - Prone idle / prone crawl cycle
  - Airborne leg tuck & landing crouch absorb dip
  - Low-cover **Vault / Mantle** (`Space` / Jump near cover)
  - Spine lean/peek (`Q`/`E` or touch buttons) + velocity banking + sprint torso lean
  - Two-handed rifle aim / ADS / recoil kick / 3-stage reload dip
- **Real HDRI Skies & IBL:** Added Poly Haven CC0 photographic HDR panoramas (`kloofendal_48d_partly_cloudy_puresky_1k.hdr` & golden-hour `meadow_2_1k.hdr` toggleable in Settings) driving `PanoramaSkyMaterial`, reflections, and `ACES` Filmic tonemapping.
- **Photoscanned 4-Map PBR Textures:** Replaced procedural textures with 11 real Poly Haven CC0 texture sets (`albedo` + `normal` + `roughness` + `AO`, GPU ETC2/ASTC compressed with mipmaps).
- **Sculpted Landscape & Real 3D Vegetation/Props:** Added surrounding displaced rolling-hill terrain mesh plus real CC0 Poly Haven 3D models (`fir_sapling_mobile.glb`, `fern_02`, `grass_medium_01` MultiMesh, `old_military_crate`, `concrete_road_barrier`, `Barrel_01`, `boulder_01`, `ammo_box`, `medical_box`).

## Features
- 5 weapons (`M416`, `AKM`, `UMP45`, `K98k`, `S1897`) with attachments, swept parabolic bullet drop, air drag, tracers, brass casings, frag grenades & 19 layered WAV SFX (pooled 2D + 3D spatial audio)
- TPP wall-avoiding camera + FPP + Free-Look Eye + ADS (`1×` Red Dot, `2×`, `4×`, `6×` scopes with live rangefinder)
- Native 10-finger multitouch HUD (`InputEventScreenTouch` / `InputEventScreenDrag`): floating joystick + auto-run `LOCK`, aim drag, drag-to-aim Right Fire, Left Fire, Lean L/R, Eye, ADS, Optic, Jump/Vault, Crouch, Prone, Reload, compass, radar minimap, loot tray, and Settings modal

## Credits & Licenses
- **Characters & Human Mocap:** [Microsoft Rocketbox Avatar Library](https://github.com/ch-bas/rocketbox-threejs) — MIT License (`assets/models/humans/LICENSE-ROCKETBOX.md`, `CREDITS.md`)
- **HDRIs, PBR Textures & 3D Nature/Props:** [Poly Haven](https://polyhaven.com/) — CC0 Public Domain
- **Audio SFX:** Procedurally synthesized via `generate_assets.py`
