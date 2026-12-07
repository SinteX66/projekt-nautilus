# Alle Spielwerte an einem Ort. Hier kann man später leicht Balance ändern.
extends RefCounted

const MAP_W := 6400
const MAP_H := 3200

# Hier stehen alle Spielwerte als Listen. Neue Monster, Berufe oder Orte
# kommen hier dazu, ohne dass man den Programmcode anfassen muss.

# ---------- Held ----------
const PLAYER := {"name": "Wanderer", "sprite": ["hero", 4, 1.0], "hp": 120.0, "stamina": 100.0,
	"strength": 6, "vitality": 6, "agility": 5}

# ---------- Monster ----------
# sprite: [Bild in assets/, Anzahl Einzelbilder, Größe]
# hp/dmg sind Werte auf Stufe 1, sie wachsen mit der Stufe.
const ENEMIES := {
	"wolf": {"gold": [0, 3], "loot": [["wolfsfell", 0.45], ["heiltrank", 0.06], ["dolch", 0.03], ["kappe", 0.03]], "sprite": ["wolf", 2, 1.0], "name": "Grauwolf", "shape": "wolf", "hp": 38.0, "dmg": 7.0, "speed": 150.0, "radius": 13.0,
		"color": Color(0.56, 0.56, 0.6), "xp": 14.0, "range": 34.0, "windup": 0.6, "recover": 0.65,
		"behavior": "pack", "unblock": 0.0, "aggro": 260.0},
	"schattenwolf": {"gold": [1, 5], "loot": [["schattenfell", 0.45], ["heiltrank", 0.08], ["dolch", 0.04], ["ring", 0.02]], "sprite": ["wolf_dark", 2, 1.05], "name": "Schattenwolf", "shape": "wolf", "hp": 52.0, "dmg": 10.0, "speed": 165.0, "radius": 14.0,
		"color": Color(0.28, 0.22, 0.38), "xp": 18.0, "range": 36.0, "windup": 0.55, "recover": 0.6,
		"behavior": "pack", "unblock": 0.12, "aggro": 300.0},
	"goblin": {"gold": [2, 8], "loot": [["goblinohr", 0.5], ["heiltrank", 0.1], ["axt", 0.05], ["schwert_eisen", 0.03], ["lederwams", 0.04]], "sprite": ["goblin", 2, 1.0], "name": "Goblin", "shape": "goblin", "hp": 48.0, "dmg": 9.0, "speed": 122.0, "radius": 12.0,
		"color": Color(0.38, 0.55, 0.25), "xp": 16.0, "range": 32.0, "windup": 0.65, "recover": 0.7,
		"behavior": "melee", "unblock": 0.1, "aggro": 280.0},
	"goblin_bogen": {"gold": [2, 8], "loot": [["goblinohr", 0.5], ["heiltrank", 0.1], ["speer", 0.05], ["kappe", 0.05]], "sprite": ["goblin_archer", 2, 1.0], "name": "Goblin-Bogenschütze", "shape": "archer", "hp": 34.0, "dmg": 10.0, "speed": 118.0, "radius": 12.0,
		"color": Color(0.45, 0.5, 0.22), "xp": 18.0, "range": 300.0, "windup": 0.85, "recover": 1.0,
		"behavior": "ranged", "unblock": 0.0, "aggro": 340.0},
	"ork": {"gold": [6, 18], "loot": [["orkzahn", 0.6], ["heiltrank", 0.18], ["axt", 0.08], ["zweihaender", 0.06], ["kettenhemd", 0.05], ["helm", 0.05]], "sprite": ["orc", 2, 0.85], "name": "Ork-Schlächter", "shape": "orc", "hp": 130.0, "dmg": 20.0, "speed": 98.0, "radius": 19.0,
		"color": Color(0.36, 0.45, 0.28), "xp": 40.0, "range": 46.0, "windup": 1.0, "recover": 1.1,
		"behavior": "brute", "unblock": 0.35, "aggro": 300.0},
	"skelett": {"gold": [4, 14], "loot": [["knochen", 0.6], ["heiltrank", 0.12], ["amulett", 0.04], ["schwert_eisen", 0.06], ["seelenstein", 0.03]], "sprite": ["skeleton", 2, 1.0], "name": "Knochenschütze", "shape": "skeleton", "hp": 58.0, "dmg": 15.0, "speed": 105.0, "radius": 12.0,
		"color": Color(0.82, 0.8, 0.72), "xp": 28.0, "range": 320.0, "windup": 0.8, "recover": 0.9,
		"behavior": "ranged", "unblock": 0.0, "aggro": 360.0},
	"wyvern": {"gold": [15, 40], "loot": [["drachenschuppe", 0.5], ["heiltrank", 0.3], ["schwert_runen", 0.05], ["kettenhemd", 0.08]], "sprite": ["wyvern", 1, 1.0], "name": "Aschenwyvern", "shape": "wyvern", "hp": 240.0, "dmg": 28.0, "speed": 135.0, "radius": 24.0,
		"color": Color(0.45, 0.14, 0.1), "xp": 80.0, "range": 62.0, "windup": 0.95, "recover": 1.0,
		"behavior": "brute", "unblock": 0.3, "aggro": 360.0},
	"drache": {"gold": [300, 500], "loot": [["drachenschuppe", 1.0], ["drachenschuppe", 1.0], ["drachenpanzer", 1.0], ["schwert_runen", 0.6], ["heiltrank", 1.0]], "rarity_bonus": 3, "sprite": ["dragon", 1, 1.0], "name": "Vharzul, der Aschendrache", "shape": "dragon", "hp": 900.0, "dmg": 45.0, "speed": 115.0, "radius": 56.0,
		"color": Color(0.55, 0.13, 0.08), "xp": 700.0, "range": 110.0, "windup": 1.1, "recover": 1.2,
		"behavior": "dragon", "unblock": 0.0, "aggro": 460.0, "legendary": true},
}

# Zonen von West (sicher) nach Ost (tödlich).
# table: [Monster-Typ, Gewicht, Gruppengröße min, max]
const ZONES := [
	{"name": "Dorf Morgenrot", "sub": "Sicherer Ort", "x0": 0, "x1": 1000, "lv": [0, 0],
		"color": Color(0.25, 0.34, 0.19), "target": 0, "table": []},
	{"name": "Waldrand", "sub": "Stufe 1 – 4", "x0": 1000, "x1": 2400, "lv": [1, 4],
		"color": Color(0.2, 0.3, 0.16), "target": 24,
		"table": [["wolf", 5, 2, 4], ["goblin", 2, 1, 2]]},
	{"name": "Dunkelwald", "sub": "Stufe 5 – 9", "x0": 2400, "x1": 3800, "lv": [5, 9],
		"color": Color(0.12, 0.19, 0.12), "target": 28,
		"table": [["schattenwolf", 4, 2, 4], ["goblin", 4, 2, 3], ["goblin_bogen", 3, 1, 2]]},
	{"name": "Verfluchte Ruinen", "sub": "Stufe 10 – 15", "x0": 3800, "x1": 5200, "lv": [10, 15],
		"color": Color(0.19, 0.18, 0.16), "target": 26,
		"table": [["ork", 4, 1, 2], ["skelett", 3, 1, 3], ["schattenwolf", 2, 2, 3]]},
	{"name": "Drachenhorst", "sub": "Stufe 17 – 25  ·  Legendär", "x0": 5200, "x1": 6400, "lv": [17, 21],
		"color": Color(0.2, 0.11, 0.09), "target": 10,
		"table": [["wyvern", 3, 1, 1], ["ork", 2, 1, 2]]},
]

# ---------- Dorfbewohner ----------
const ROLES := {
	"holzfaeller": {"name": "Holzfäller", "name_w": "Holzfällerin", "prof": "Holzfällen", "sprite": ["woodcutter", 2, 1.0], "cape": 4,
		"hp": 70.0, "hp_per_level": 8.0, "speed": 85.0, "resource": "holz", "goods": "Holz"},
	"sammlerin": {"name": "Sammler", "name_w": "Sammlerin", "prof": "Sammeln", "sprite": ["gatherer", 2, 1.0], "cape": 1,
		"hp": 70.0, "hp_per_level": 8.0, "speed": 85.0, "resource": "nahrung", "goods": "Beeren"},
	"jaeger": {"name": "Jäger", "name_w": "Jägerin", "prof": "Jagd", "sprite": ["hunter", 2, 1.0], "cape": 7,
		"hp": 110.0, "hp_per_level": 14.0, "speed": 112.0, "resource": "nahrung", "goods": "Fleisch"},
	"bauer": {"name": "Bauer", "name_w": "Bäuerin", "prof": "Ackerbau", "sprite": ["gatherer", 2, 1.0], "cape": 6,
		"hp": 70.0, "hp_per_level": 8.0, "speed": 82.0, "resource": "nahrung", "goods": "Getreide"},
	"baumeister": {"name": "Baumeister", "name_w": "Baumeisterin", "prof": "Bauen", "sprite": ["woodcutter", 2, 1.0], "cape": 2,
		"hp": 80.0, "hp_per_level": 9.0, "speed": 85.0, "resource": "holz", "goods": "Holz"},
	"bergmann": {"name": "Bergmann", "name_w": "Bergfrau", "prof": "Bergbau", "sprite": ["woodcutter", 2, 1.0], "cape": 3,
		"hp": 85.0, "hp_per_level": 10.0, "speed": 80.0, "resource": "stein", "goods": "Stein"},
	"kraeuterkundige": {"name": "Kräuterkundiger", "name_w": "Kräuterkundige", "prof": "Kräuterkunde", "sprite": ["gatherer", 2, 1.0], "cape": 1,
		"hp": 65.0, "hp_per_level": 7.0, "speed": 88.0, "resource": "kraeuter", "goods": "Kräuter"},
	"schmied": {"name": "Schmied", "name_w": "Schmiedin", "prof": "Schmieden", "sprite": ["woodcutter", 2, 1.0], "cape": 3,
		"hp": 90.0, "hp_per_level": 10.0, "speed": 80.0, "resource": "werkzeug", "goods": "Werkzeug", "workshop": "schmiede"},
	"gerber": {"name": "Gerber", "name_w": "Gerberin", "prof": "Gerben", "sprite": ["gatherer", 2, 1.0], "cape": 4,
		"hp": 70.0, "hp_per_level": 8.0, "speed": 82.0, "resource": "leder", "goods": "Leder", "workshop": "gerberei"},
	"wirt": {"name": "Wirt", "name_w": "Wirtin", "prof": "Bewirten", "sprite": ["gatherer", 2, 1.0], "cape": 6,
		"hp": 70.0, "hp_per_level": 8.0, "speed": 82.0, "resource": "gold", "goods": "Gold", "workshop": "gasthaus"},
	"haendler": {"name": "Händler", "name_w": "Händlerin", "prof": "Handel", "sprite": ["gatherer", 2, 1.0], "cape": 5,
		"hp": 70.0, "hp_per_level": 8.0, "speed": 85.0, "resource": "gold", "goods": "Gold", "workshop": "laden"},
	"abenteurer": {"name": "Abenteurer", "name_w": "Abenteurerin", "prof": "Abenteuer", "sprite": ["hunter", 2, 1.0], "cape": 3,
		"hp": 120.0, "hp_per_level": 16.0, "speed": 115.0, "resource": "", "goods": ""},
	"kind": {"name": "Junge", "name_w": "Mädchen", "prof": "Spielen", "sprite": ["gatherer", 2, 1.0], "cape": 5,
		"hp": 30.0, "hp_per_level": 3.0, "speed": 70.0, "resource": "", "goods": ""},
}
# Wer am Anfang im Dorf lebt: [Beruf, Name, Startpunkt, Geschlecht, Alter]
const VILLAGERS := [
	["holzfaeller", "Arn", Vector2(430, 1540), "m", 27],
	["sammlerin", "Mira", Vector2(350, 1540), "w", 24],
	["jaeger", "Brandt", Vector2(900, 1600), "m", 31],
	["holzfaeller", "Lene", Vector2(470, 1660), "w", 22],
	["bauer", "Hilde", Vector2(560, 1700), "w", 29],
	["baumeister", "Tomas", Vector2(600, 1520), "m", 34],
	["sammlerin", "Jorin", Vector2(420, 1700), "m", 20],
	["jaeger", "Kaja", Vector2(820, 1560), "w", 26],
]
# Namen für Kinder, die im Dorf geboren werden
const NAMES_M := ["Lukan", "Bero", "Edrik", "Falk", "Gero", "Hagen", "Ivo", "Jaro", "Kilian", "Lior", "Malte", "Niko",
	"Oskar", "Piet", "Rune", "Sten", "Torben", "Ulrik", "Veit", "Wendel", "Yorick", "Anselm", "Bodo", "Conrad"]
const NAMES_W := ["Lia", "Bria", "Edda", "Frieda", "Gesa", "Hanna", "Ilka", "Jule", "Kira", "Linnea", "Marit", "Nele",
	"Ostara", "Petra", "Runa", "Svea", "Tilda", "Ulla", "Vala", "Wilma", "Ylva", "Alva", "Berit", "Cora"]
const ADULT_AGE := 14.0          # ab diesem Alter arbeiten Kinder mit
const HOUSE_BEDS := 4
const BUILD_COST := {"haus": {"holz": 24}, "feld": {"holz": 6}, "mauer": {"holz": 3},
	"schmiede": {"holz": 20, "stein": 16}, "gerberei": {"holz": 18, "stein": 6}, "gasthaus": {"holz": 30, "stein": 20},
	"laden": {"holz": 24, "stein": 10}, "training": {"holz": 26, "stein": 12}}
const BUILD_NAMES := {"haus": "Wohnhaus", "feld": "Feld", "mauer": "Palisade", "schmiede": "Schmiede", "gerberei": "Gerberei",
	"gasthaus": "Gasthaus", "laden": "Laden", "training": "Trainingsplatz"}

# ---------- Wirtschaft ----------
# Rohstoffe und Waren im Dorf-Lager: id -> [Name, Wert in Gold, Farbe]
const GOODS := {
	"holz": ["Holz", 1, Color(0.75, 0.55, 0.32)], "nahrung": ["Nahrung", 1, Color(0.85, 0.75, 0.4)],
	"stein": ["Stein", 1, Color(0.7, 0.7, 0.72)], "erz": ["Erz", 3, Color(0.75, 0.5, 0.4)],
	"fell": ["Felle", 3, Color(0.7, 0.55, 0.4)], "kraeuter": ["Kräuter", 2, Color(0.5, 0.8, 0.45)],
	"leder": ["Leder", 6, Color(0.6, 0.4, 0.25)], "werkzeug": ["Werkzeug", 10, Color(0.65, 0.7, 0.8)],
	"gold": ["Gold", 1, Color(1.0, 0.85, 0.35)],
}
const GOODS_ORDER := ["nahrung", "holz", "stein", "erz", "fell", "kraeuter", "leder", "werkzeug", "gold"]
# Werkstätten: Gebäude, Beruf, was verbraucht und was hergestellt wird (je Arbeitsgang)
const WORKSHOPS := {
	"schmiede": {"role": "schmied", "in": {"erz": 2, "holz": 1}, "out": {"werkzeug": 1}, "text": "schmiedet Werkzeug …"},
	"gerberei": {"role": "gerber", "in": {"fell": 2}, "out": {"leder": 1}, "text": "gerbt Felle …"},
	"gasthaus": {"role": "wirt", "in": {"nahrung": 2}, "out": {"gold": 3}, "text": "bewirtet Reisende …"},
	"laden": {"role": "haendler", "in": {}, "out": {}, "text": "verkauft Waren …"},
}
# Ausbaustufen der Siedlung: [Name, Bewohner, Gold, nötige Gebäude, Bauland-Faktor]
const TIERS := [
	["Weiler", 0, 0, [], 1.0],
	["Dorf", 10, 0, ["schmiede"], 1.3],
	["Marktflecken", 16, 300, ["laden", "gasthaus"], 1.7],
	["Stadt", 26, 1500, ["gerberei"], 2.2],
	["Hauptstadt", 40, 5000, [], 2.8],
]
# Berufe, die sich Erwachsene selbst aussuchen können
const JOBS := ["holzfaeller", "sammlerin", "jaeger", "bauer", "baumeister", "bergmann", "kraeuterkundige", "schmied", "gerber", "wirt", "haendler"]

# ---------- Wegsteine ----------
# [id, Name, x-Position, Abstand zum Weg (+ unten, − oben), von Anfang an aktiv]
const WAYSTONES := [
	["dorf", "Wegstein Morgenrot", 690, -110, true],
	["waldrand", "Wegstein Waldrand", 1800, -85, false],
	["dunkelwald", "Wegstein Dunkelwald", 3100, 85, false],
	["ruinen", "Wegstein Ruinentor", 4100, -85, false],
	["horst", "Wegstein Aschenpass", 5300, 85, false],
]

# ---------- Zeit ----------
const DAY_LENGTHS := [480.0, 960.0, 1920.0]   # 8, 16 oder 32 Minuten pro Tag

# ---------- Rassen (Startpaket, alles andere ist erspielbar) ----------
const RACES := {
	"mensch": {"name": "Mensch", "sprite": "hero", "desc": "Anpassungsfähig: Fertigkeiten steigen 15 % schneller.",
		"bonus": {"strength": 1, "vitality": 1, "agility": 1}, "skill_rate": 1.15, "skills": {}, "hp": 0.0, "speed": 0.0},
	"elf": {"name": "Elf", "sprite": "hero_elf", "desc": "Flink und genau: mehr Geschick, Ausweichen und Dolch starten höher, weniger Leben.",
		"bonus": {"agility": 4}, "skill_rate": 1.0, "skills": {"ausweichen": 4, "dolch": 3}, "hp": -15.0, "speed": 12.0},
	"zwerg": {"name": "Zwerg", "sprite": "hero_dwarf", "desc": "Zäh und standfest: mehr Vitalität, Blocken und Axt starten höher, etwas langsamer.",
		"bonus": {"vitality": 3, "strength": 2}, "skill_rate": 1.0, "skills": {"block": 4, "axt": 3}, "hp": 25.0, "speed": -12.0},
}
const RACE_ORDER := ["mensch", "elf", "zwerg"]

# ---------- Gegenstände ----------
# type: weapon / head / body / trinket / potion / material
# Waffen: skill = Fertigkeit, die beim Benutzen steigt; speed = Schläge pro Zeit (1 = normal);
# reach = Reichweite in Pixeln; arc = halbe Breite des Hiebs (Bogenmaß); req = Mindest-Stärke
const ITEMS := {
	"schwert_rostig": {"name": "Rostiges Schwert", "type": "weapon", "skill": "schwert", "dmg": 5.0, "speed": 1.0, "reach": 46.0, "arc": 1.2, "crit": 0.0, "value": 2},
	"schwert_eisen": {"name": "Eisenschwert", "type": "weapon", "skill": "schwert", "dmg": 9.0, "speed": 1.0, "reach": 48.0, "arc": 1.2, "crit": 0.02, "value": 25},
	"schwert_runen": {"name": "Runenklinge", "type": "weapon", "skill": "schwert", "dmg": 16.0, "speed": 1.05, "reach": 50.0, "arc": 1.25, "crit": 0.05, "value": 220},
	"axt": {"name": "Handaxt", "type": "weapon", "skill": "axt", "dmg": 11.0, "speed": 0.82, "reach": 44.0, "arc": 1.0, "crit": 0.06, "value": 20, "note": "Wuchtig: mehr Krits, langsamer"},
	"dolch": {"name": "Dolch", "type": "weapon", "skill": "dolch", "dmg": 4.5, "speed": 1.6, "reach": 36.0, "arc": 0.9, "crit": 0.12, "value": 15, "note": "Sehr schnell, viele Krits, kurze Reichweite"},
	"speer": {"name": "Jagdspeer", "type": "weapon", "skill": "speer", "dmg": 8.0, "speed": 0.9, "reach": 74.0, "arc": 0.45, "crit": 0.03, "value": 22, "note": "Große Reichweite, schmaler Stoß"},
	"zweihaender": {"name": "Zweihänder", "type": "weapon", "skill": "zweihand", "dmg": 20.0, "speed": 0.62, "reach": 58.0, "arc": 1.7, "crit": 0.04, "value": 60, "req": 12, "note": "Breiter, schwerer Hieb; braucht Stärke 12"},
	"kappe": {"name": "Lederkappe", "type": "head", "def": 0.03, "hp": 5.0, "value": 6},
	"helm": {"name": "Eisenhelm", "type": "head", "def": 0.07, "hp": 12.0, "value": 30},
	"lederwams": {"name": "Lederwams", "type": "body", "def": 0.06, "hp": 10.0, "value": 12},
	"kettenhemd": {"name": "Kettenhemd", "type": "body", "def": 0.12, "hp": 20.0, "value": 45, "speed": -6.0},
	"drachenpanzer": {"name": "Drachenpanzer", "type": "body", "def": 0.22, "hp": 60.0, "value": 600},
	"ring": {"name": "Ring der Flinkheit", "type": "trinket", "agility": 2, "value": 40},
	"amulett": {"name": "Blutamulett", "type": "trinket", "strength": 2, "hp": 10.0, "value": 50},
	"heiltrank": {"name": "Heiltrank", "type": "potion", "heal": 0.4, "value": 8, "stack": true},
	"grosser_heiltrank": {"name": "Großer Heiltrank", "type": "potion", "heal": 0.75, "value": 25, "stack": true},
	"krafttrank": {"name": "Krafttrank", "type": "potion", "effect": "kraft", "value": 30, "stack": true, "note": "60 Sekunden lang +25 % Schaden"},
	"gifttrank": {"name": "Klingengift", "type": "potion", "effect": "gift", "value": 15, "stack": true, "note": "30 Sekunden lang vergiften deine Treffer"},
	"heilkraut": {"name": "Heilkraut", "type": "material", "value": 2, "stack": true, "note": "Zutat für Heiltränke (Alchemie)"},
	"schattenmoos": {"name": "Schattenmoos", "type": "material", "value": 5, "stack": true, "note": "Wächst im Dunkelwald und in den Ruinen"},
	"feuerbluete": {"name": "Feuerblüte", "type": "material", "value": 12, "stack": true, "note": "Blüht nur in der Hitze des Drachenhorsts"},
	"wolfsfell": {"name": "Wolfsfell", "type": "material", "value": 3, "stack": true},
	"schattenfell": {"name": "Schattenfell", "type": "material", "value": 6, "stack": true},
	"goblinohr": {"name": "Goblinohr", "type": "material", "value": 4, "stack": true},
	"knochen": {"name": "Alter Knochen", "type": "material", "value": 5, "stack": true},
	"orkzahn": {"name": "Orkzahn", "type": "material", "value": 9, "stack": true},
	"drachenschuppe": {"name": "Drachenschuppe", "type": "material", "value": 40, "stack": true},
	"seelenstein": {"name": "Seelenstein", "type": "material", "value": 60, "stack": true},
}
const SLOTS := ["weapon", "head", "body", "trinket"]
const SLOT_NAMES := {"weapon": "Waffe", "head": "Kopf", "body": "Rüstung", "trinket": "Schmuck"}
# Seltenheit: Name, Farbe, Werte-Faktor, Grundchance
const RARITIES := [
	{"name": "Gewöhnlich", "color": Color(0.92, 0.92, 0.9), "mult": 1.0},     # weiß
	{"name": "Ungewöhnlich", "color": Color(0.35, 0.9, 0.35), "mult": 1.15},  # grün
	{"name": "Selten", "color": Color(0.3, 0.55, 1.0), "mult": 1.3},          # blau
	{"name": "Episch", "color": Color(0.72, 0.4, 1.0), "mult": 1.55},         # lila
	{"name": "Legendär", "color": Color(1.0, 0.6, 0.15), "mult": 1.9},        # orange
	{"name": "Mythisch", "color": Color(1.0, 0.22, 0.2), "mult": 2.4},        # rot
]
const INVENTORY_SIZE := 30

const SKILL_ORDER := ["schwert", "axt", "dolch", "speer", "zweihand", "block", "parade", "ausweichen", "verteidigung"]
const WEAPON_SKILLS := ["schwert", "axt", "dolch", "speer", "zweihand"]
const SKILLS := {
	"schwert": {"name": "Einhandschwert", "desc": "steigt durch Treffer mit Schwertern · mehr Schaden, mehr Krits"},
	"axt": {"name": "Axt", "desc": "steigt durch Treffer mit Äxten · mehr Schaden, mehr Krits"},
	"dolch": {"name": "Dolch", "desc": "steigt durch Treffer mit Dolchen · mehr Schaden, mehr Krits"},
	"speer": {"name": "Speer", "desc": "steigt durch Treffer mit Speeren · mehr Schaden, mehr Krits"},
	"zweihand": {"name": "Zweihandwaffen", "desc": "steigt durch Treffer mit Zweihändern · mehr Schaden, mehr Krits"},
	"block": {"name": "Blocken", "desc": "steigt durch Blocken · weniger Schaden und Ausdauerkosten"},
	"parade": {"name": "Perfekt-Block", "desc": "steigt durch Perfekt-Blocks · größeres Zeitfenster"},
	"ausweichen": {"name": "Ausweichen", "desc": "steigt durch knappes Ausweichen · billiger, länger unverwundbar"},
	"verteidigung": {"name": "Verteidigung", "desc": "steigt durch erlittene Treffer · weniger Schaden"},
}

# ---------- Aktive Fähigkeiten ----------
# Tasten 1–4 (Controller: Steuerkreuz). Platz 1+2 = Fähigkeiten der angelegten Waffe
# (freigeschaltet über die Waffen-Fertigkeit), Platz 3 = Rassen-Fähigkeit, Platz 4 = Beruf (später).
# cost = Ausdauer, cd = Abklingzeit in Sekunden, req = nötige Stufe der Waffen-Fertigkeit, mult = Schaden × Angriffskraft
const ABILITIES := {
	"wirbelhieb": {"name": "Wirbelhieb", "short": "Wirbel", "cost": 20.0, "cd": 6.0, "req": 1, "mult": 1.3,
		"desc": "Ein Hieb im Kreis trifft alle Gegner um dich herum."},
	"durchbohren": {"name": "Durchbohren", "short": "Bohren", "cost": 25.0, "cd": 10.0, "req": 10, "mult": 1.8,
		"desc": "Du stürmst nach vorn und triffst alles auf deinem Weg."},
	"spalter": {"name": "Spalter", "short": "Spalter", "cost": 20.0, "cd": 7.0, "req": 1, "mult": 2.2,
		"desc": "Ein wuchtiger Schlag, der den Gegner taumeln lässt."},
	"blutende_wunde": {"name": "Blutende Wunde", "short": "Blutung", "cost": 20.0, "cd": 12.0, "req": 10, "mult": 1.0,
		"desc": "Trifft vor dir und lässt die Getroffenen 6 Sekunden bluten."},
	"schattenschritt": {"name": "Schattenschritt", "short": "Schatten", "cost": 15.0, "cd": 8.0, "req": 1, "mult": 0.0,
		"desc": "Du springst hinter den nächsten Gegner. Dein nächster Treffer ist kritisch."},
	"giftklinge": {"name": "Giftklinge", "short": "Gift", "cost": 15.0, "cd": 18.0, "req": 10, "mult": 0.0,
		"desc": "8 Sekunden lang vergiften deine Treffer den Gegner."},
	"sturmstoss": {"name": "Sturmstoß", "short": "Stoß", "cost": 18.0, "cd": 6.0, "req": 1, "mult": 1.5,
		"desc": "Ein weiter Stoß in einer Linie, der Gegner zurückwirft."},
	"wurfspeer": {"name": "Wurfspeer", "short": "Wurf", "cost": 20.0, "cd": 8.0, "req": 10, "mult": 2.0,
		"desc": "Du schleuderst einen Speer weit nach vorn."},
	"erdbeben": {"name": "Erdbeben", "short": "Beben", "cost": 30.0, "cd": 10.0, "req": 1, "mult": 1.6,
		"desc": "Ein Schlag auf den Boden lässt alle Gegner vor dir taumeln."},
	"wirbelwind": {"name": "Wirbelwind", "short": "Wind", "cost": 35.0, "cd": 14.0, "req": 10, "mult": 0.8,
		"desc": "2 Sekunden lang drehst du dich und triffst immer wieder alles um dich."},
	"zweiter_atem": {"name": "Zweiter Atem", "short": "Atem", "cost": 0.0, "cd": 60.0, "req": 0, "mult": 0.0,
		"desc": "Menschen geben nicht auf: heilt 25 % Leben und füllt die Ausdauer."},
	"mondschritt": {"name": "Mondschritt", "short": "Mond", "cost": 0.0, "cd": 30.0, "req": 0, "mult": 0.0,
		"desc": "Elfen verschwinden im Licht: ein weiter Sprung, danach 3 Sekunden unsichtbar."},
	"steinhaut": {"name": "Steinhaut", "short": "Stein", "cost": 0.0, "cd": 40.0, "req": 0, "mult": 0.0,
		"desc": "Zwerge sind hart wie Fels: 6 Sekunden lang 60 % weniger Schaden."},
}
const WEAPON_ABILITIES := {
	"schwert": ["wirbelhieb", "durchbohren"], "axt": ["spalter", "blutende_wunde"], "dolch": ["schattenschritt", "giftklinge"],
	"speer": ["sturmstoss", "wurfspeer"], "zweihand": ["erdbeben", "wirbelwind"],
}
const RACE_ABILITY := {"mensch": "zweiter_atem", "elf": "mondschritt", "zwerg": "steinhaut"}

# ---------- Berufe ----------
# Berufe steigen durch Tun (Sammeln, Herstellen). Ab Stufe 5 gibt jeder Beruf eine Fähigkeit für Platz 4.
const PROFESSIONS := {
	"kraeuterkunde": {"name": "Kräuterkunde", "desc": "Kräuter in der Wildnis sammeln (E an einer Pflanze).", "ability": "kraeuterkauen"},
	"alchemie": {"name": "Alchemie", "desc": "Tränke brauen am Alchemietisch im Dorf.", "ability": "giftflasche"},
	"schmieden": {"name": "Schmiedekunst", "desc": "Rüstung und Waffen schmieden und verbessern am Amboss im Dorf.", "ability": "schaerfen"},
}
const PROF_ORDER := ["kraeuterkunde", "alchemie", "schmieden"]
const PROF_ABILITIES := {
	"kraeuterkauen": {"name": "Kräuter kauen", "prof": "kraeuterkunde", "lvl": 5, "cost": 0.0, "cd": 45.0, "req": 0, "mult": 0.0,
		"desc": "Kaut ein Heilkraut: heilt 30 % Leben über 6 Sekunden. Verbraucht 1 Heilkraut."},
	"giftflasche": {"name": "Giftflasche", "prof": "alchemie", "lvl": 5, "cost": 10.0, "cd": 15.0, "req": 0, "mult": 0.0,
		"desc": "Wirft eine Flasche auf den nächsten Gegner: Giftwolke, die alle darin vergiftet."},
	"schaerfen": {"name": "Schärfen", "prof": "schmieden", "lvl": 5, "cost": 0.0, "cd": 60.0, "req": 0, "mult": 0.0,
		"desc": "Du schärfst deine Waffe: 30 Sekunden +20 % Schaden und +10 % Krit."},
}
# Kräuter: Zone -> [[Kraut, Anzahl], …]; need = nötige Stufe in Kräuterkunde
const HERBS := {
	0: [["heilkraut", 4]], 1: [["heilkraut", 14]], 2: [["heilkraut", 5], ["schattenmoos", 10]],
	3: [["schattenmoos", 8]], 4: [["feuerbluete", 10]],
}
const HERB_NEED := {"heilkraut": 1, "schattenmoos": 5, "feuerbluete": 12}
# Rezepte: station = "alchemie" oder "schmieden"; lvl = nötige Berufsstufe; xp = Berufs-Erfahrung
const RECIPES := [
	{"id": "heiltrank", "station": "alchemie", "lvl": 1, "xp": 3, "in": {"heilkraut": 2}},
	{"id": "gifttrank", "station": "alchemie", "lvl": 3, "xp": 4, "in": {"schattenmoos": 1, "goblinohr": 2}},
	{"id": "grosser_heiltrank", "station": "alchemie", "lvl": 5, "xp": 6, "in": {"schattenmoos": 2, "heilkraut": 1}},
	{"id": "krafttrank", "station": "alchemie", "lvl": 10, "xp": 10, "in": {"feuerbluete": 2, "orkzahn": 1}},
	{"id": "kappe", "station": "schmieden", "lvl": 1, "xp": 3, "in": {"wolfsfell": 3}},
	{"id": "lederwams", "station": "schmieden", "lvl": 2, "xp": 5, "in": {"wolfsfell": 5}},
	{"id": "dolch", "station": "schmieden", "lvl": 3, "xp": 6, "in": {"knochen": 2, "wolfsfell": 1}},
	{"id": "axt", "station": "schmieden", "lvl": 3, "xp": 6, "in": {"knochen": 2, "goblinohr": 2}},
	{"id": "speer", "station": "schmieden", "lvl": 3, "xp": 6, "in": {"knochen": 3}},
	{"id": "schwert_eisen", "station": "schmieden", "lvl": 4, "xp": 8, "in": {"knochen": 3, "orkzahn": 2}},
	{"id": "helm", "station": "schmieden", "lvl": 5, "xp": 8, "in": {"orkzahn": 2, "knochen": 3}},
	{"id": "kettenhemd", "station": "schmieden", "lvl": 8, "xp": 12, "in": {"orkzahn": 4, "knochen": 4, "schattenfell": 2}},
	{"id": "zweihaender", "station": "schmieden", "lvl": 8, "xp": 12, "in": {"orkzahn": 5, "schattenfell": 2}},
	{"id": "_verbessern", "station": "schmieden", "lvl": 2, "xp": 10, "in": {}},
]
# Waffe verbessern: Seltenheit r -> r+1 (Mythisch nur als Beute)
const UPGRADE := [
	{"lvl": 2, "gold": 20, "in": {"orkzahn": 2}},
	{"lvl": 6, "gold": 60, "in": {"orkzahn": 4, "schattenfell": 2}},
	{"lvl": 12, "gold": 150, "in": {"drachenschuppe": 2, "seelenstein": 1}},
	{"lvl": 20, "gold": 400, "in": {"drachenschuppe": 5, "seelenstein": 3}},
]


# ---------- Pfade (Klassen, die man durch Taten lernt, nie auswählt) ----------
# ranks = nötige Pfad-Punkte für Rang 1, 2, 3. Rang 1 = Pfad betreten.
# Punkte gibt es für die passende Tat (deed) und für jede Nutzung einer Pfad-Fähigkeit.
const PATHS := {
	"berserker": {"name": "Berserker", "family": "Nahkampf", "ranks": [15, 40, 90],
		"how": "Besiege Gegner, während dein Leben unter 40 % ist.",
		"abilities": ["blutrausch", "kriegsschrei", "unbaendig"]},
	"paladin": {"name": "Paladin", "family": "Glaube und Natur", "ranks": [25, 70, 150],
		"how": "Halte stand: Perfekt-Blocks bringen dich auf diesen Pfad.",
		"abilities": ["heiliger_schild", "lichtschlag", "weihe"]},
	"assassine": {"name": "Assassine", "family": "Heimlichkeit und Fernkampf", "ranks": [15, 40, 90],
		"how": "Erledige Gegner mit einem kritischen Dolchtreffer.",
		"abilities": ["hinterhalt", "rauchbombe", "todesmarke"]},
	"runenmeister": {"name": "Runenmeister", "family": "Magie", "ranks": [30, 80, 160],
		"how": "Erwecke die alten Runen der Wegsteine (jeder Wegstein 10 Punkte).",
		"abilities": ["runenfalle", "runenbann", "runensturm"]},
	"gelehrter": {"name": "Gelehrter", "family": "Sonderformen", "ranks": [15, 25, 35],
		"how": "Studiere die Monster: die ersten 5 Siege über jede Art zählen.",
		"abilities": ["schwachstelle", "studie", "erkenntnis"]},
}
const PATH_ORDER := ["berserker", "paladin", "assassine", "runenmeister", "gelehrter"]
const PATH_FAMILIES := ["Nahkampf", "Magie", "Heimlichkeit und Fernkampf", "Glaube und Natur", "Sonderformen"]
const PATHS_PLANNED := 58   # so viele Pfade soll es einmal geben
# Kombi-Titel aus den zwei stärksten Pfaden (Reihenfolge egal)
const PATH_TITLES := {
	"berserker+paladin": "Kreuzritter", "assassine+berserker": "Schlächter", "berserker+runenmeister": "Runenkrieger",
	"berserker+gelehrter": "Kriegsherr", "assassine+paladin": "Inquisitor", "paladin+runenmeister": "Runenwächter",
	"gelehrter+paladin": "Ordensmeister", "assassine+runenmeister": "Schattenweber", "assassine+gelehrter": "Spion",
	"gelehrter+runenmeister": "Arkanist",
}
const PATH_ABILITIES := {
	"blutrausch": {"name": "Blutrausch", "path": "berserker", "rank": 1, "cost": 10.0, "cd": 25.0, "req": 0, "mult": 0.0,
		"desc": "10 Sekunden lang +40 % Schaden, aber du nimmst 20 % mehr Schaden."},
	"kriegsschrei": {"name": "Kriegsschrei", "path": "berserker", "rank": 2, "cost": 20.0, "cd": 18.0, "req": 0, "mult": 0.0,
		"desc": "Ein Brüllen lässt alle Gegner um dich 1,5 Sekunden taumeln."},
	"unbaendig": {"name": "Unbändig", "path": "berserker", "rank": 3, "cost": 15.0, "cd": 30.0, "req": 0, "mult": 0.0,
		"desc": "8 Sekunden lang heilt dich jeder Treffer um 20 % des Schadens."},
	"heiliger_schild": {"name": "Heiliger Schild", "path": "paladin", "rank": 1, "cost": 15.0, "cd": 25.0, "req": 0, "mult": 0.0,
		"desc": "Ein Lichtschild fängt 8 Sekunden lang Schaden ab (30 % deines Lebens)."},
	"lichtschlag": {"name": "Lichtschlag", "path": "paladin", "rank": 2, "cost": 18.0, "cd": 8.0, "req": 0, "mult": 1.8,
		"desc": "Ein heiliger Hieb nach vorn, der dich um 10 % heilt."},
	"weihe": {"name": "Weihe", "path": "paladin", "rank": 3, "cost": 25.0, "cd": 20.0, "req": 0, "mult": 0.35,
		"desc": "5 Sekunden geweihter Boden: schadet Gegnern und heilt dich."},
	"hinterhalt": {"name": "Hinterhalt", "path": "assassine", "rank": 1, "cost": 15.0, "cd": 8.0, "req": 0, "mult": 1.4,
		"desc": "Ein Stich nach vorn. Von hinten dreifacher Schaden."},
	"rauchbombe": {"name": "Rauchbombe", "path": "assassine", "rank": 2, "cost": 15.0, "cd": 22.0, "req": 0, "mult": 0.0,
		"desc": "Gegner um dich verlieren dich aus den Augen und taumeln."},
	"todesmarke": {"name": "Todesmarke", "path": "assassine", "rank": 3, "cost": 20.0, "cd": 25.0, "req": 0, "mult": 2.0,
		"desc": "Markiert ein Ziel. Nach 4 Sekunden platzt die Marke und verursacht viel Schaden."},
	"runenfalle": {"name": "Runenfalle", "path": "runenmeister", "rank": 1, "cost": 15.0, "cd": 10.0, "req": 0, "mult": 2.0,
		"desc": "Legt eine Rune auf den Boden, die explodiert, wenn ein Gegner sie betritt."},
	"runenbann": {"name": "Runenbann", "path": "runenmeister", "rank": 2, "cost": 25.0, "cd": 20.0, "req": 0, "mult": 0.0,
		"desc": "Ein Runenkreis bannt alle Gegner um dich 2 Sekunden lang."},
	"runensturm": {"name": "Runensturm", "path": "runenmeister", "rank": 3, "cost": 30.0, "cd": 18.0, "req": 0, "mult": 1.2,
		"desc": "Fünf Runen explodieren nacheinander rund um dich."},
	"schwachstelle": {"name": "Schwachstelle", "path": "gelehrter", "rank": 1, "cost": 10.0, "cd": 12.0, "req": 0, "mult": 0.0,
		"desc": "Du erkennst die Schwäche des nächsten Gegners: 10 Sekunden +35 % Schaden gegen ihn."},
	"studie": {"name": "Studie", "path": "gelehrter", "rank": 2, "cost": 0.0, "cd": 90.0, "req": 0, "mult": 0.0,
		"desc": "30 Sekunden lang +50 % Erfahrung und schnellere Fertigkeiten."},
	"erkenntnis": {"name": "Erkenntnis", "path": "gelehrter", "rank": 3, "cost": 0.0, "cd": 60.0, "req": 0, "mult": 0.0,
		"desc": "Alle anderen Fähigkeiten sind sofort wieder bereit."},
}


# Tastenbelegung. Tastatur/Maus und Controller (Xbox-Belegung; PlayStation entsprechend).
static func setup_input() -> void:
	if InputMap.has_action("move_up") and InputMap.action_get_events("move_up").size() > 0:
		return  # schon eingerichtet (z. B. nach „Neues Spiel“)
	# Bewegen
	_keys("move_up", [KEY_W, KEY_UP])
	_keys("move_down", [KEY_S, KEY_DOWN])
	_keys("move_left", [KEY_A, KEY_LEFT])
	_keys("move_right", [KEY_D, KEY_RIGHT])
	_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_axis("move_up", JOY_AXIS_LEFT_Y, -1.0)
	_axis("move_down", JOY_AXIS_LEFT_Y, 1.0)
	# Fähigkeiten: Tasten 1–4, Controller-Steuerkreuz (links, oben, rechts, unten)
	_keys("ability_1", [KEY_1])
	_keys("ability_2", [KEY_2])
	_keys("ability_3", [KEY_3])
	_keys("ability_4", [KEY_4])
	_joy("ability_1", JOY_BUTTON_DPAD_LEFT)
	_joy("ability_2", JOY_BUTTON_DPAD_UP)
	_joy("ability_3", JOY_BUTTON_DPAD_RIGHT)
	_joy("ability_4", JOY_BUTTON_DPAD_DOWN)
	# Pfad-Fähigkeiten: Tasten 5–8 (Controller: LB halten + Steuerkreuz)
	_keys("ability_5", [KEY_5])
	_keys("ability_6", [KEY_6])
	_keys("ability_7", [KEY_7])
	_keys("ability_8", [KEY_8])
	_keys("paths", [KEY_P])
	# Kampf
	_keys("attack", [KEY_J])
	_mouse("attack", MOUSE_BUTTON_LEFT)
	_joy("attack", JOY_BUTTON_X)
	_axis("attack", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_keys("block", [KEY_K])
	_mouse("block", MOUSE_BUTTON_RIGHT)
	_joy("block", JOY_BUTTON_RIGHT_SHOULDER)
	_axis("block", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_keys("dodge", [KEY_SPACE, KEY_SHIFT])
	_joy("dodge", JOY_BUTTON_A)
	_joy("dodge", JOY_BUTTON_B)
	# Fenster und Welt
	_keys("interact", [KEY_E])
	_keys("inventory", [KEY_I])
	_joy("inventory", JOY_BUTTON_Y)   # Y: Inventar (am Wegstein: Reisen)
	_keys("potion", [KEY_Q])
	_joy("potion", JOY_BUTTON_RIGHT_STICK)
	_keys("drop", [KEY_X, KEY_DELETE])
	_joy("drop", JOY_BUTTON_X)
	_joy("interact", JOY_BUTTON_Y)
	_keys("status", [KEY_TAB, KEY_C])
	_joy("status", JOY_BUTTON_LEFT_SHOULDER)
	_keys("map", [KEY_M])
	_joy("map", JOY_BUTTON_BACK)
	_keys("menu", [KEY_ESCAPE])
	_joy("menu", JOY_BUTTON_START)
	_keys("toggle_hint", [KEY_H])
	_keys("help", [KEY_F1])
	_keys("new_game", [KEY_F9])
	_keys("toggle_view", [KEY_F3])
	# In Menüs
	_keys("ui_up_alt", [KEY_W, KEY_UP])
	_keys("ui_down_alt", [KEY_S, KEY_DOWN])
	_keys("ui_left_alt", [KEY_A, KEY_LEFT])
	_keys("ui_right_alt", [KEY_D, KEY_RIGHT])
	_joy("ui_up_alt", JOY_BUTTON_DPAD_UP)
	_joy("ui_down_alt", JOY_BUTTON_DPAD_DOWN)
	_joy("ui_left_alt", JOY_BUTTON_DPAD_LEFT)
	_joy("ui_right_alt", JOY_BUTTON_DPAD_RIGHT)
	_axis("ui_up_alt", JOY_AXIS_LEFT_Y, -1.0)
	_axis("ui_down_alt", JOY_AXIS_LEFT_Y, 1.0)
	_axis("ui_left_alt", JOY_AXIS_LEFT_X, -1.0)
	_axis("ui_right_alt", JOY_AXIS_LEFT_X, 1.0)
	_keys("confirm", [KEY_ENTER, KEY_KP_ENTER, KEY_E, KEY_SPACE])
	_joy("confirm", JOY_BUTTON_A)
	_keys("cancel", [KEY_ESCAPE, KEY_BACKSPACE])
	_joy("cancel", JOY_BUTTON_B)


static func _ensure(a: String) -> void:
	if not InputMap.has_action(a):
		InputMap.add_action(a, 0.4)


static func _keys(a: String, keys: Array) -> void:
	_ensure(a)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(a, ev)


static func _mouse(a: String, b: int) -> void:
	_ensure(a)
	var ev := InputEventMouseButton.new()
	ev.button_index = b
	InputMap.action_add_event(a, ev)


static func _joy(a: String, b: int) -> void:
	_ensure(a)
	var ev := InputEventJoypadButton.new()
	ev.button_index = b
	InputMap.action_add_event(a, ev)


static func _axis(a: String, axis: int, v: float) -> void:
	_ensure(a)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = v
	InputMap.action_add_event(a, ev)


# Hilfsfunktion: Kreissektor als Polygon (für Angriffsflächen)
static func sector(center: Vector2, angle: float, half: float, r: float, segs: int = 16) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(center)
	for i in segs + 1:
		var a := angle - half + 2.0 * half * float(i) / float(segs)
		pts.append(center + Vector2.RIGHT.rotated(a) * maxf(r, 1.0))
	return pts
