# Projekt Nautilus – Prototyp 0.5 · So startest du ihn

## 1. Godot herunterladen (einmalig, kostenlos)
1. Öffne https://godotengine.org/download
2. Lade **Godot 4.7** herunter (die normale Version, **nicht** „.NET“).
3. Entpacke die ZIP-Datei. Darin liegt eine Datei wie `Godot_v4.7.2-stable_win64.exe`.
   Installieren musst du nichts, ein Doppelklick startet Godot.

## 2. Projekt öffnen
1. Entpacke `projekt-nautilus-prototyp.zip` irgendwohin, z. B. in „Dokumente“.
2. Starte Godot. Es öffnet sich der **Projekt-Manager**.
3. Klicke auf **„Importieren“** und wähle im entpackten Ordner die Datei `project.godot`.
4. Klicke auf **„Importieren & Bearbeiten“**. Beim ersten Öffnen lädt Godot kurz.

## 3. Spiel starten
- Drücke **F5** (oder oben rechts auf das ▶-Dreieck).
- Beenden: Fenster schließen oder **F8**.

## Steuerung
| Aktion | Tastatur / Maus | Controller (Xbox) |
|---|---|---|
| Bewegen | W A S D / Pfeiltasten | Linker Stick / Steuerkreuz |
| Angreifen | Linke Maustaste / J | X / RT |
| Blocken (halten) | Rechte Maustaste / K | RB / LT |
| Ausweichrolle | Leertaste / Umschalt | A / B |
| Heiltrank trinken | Q | Rechten Stick drücken |
| Fähigkeiten | 1 2 3 4 | Steuerkreuz |
| Inventar | I | Y |
| Wegstein: Reisen | E | Y (am Wegstein) |
| Weltkarte | M | Ansicht-Taste (Back) |
| Status-Fenster | Tab / C | LB |
| Menü und Einstellungen | Esc | Start |
| Steuerung anzeigen | F1 | über das Menü |
| Block-Hinweis an/aus | H | über das Menü |
| Ansicht HD-2D / Draufsicht | F3 | über das Menü |
| Neues Spiel | F9 zweimal | über das Menü |

Ein PlayStation-Controller geht auch: Kreuz = A, Kreis = B, Quadrat = X, Dreieck = Y.

## Fähigkeiten (neu in 0.5)
- Unten in der Mitte siehst du 4 Plätze. Platz 1 und 2 gehören zur angelegten Waffe, Platz 3 zu deiner Rasse, Platz 4 kommt später mit den Berufen.
- Schwert: Wirbelhieb, Durchbohren · Axt: Spalter, Blutende Wunde · Dolch: Schattenschritt, Giftklinge · Speer: Sturmstoß, Wurfspeer · Zweihänder: Erdbeben, Wirbelwind. Die zweite Fähigkeit gibt es ab Stufe 10 der Waffen-Fertigkeit.
- Mensch: Zweiter Atem (heilt) · Elf: Mondschritt (weiter Sprung, kurz unsichtbar) · Zwerg: Steinhaut (weniger Schaden).

## Charakter-Editor (neu in 0.5)
- Bei einem neuen Spiel (F9 zweimal) erscheint zuerst die „Wiedergeburt“: Name, Geschlecht, Rasse (Mensch, Elf, Zwerg), Frisur, Haarfarbe, Bart, Hautfarbe, Augenfarbe und Umhangfarbe.
- W/S wählen, A/D ändern, oder mit der Maus auf eine Zeile klicken (linke Hälfte = zurück, rechte Hälfte = weiter). Auf den Namen klicken, um ihn einzutippen.
- „Zufällig würfeln“ erstellt einen zufälligen Charakter.
- Aussehen später ändern: Esc → „Aussehen ändern“. Die Rasse bleibt dabei fest, weil sie die Startwerte bestimmt.

## Beute und Inventar (neu in 0.5)
- Besiegte Monster lassen Gold, Material, Heiltränke und manchmal Ausrüstung fallen. Läufst du darüber, hebst du es automatisch auf.
- Seltenheit an der Farbe: weiß Gewöhnlich, grün Ungewöhnlich, blau Selten, lila Episch, orange Legendär, rot Mythisch. Je seltener, desto stärker.
- I öffnet das Inventar: links deine Ausrüstung (Waffe, Kopf, Rüstung, Schmuck), rechts die Tasche (30 Plätze), daneben die Beschreibung mit Vergleich (grün = besser, rot = schlechter).
- E/Enter: anlegen, ablegen oder trinken. X/Entf: wegwerfen. Mit der Maus: Doppelklick oder Rechtsklick.
- Neue Waffen mit eigener Fertigkeit: Axt (wuchtig, langsam), Dolch (sehr schnell, viele Krits), Speer (große Reichweite), Zweihänder (breiter Hieb, braucht Stärke 12). Jede Waffe trainiert ihre eigene Fertigkeit.
- Q trinkt einen Heiltrank (heilt 40 %).

## Menü und Einstellungen (neu in 0.4)
**Esc** (Controller: **Start**) öffnet das Pausenmenü: Weiterspielen, Einstellungen, Steuerung, Speichern, Neues Spiel, Beenden.
In den Einstellungen kannst du ändern: Grafikqualität (Niedrig/Mittel/Hoch), Tiefenunschärfe, Kamerawackeln, Vollbild,
Lautstärke, Perfekt-Block-Hinweis, Schadenszahlen, Länge eines Tages (8/16/32 Minuten) und die Ansicht.
Läuft das Spiel ruckelig, stell die Grafikqualität auf **Mittel** oder **Niedrig**. Die Einstellungen werden gespeichert.

## Kampf in 30 Sekunden
- **Gelbe Fläche** unter einem Monster = Angriff kommt, **blockbar**.
- **Rote Fläche** = **nicht** blockbar → mit der Rolle ausweichen!
- Ein Ring schließt sich um dich. Wird er **golden** („BLOCK!“), jetzt Block drücken = **Perfekt-Block**:
  kein Schaden, das Monster taumelt, dein nächster Schlag trifft doppelt.
- Fertigkeiten steigen durch **Benutzen**. Grenze: Stufe × 5.
- Wirst du besiegt, bringt dich „Rettung“ ins Dorf (−25 % EP, kurz erschöpft).
- Westen = Dorf (sicher). Je weiter nach **Osten**, desto stärker die Monster. Ganz im Osten: ein Drache.

## HD-2D-Grafik (neu in 0.3)
- Die Welt wird jetzt in 3D mit Pixel-Figuren gezeigt: Licht, Schatten, Nebel, Leuchten, Tiefenunschärfe.
- **Tag und Nacht:** Ein Tag dauert 16 Minuten. Nachts leuchten Fenster, Laternen und Glühwürmchen. Die Uhrzeit steht links oben.
- Je weiter nach Osten, desto düsterer: Der Dunkelwald ist finster, der Drachenhorst glüht rot.
- Bäume vor deinem Helden werden durchsichtig.
- Läuft das Spiel ruckelig oder bleibt das Bild schwarz: **F3** schaltet auf die alte Draufsicht zurück.
- Wichtig nach dem Update: Godot **einmal schließen und neu öffnen**, weil die Render-Art auf „Forward+“ umgestellt wurde.
- Alle Grafiken sind selbst erzeugt (Skripte im Ordner `werkzeuge`), es gibt keine fremden Assets.

## Speichern und Wegsteine (neu in 0.2)
- Das Spiel **speichert automatisch** alle 30 Sekunden, beim Aktivieren eines Wegsteins, nach jeder Reise und beim Schließen des Fensters. Beim nächsten Start geht es dort weiter.
- **Wegsteine** (graue Steine mit Rune) aktivierst du durch Berühren. Aktive Steine leuchten blau.
- Steh an einem aktiven Wegstein und drück **E**: Die Karte öffnet sich, wähle das Ziel mit W/S und E (oder klick es an).
- Reisen geht nicht mitten im Kampf, danach brauchen die Steine 30 Sekunden Pause.
- Der Spielstand liegt unter `%APPDATA%\Godot\app_userdata\Projekt Nautilus - Prototyp\spielstand.json`.

## Was ich beim Testen gern wüsste
1. Fühlt sich der Kampf gut an (zu schnell, zu langsam)?
2. Ist der Perfekt-Block zu leicht oder zu schwer?
3. Was fehlt dir am meisten?
