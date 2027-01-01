# Drop Zone HD (Godot 4.8)

Native Android **Vulkan Mobile (ARM64)** battle royale shooter prototype built in **Godot 4.8** with PUBG Mobile-style controls, **realistic scanned human soldiers**, **ALS-style locomotion**, **real HDRI lighting**, and **photoscanned CC0 3D nature & props**.

## Download Android APK
- **Latest (v0.5.0 Ultra HD):** [DropZone-Godot4-v0.5.apk](https://github.com/samiullaha565g-art/dropzone-godot/raw/main/builds/DropZone-Godot4-v0.5.apk) (`ARM64 Vulkan Mobile`, `minSdk 24` / `targetSdk 36`, 4x MSAA, 4K Shadows, 1K PBR ETC2/ASTC)
- Previous: [v0.4.0-godot4](https://github.com/samiullaha565g-art/dropzone-godot/releases/tag/v0.4.0-godot4) · [v0.3.0-godot4](https://github.com/samiullaha565g-art/dropzone-godot/releases/tag/v0.3.0-godot4) · [v0.2.0-godot4](https://github.com/samiullaha565g-art/dropzone-godot/releases/tag/v0.2.0-godot4)

## What's New in v0.5.0
- **Ultra HD Rendering:** Enabled `4x MSAA`, `4096×4096` 4-split directional sun shadows with soft filter quality `3`, subtle ACES sunlight bloom (`glow_bloom = 0.10`), anisotropic texture filtering, and **1024×1024 (`1K`)** PBR textures across terrain, roads, and buildings.
- **Dynamic Landscape:** Replaced the flat inner ground with a `112×112` undulating rolling-hill & valley mesh (`ConcavePolygonShape3D` trimesh collision + vertex-color meadow/moss/rock slope shading) while keeping road corridors and building pads cleanly graded.
- **Dense Varied Forest:** Added 2 new CC0 Poly Haven tree species (`tree_small_02_mobile.glb` & `island_tree_02_mobile.glb`) alongside `fir_sapling_mobile.glb` (**145+ varied trees**), `rock_moss_set_01` mossy boulders, `130` shrubs, `180` ferns, and `4,000` 3D grass clumps seated flush on the dynamic terrain.
- **Fixed Running & Crouching Animations:** Refined sprint stride proportions, foot orientation, forward torso lean, and closer shoulder rifle tuck; raised crouch pelvis height to `0.66m` with backward-angled calves and level feet so boots stay grounded instead of sinking.

## What's New in v0.4.0
- **Full Locomotion & Combat Animations (`SoldierRig`):**
  - Synthesized athletic **Run / Sprint** stride biomechanics (`run_blend`) with knee drive, swing recovery, and pelvis bounce—clearly distinct from Walk/Stroll.
  - Animated **Crouch Idle & Crouch-Walk** stride cycle (fixes frozen crouch-sliding).
  - Differentiated **Jump on Walk** vs **Jump on Running** (hurdle/leap) with landing brace.
  - **Walk & Fire** and **Run & Fire** (hip-fire while jogging/sprinting without freezing leg locomotion).
  - **Weapon-Specific Poses, Fire Recoil & 3-Stage Reload:** Distinct grip/foregrip holds for `M416`, `AKM`, `UMP45`, `K98k`, and `S1897`, plus 3-stage tactical reload (mag out → mag insert → charging handle rack) and K98k bolt / S1897 pump animations in both TPP & FPP.
- **Physical Foot-Bone Ground Contact & Material Footsteps:** Footsteps and jump landings trigger directly when `Bip01 L/R Foot` contacts the ground, playing surface-matched SFX (`road`, `grass`, `concrete`, `wood`, `metal`) detected via downward raycast.
- **Town + Forest Map with Enterable Interiors (`168m × 168m`):** Expanded map with asphalt road network, street lamps, 5 enterable buildings with real CC0 furniture and interior loot (**2-Story Townhouse**, **Police Station**, **General Store**, **Metal Warehouse**, **Forest Ranger Cabin**), plus dense CC0 forest (`fir_sapling`, `shrub_01`, `fern_02`, `tree_stump_01`, `dead_tree_trunk`, `boulder_01`, `grass_medium_01`).

## What's New in v0.3.0
- **Lower-Body Walk & Zero Root-Motion Drift:** Stripped horizontal `Pelvis X/Z` root motion from shared mocap clips (keeping natural vertical bob) and masked `stroll`/`walk`/`walk_start`/`walk_stop` clips to lower-body bones only so soldiers stay locked inside `PlayerController` and never drift or loop back.
- **2-Bone Analytical Rifle IK & Level Gun Mount:** Moved weapon mount to world-aligned `SoldierRig.weapon_pivot` pointing strictly along `-Z`, driven by a native Godot 4 `SkeletonModifier3D` subclass (`_ALSModifier`) with exact FK pose evaluation and 2-bone arm IK for `Bip01` `+X` rest axes (`R_HAND` `0.00 cm` error, `L_HAND` `2.53 cm` error).
- **Muzzle Fire, Gun Smoke & Impact VFX:** Added textured additive `muzzle_flash.png` billboards with `42 ms` muzzle `OmniLight3D`, billowing rising `smoke_puff.png` barrel smoke, impact dust plumes, `spark.png` bursts, and explosion fireballs.
- **Collision Layers, Sightline & Bullet Drop Fixes:** Separated collision layers (`1` world, `2` bot hitboxes, `4` player body/hitbox, `8` bot solid capsules). Fixed self-hit sightline bug, added `50m` ballistic zeroing from the true muzzle in TPP (eye in FPP/ADS), and locked camera wall-avoidance and vault raycasts to world geometry (layer `1`).
- **Daylight Exposure & HUD Contrast:** Tuned HDRI exposure (`0.78`), ambient (`0.52`), sun (`1.32`), and fog (`0.0028`) for richer lighting, and darkened the active weapon slot for readability in bright daylight.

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
