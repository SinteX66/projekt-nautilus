# Projekt Nautilus – Hinweise für Claude

HD-2D-Fantasy-RPG in Godot 4.7.2 (GDScript). Besitzer: Bedi (Anfänger, will alles auf Deutsch, einfach erklärt).

## Regeln
- Keine `class_name`, Skripte per `preload`. Variant-Inferenz ist ein Fehler: Typen explizit (`var x: Vector2 = …`, `minf/maxf/clampf`).
- Nie Grafiken anderer Spiele kopieren. Stil: erwachsen, nicht kindlich, nicht anzüglich.
- `.uid`/`.import` nie auf Bedis PC liefern.

## Aufbau
- `scripts/main.gd` – Spielablauf, Monster in Heldennähe (`_local_spawn`), Orte (`_poi_tick`, `use_poi`), Autotest, Bilder-Modi.
- `scripts/worldgen.gd` – Welt aus Seed (32 × 24 km, Landschaften, Flüsse). `scripts/world.gd` – lädt 64-m-Stücke, Höhen (`height_at`), Wegsteine, Orte.
- `scripts/view2d.gd` – **aktuelle Ansicht**: Pixel-Art von oben (RPG-Maker-Stil). Boden-Shader mit Ecken-Kacheln (Materialien M_TIEF…M_SCHNEE, Ufer-Ringe, Klippenkanten aus Höhenstufen), Bäume/Figuren nach Tiefe sortiert, CanvasModulate (main.darkness) für Tag/Nacht, PointLight2D. `vfx2d.gd` = Effekte dazu. Variable heißt in main noch `view3d`.
- `scripts/view3d.gd`, `vfx.gd` – alte 3D-Ansicht (nicht mehr geladen; vfx.gd liefert noch Farben `col_of`).
- `scripts/lpc_look.gd` – Figuren aus dem LPC-Baukasten (`assets/lpc/figur/`, gebaut mit `werkzeuge/lpc_figuren.py`): Ebenen-Blatt 8 Spalten × (9 Bewegungen × 4 Richtungen), Schwert als eigenes 128er-Blatt. view2d wählt die Bewegung je Aktion (`_lpc_anim`). Kein Wippen mehr (Einstellung „Figuren atmen im Stand“, Standard aus).
- `scripts/settlement.gd` + `npc.gd` – lebendiges Dorf mit Wirtschaft: Lager `main.village` (Data.GOODS), Berufe suchen sich Bewohner selbst (`choose_job`/`job_need`, Talente, Berufserfahrung je Beruf in `npc.profs`), Werkstätten sind Häuser mit `kind` (Data.WORKSHOPS), Ausbaustufen Weiler→Hauptstadt (Data.TIERS), Zuzug. Probelauf: `-- --wirtschaft --tage=N`.
- `scripts/towns.gd` + `folk.gd` – 12 fremde Orte (Völker nach Landschaft, Fern-Wirtschaft `simulate_day`, werden unter 2600 px Abstand aufgebaut: Häuser über `view2d.build_town`, Wände `world.house_walls_tracked`, Bewohner in Gruppe `townsfolk`). Bilder: `-- --orte` (auch Abenteurer im Kampf).
- `scripts/adventurers.gd` + `adventurer.gd` – 40 Abenteurer: weit weg nur gerechnet (Reise, Jagd mit Würfelkampf, Stufen, Tod, Ersatz), in Ortsbesuchen (`_visit`) geben sie Gold für Gasthaus/Laden/Trainingsplatz aus (Morgenrot: `main.village.gold`). In Heldennähe echte Figuren (Gruppe `adventurers`, kämpfen gegen Monster). `hud.gd`, `inventory.gd`, `pfade.gd`, `craft.gd` – Oberflächen.
- `assets/lpc/` – freies Paket „LPC Revised“ (CC-BY/OGA-BY, **Namensnennung Pflicht**, siehe `assets/lpc/CREDITS.md`), zugeschnitten mit `werkzeuge/lpc_import.py` (Quelle: github.com/ElizaWy/LPC). `assets/` sonst selbst erzeugt (`werkzeuge/gen_*.py`), `assets/pixellab/<volk>_<m|w>/<richtung>.png` – Figuren von PixelLab (nur auf Bedis PC).

## Testen
- `godot --headless --import`, dann `godot --headless --fixed-fps 60 -- --autotest` → muss mit `FEHLER: 0` enden.
- Bilder: `-- --shots` (alles), `-- --land` (Landschaften + Orte), `-- --vfx` (Effekte). Ausgabe in `user://shots`.
- Start mit fester Welt: `-- --seed=123`.
