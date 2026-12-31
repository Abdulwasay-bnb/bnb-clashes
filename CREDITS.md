# Credits

- **Seed-san** © VirtualCast, Inc. Licensed under the VRM Public License 1.0 (https://vrm.dev/licenses/1.0/).
- **VRM1_Constraint_Twist_Sample** © 2022 pixiv Inc. Licensed under the VRM Public License 1.0.
- Fonts: Russo One and Rajdhani, SIL Open Font License.
- Engine: Godot Engine (MIT).
- DejaVu Sans Bold (DejaVu Fonts License), symbol fallback for web builds.
- **Base_Male** by the VRoid Project, CC0 (via OpenGameArt; license embedded in the VRM file).
- Character animations from **Mixamo** (Adobe), used under Mixamo's terms. They ship inside game builds only; the raw files are not in this repository.
- **Furniture Kit** by Kenney (www.kenney.nl), CC0 (public domain) — office furniture in Mafia. `assets/kenney/furniture/`
- Office furniture models from **Poly Haven** (polyhaven.com), CC0: potted_plant_04, painted_wooden_chair_01, modern_arm_chair_01, mid_century_lounge_chair, sofa_02, round_wooden_table_01, modern_coffee_table_01, metal_office_desk, wooden_display_shelves_01. `assets/polyhaven/`
- Sky HDRI from **Poly Haven** (polyhaven.com), CC0: kloofendal_48d_partly_cloudy_puresky (by Greg Zaal). `assets/polyhaven/sky/`
- Floor and wall textures from **Poly Haven** (polyhaven.com), CC0: laminate_floor_02, floor_tiles_06, concrete_tiles_02, dirty_carpet, grey_plaster. `assets/textures/`
- Roads round the office (DHA Rahbar, Lahore) from **OpenStreetMap**: © OpenStreetMap contributors, ODbL (openstreetmap.org/copyright). Source extract `tools/data/dha_rahbar.osm.gz`; `tools/office_city.py` builds `assets/office/city.json` from it (the houses and plazas along the roads are made up).
- Building footprints and place names round the office from **Overture Maps Foundation** (release 2026-11-18.0): buildings include Google Open Buildings (CC BY 4.0), Microsoft Global ML Building Footprints (ODbL) and OpenStreetMap (ODbL); places are CDLA Permissive 2.0. Extracts in `tools/data/overture_*.json*`.
- Ground types and tree positions near the office (`tools/data/ground_near.png`, `ground_trees.json`) are classified by `tools/office_ground.py` from **Esri World Imagery** (sources: Esri, Maxar, Earthstar Geographics and the GIS user community). Only the derived classes are stored; no imagery is in the repo or the game.
- Sound effects and announcer from Kenney's **Impact Sounds**, **Interface Sounds**, **RPG Audio**, **Sci-fi Sounds** and **Voiceover Pack: Fighter** (www.kenney.nl), CC0. `assets/audio/`
- Fighter voices (`assets/audio/voices/`, cut and normalized from the originals):
  - "Male Grunt/Yelling sounds" by **HaelDB** (OpenGameArt), CC0.
  - "grunts of male death and pain" by **thebardofblasphemy** (OpenGameArt), CC0.
  - "Female Hurt Grunts & Groans" by **AuraVoice / Nocturnal_Vanguard** (OpenGameArt), CC0.
  - "Death/Dying Female Fighter/Warrior Voice Over" by **Jean Myna (@JeanMyna_VA)** (OpenGameArt), CC-BY 3.0 — https://opengameart.org/content/deathdying-female-fighterwarrior-voice-over-vocal-sound-for-character

## Office people (realistic bodies)
- `characters/_base/real_male.vrm`, `real_female.vrm`: built with `tools/make_human_vrm.py` from MakeHuman system assets
  (base mesh, skins, hair, eyebrows, eyelashes, eyes, clothes, shoes), CC0, via MPFB 2 for Blender (makehumancommunity.org).

## Office vehicles (Sketchfab, CC BY 4.0)
Fitted by `tools/import_sketchfab.py` (scaled, thinned, textures shrunk, seats and a steering wheel added). All
licensed under Creative Commons Attribution 4.0 (http://creativecommons.org/licenses/by/4.0/).
- `assets/vehicles/car_mini.glb`: "2000 Suzuki Alto" by **zairiq-zairiq-123-pixar-cars-bfdi** — https://sketchfab.com/zairiqzairiqpixarcarsbfdi
- `assets/vehicles/car_sedan.glb` (and the police cars): "Toyota Corolla 1994" by **Abdelrahman Elbaqsawi** — https://sketchfab.com/abdelrahmanbesso82
- `assets/vehicles/car_hatch.glb`: "low-poly Toyota Corolla E80 Sedan" by **D_U** — https://sketchfab.com/DU1701
- `assets/vehicles/car_tall.glb`: "Suzuki Bolan" by **aminzafar** — https://sketchfab.com/aminzafar
- `assets/vehicles/bike.glb`: "Bike" by **sumairrazi05** — https://sketchfab.com/sumairrazi05
- `assets/vehicles/rickshaw.glb`: "Tuk Tuk Rikshaw" by **alnmathew** — https://sketchfab.com/alnmathew21
