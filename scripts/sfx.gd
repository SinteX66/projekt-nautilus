# Geräusche, die das Spiel selbst erzeugt (keine fremden Sounddateien nötig).
# Jeder Klang wird einmal beim Start als kurze Wellenform berechnet.
# Benutzung: main.sfx("hit")
extends Node

const RATE := 22050
const VOICES := 10

var streams := {}
var players := []
var next := 0
var last_play := {}   # gleicher Klang nicht öfter als alle 40 ms


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var ap := AudioStreamPlayer.new()
		add_child(ap)
		players.append(ap)
	streams["swing"] = _make(0.16, func(t, k): return _noise() * _env(k, 0.02, 0.9) * 0.35 * (0.4 + 0.6 * sin(k * PI)))
	streams["hit"] = _make(0.14, func(t, k): return (sin(TAU * lerpf(160.0, 60.0, k) * t) * 0.8 + _noise() * 0.5 * (1.0 - k)) * _env(k, 0.005, 0.6))
	streams["crit"] = _make(0.2, func(t, k): return (sin(TAU * lerpf(220.0, 70.0, k) * t) + _noise() * 0.6 * (1.0 - k) + sin(TAU * 1200.0 * t) * 0.2 * (1.0 - k)) * _env(k, 0.005, 0.5) * 0.8)
	streams["block"] = _make(0.22, func(t, k): return (sin(TAU * 880.0 * t) * 0.5 + sin(TAU * 1320.0 * t) * 0.35 + _noise() * 0.3 * maxf(0.0, 1.0 - k * 8.0)) * _env(k, 0.003, 0.25))
	streams["perfect"] = _make(0.5, func(t, k): return (sin(TAU * 1046.5 * t) * 0.5 + sin(TAU * 1568.0 * t) * 0.35 + sin(TAU * 2093.0 * t) * 0.2) * _env(k, 0.003, 0.35))
	streams["hurt"] = _make(0.2, func(t, k): return (sin(TAU * lerpf(110.0, 50.0, k) * t) + _noise() * 0.4) * _env(k, 0.005, 0.5) * 0.8)
	streams["pickup"] = _make(0.12, func(t, k): return _sq(lerpf(660.0, 990.0, k), t) * _env(k, 0.005, 0.6) * 0.25)
	streams["rare"] = _make(0.6, func(t, k): return _arp([523.3, 659.3, 784.0, 1046.5], t, k) * _env(k, 0.003, 0.5) * 0.4)
	streams["potion"] = _make(0.35, func(t, k): return sin(TAU * (300.0 + 200.0 * sin(TAU * 18.0 * t)) * t) * _env(k, 0.01, 0.6) * 0.35)
	streams["levelup"] = _make(0.9, func(t, k): return _arp([392.0, 523.3, 659.3, 784.0, 1046.5], t, k) * _env(k, 0.003, 0.7) * 0.45)
	streams["ability"] = _make(0.3, func(t, k): return (_noise() * 0.4 + sin(TAU * lerpf(300.0, 900.0, k) * t) * 0.3) * _env(k, 0.02, 0.7) * 0.5)
	streams["equip"] = _make(0.1, func(t, k): return (_noise() * 0.4 + sin(TAU * 520.0 * t) * 0.4) * _env(k, 0.002, 0.3))
	streams["kill"] = _make(0.25, func(t, k): return (sin(TAU * lerpf(200.0, 40.0, k) * t) * 0.6 + _noise() * 0.3 * (1.0 - k)) * _env(k, 0.005, 0.8) * 0.6)
	streams["waystone"] = _make(1.2, func(t, k): return (sin(TAU * 261.6 * t) * 0.4 + sin(TAU * 392.0 * t) * 0.3 + sin(TAU * 523.3 * t * (1.0 + 0.003 * sin(TAU * 5.0 * t))) * 0.3) * _env(k, 0.05, 0.9) * 0.5)
	streams["ui"] = _make(0.05, func(t, k): return _sq(880.0, t) * _env(k, 0.002, 0.5) * 0.12)


func _noise() -> float:
	return randf() * 2.0 - 1.0


func _sq(f: float, t: float) -> float:
	return 1.0 if fmod(t * f, 1.0) < 0.5 else -1.0


# Tonfolge (Arpeggio) über die Länge verteilt
func _arp(notes: Array, t: float, k: float) -> float:
	var i := mini(notes.size() - 1, int(k * notes.size() * 1.6))
	return sin(TAU * float(notes[i]) * t) * 0.7 + sin(TAU * float(notes[i]) * 2.0 * t) * 0.15


# Lautstärke-Hüllkurve: schneller Anstieg, dann Abklingen
func _env(k: float, attack: float, release: float) -> float:
	if k < attack:
		return k / attack
	return pow(maxf(0.0, 1.0 - (k - attack) / (1.0 - attack)), 1.0 + release * 3.0)


func _make(length: float, fn: Callable) -> AudioStreamWAV:
	var n := int(length * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		var k := float(i) / float(n)
		var v: float = clampf(float(fn.call(t, k)), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s


func play(name: String, pitch: float = 1.0, vol_db: float = 0.0) -> void:
	if not streams.has(name):
		return
	var now := Time.get_ticks_msec()
	if now - int(last_play.get(name, -1000)) < 40:
		return
	last_play[name] = now
	var ap: AudioStreamPlayer = players[next]
	next = (next + 1) % VOICES
	ap.stream = streams[name]
	ap.pitch_scale = pitch * randf_range(0.94, 1.06)
	ap.volume_db = vol_db
	ap.play()
