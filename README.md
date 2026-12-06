# Projekt Nautilus

2D-Fantasy-RPG im HD-2D-Stil (Pixel-Figuren in einer 3D-Welt), gebaut mit Godot 4.7 (GDScript).
Klassenlos, Fertigkeiten steigen durch Benutzen, Echtzeitkampf, lebendige Welt.

- Starten: Ordner in Godot 4.7 öffnen (`project.godot`), dann F5.
- Anleitung und Steuerung: [ANLEITUNG.md](ANLEITUNG.md)
- Grafiken: alle selbst erzeugt mit den Python-Skripten in `werkzeuge/` (keine fremden Assets).
- Automatischer Test (ohne Fenster): `godot --headless --fixed-fps 60 -- --autotest`

## Aufbau
Die Spiellogik läuft als 2D-Simulation. `view3d.gd` zeigt sie als HD-2D-Szene (32 Pixel = 1 Meter).

Ordner `scripts/`:
- data.gd – alle Spielwerte als Listen: Held, Monster, Zonen, Dorfbewohner, Wegsteine, Fertigkeiten, Tasten
- main.gd – baut die Welt, Monster-Nachschub, lernende KI, Nachbar-Raster, Autotest
- world.gd – Karte, Dorf, Bäume, Ruinen, Wegsteine
- player.gd – Held, Kampf, Fertigkeiten, Stufen, Rettung
- enemy.gd – Monster-KI (Rudel, Flankieren, Fliehen, Schützen, Drache)
- npc.gd – Dorfbewohner mit Tagesablauf und eigenen Stufen
- view3d.gd – HD-2D-Darstellung: Boden, Figuren, Licht, Tag und Nacht, Kampfanzeigen
- hud.gd – Anzeige, Status-Fenster, Weltkarte, Namen über den Köpfen
- menu.gd – Pausenmenü und Einstellungen
- settings.gd – Einstellungen laden, speichern, anwenden
- save.gd – Spielstand speichern und laden
- projectile.gd, float_text.gd – Pfeile und schwebende Zahlen
