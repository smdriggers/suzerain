class_name Sfx
extends Node
## Placeholder sound effects, synthesized at startup — no audio files needed.
## Positional (3D, heard from the camera) so distant fights are quieter. Rate-limited so big battles don't clip.
## M toggles mute.

const MIX_RATE := 22050
const POOL_SIZE := 16
## Minimum seconds between two plays of the same sound.
const MIN_GAP := {
	"hit": 0.06, "castle_hit": 0.15, "arrow": 0.08, "death": 0.05,
}

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer3D] = []
var _ui_player: AudioStreamPlayer
var _last_played: Dictionary = {}
var _next := 0


func _ready() -> void:
	_streams = {
		"hit": _make(0.09, _hit),
		"castle_hit": _make(0.25, _thud),
		"arrow": _make(0.14, _swish),
		"death": _make(0.22, _death),
		"place": _make(0.08, _place),
		"coin": _make(0.22, _coin),
		"select": _make(0.03, _tick),
		"horn": _make(1.3, _horn),
		"victory": _make(1.2, _victory),
		"defeat": _make(1.6, _defeat),
		"fall": _make(0.7, _fall),
	}
	for i in POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 25.0
		p.max_distance = 80.0
		add_child(p)
		_players.append(p)
	_ui_player = AudioStreamPlayer.new()
	add_child(_ui_player)


func _exit_tree() -> void:
	for p in _players:
		p.stop()
		p.stream = null
	_ui_player.stop()
	_ui_player.stream = null


## World sound at `pos`.
func play(sound: String, pos: Vector2, volume_db := -6.0) -> void:
	if not _streams.has(sound) or not _ready_to_play(sound):
		return
	var p := _players[_next]
	_next = (_next + 1) % POOL_SIZE
	p.stream = _streams[sound]
	p.position = View3D.to3(pos)
	p.volume_db = volume_db
	p.pitch_scale = randf_range(0.9, 1.1)
	p.play()


## Non-positional sound (UI, announcements).
func play_ui(sound: String, volume_db := -4.0) -> void:
	if not _streams.has(sound):
		return
	_ui_player.stream = _streams[sound]
	_ui_player.volume_db = volume_db
	_ui_player.play()


func toggle_mute() -> bool:
	var muted := not AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0, muted)
	return muted


func _ready_to_play(sound: String) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last_played.get(sound, -1.0)) < float(MIN_GAP.get(sound, 0.0)):
		return false
	_last_played[sound] = now
	return true


# --- Synthesis ---------------------------------------------------------------

## Renders `seconds` of audio by calling `f(t, k)` per sample (t = seconds, k = 0..1 progress).
func _make(seconds: float, f: Callable) -> AudioStreamWAV:
	var n := int(seconds * MIX_RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / MIX_RATE
		var v := clampf(f.call(t, float(i) / n), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


static func _env(k: float, attack := 0.02) -> float:
	return minf(k / attack, 1.0) * pow(1.0 - k, 2.0)


func _hit(t: float, k: float) -> float:
	var noise := randf_range(-1, 1) * pow(1.0 - k, 6.0)
	var ring := sin(TAU * 1800.0 * t) * 0.4 + sin(TAU * 2650.0 * t) * 0.25
	return (noise * 0.6 + ring * pow(1.0 - k, 3.0)) * 0.7


func _thud(t: float, k: float) -> float:
	var freq := lerpf(110.0, 45.0, k)
	return (sin(TAU * freq * t) * 0.9 + randf_range(-1, 1) * 0.3 * pow(1.0 - k, 8.0)) * _env(k, 0.01)


func _swish(t: float, k: float) -> float:
	return randf_range(-1, 1) * sin(PI * k) * 0.35 + sin(TAU * lerpf(1400.0, 900.0, k) * t) * 0.1 * (1.0 - k)


func _death(t: float, k: float) -> float:
	var freq := lerpf(320.0, 110.0, k)
	return (sin(TAU * freq * t) + 0.3 * sin(TAU * freq * 2.01 * t)) * 0.4 * _env(k)


func _place(t: float, k: float) -> float:
	return (sin(TAU * lerpf(220.0, 140.0, k) * t) * 0.7 + randf_range(-1, 1) * 0.2) * pow(1.0 - k, 4.0)


func _coin(t: float, k: float) -> float:
	var freq := 1320.0 if k < 0.35 else 1760.0
	return sin(TAU * freq * t) * 0.35 * pow(1.0 - fmod(k, 0.35) / 0.65, 2.0)


func _tick(t: float, k: float) -> float:
	return sin(TAU * 900.0 * t) * 0.3 * (1.0 - k)


func _horn(t: float, k: float) -> float:
	var freq := 196.0 * (1.0 + 0.01 * sin(TAU * 5.0 * t))
	var v := 0.0
	for h in range(1, 6):
		v += sin(TAU * freq * h * t) / h
	return v * 0.3 * minf(k / 0.15, 1.0) * minf((1.0 - k) / 0.25, 1.0)


func _arp(t: float, k: float, notes: Array) -> float:
	var idx := mini(int(k * notes.size()), notes.size() - 1)
	var local := fmod(k * notes.size(), 1.0)
	var freq: float = notes[idx]
	var sustain := 1.0 if idx == notes.size() - 1 else 1.0 - local * 0.6
	return (sin(TAU * freq * t) + 0.3 * sin(TAU * freq * 2.0 * t)) * 0.3 * sustain * minf((1.0 - k) / 0.2, 1.0)


func _victory(t: float, k: float) -> float:
	return _arp(t, k, [523.25, 659.25, 783.99, 1046.5])


func _defeat(t: float, k: float) -> float:
	return _arp(t, k, [392.0, 349.23, 311.13, 261.63])


func _fall(t: float, k: float) -> float:
	return (randf_range(-1, 1) * 0.6 + sin(TAU * lerpf(90.0, 30.0, k) * t) * 0.6) * pow(1.0 - k, 1.5) * 0.8
