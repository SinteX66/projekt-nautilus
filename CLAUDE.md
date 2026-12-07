# Projekt Nautilus – Hinweise für Claude

HD-2D-Fantasy-RPG in Godot 4.7.2 (GDScript). Besitzer: Bedi (Anfänger, will alles auf Deutsch, einfach erklärt).

## Regeln
- Keine `class_name`, Skripte per `preload`. Variant-Inferenz ist ein Fehler: Typen explizit (`var x: Vector2 = …`, `minf/maxf/clampf`).
- Nie Grafiken anderer Spiele kopieren. Stil: erwachsen, nicht kindlich, nicht anzüglich.
- `.uid`/`.import` nie auf Bedis PC liefern.

## Aufbau
- `scripts/main.gd` – Spielablauf, Monster in Heldennähe (`_local_spawn`), Orte (`_poi_tick`, `use_poi`), Autotest, Bilder-Modi.
- `scripts/worldgen.gd` – Welt aus Seed (32 × 24 km, Landschaften, Flüsse). `scripts/world.gd` – lädt 64-m-Stücke, Höhen (`height_at`), Wegsteine, Orte.
- `scripts/view3d.gd` – zeigt die 2D-Simulation in 3D (32 px = 1 m), Boden-Shader je Stück, Licht/Tag-Nacht.
- `scripts/settlement.gd` + `npc.gd` – lebendiges Dorf. `hud.gd`, `inventory.gd`, `pfade.gd`, `craft.gd` – Oberflächen.
- `assets/` – selbst erzeugte Pixel-Art (`werkzeuge/gen_*.py`), `assets/pixellab/<volk>_<m|w>/<richtung>.png` – Figuren von PixelLab.

## Testen
- `godot --headless --import`, dann `godot --headless --fixed-fps 60 -- --autotest` → muss mit `FEHLER: 0` enden.
- Bilder: `-- --shots` (alles), `-- --land` (Landschaften + Orte), `-- --vfx` (Effekte). Ausgabe in `user://shots`.
- Start mit fester Welt: `-- --seed=123`.
