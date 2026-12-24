extends Node
class_name SpySoundEngine

## Small procedural sound engine.  The browser original synthesized everything
## with Web Audio; Godot receives the same kind of generative soundtrack and
## tactile cues without requiring external audio downloads.

var music_volume := 0.72
var sfx_volume := 0.75
var muted := false
var music_wanted := false
var current_zone := "rental"
var music_player: AudioStreamPlayer
var sfx_players: Array = []
var sfx_index := 0
var music_stream: AudioStreamWAV
var cache: Dictionary = {}
var rate := 11025

func _ready() -> void:
	music_player = AudioStreamPlayer.new()
	music_player.name = "ExperimentalSoundtrack"
	add_child(music_player)
	music_player.finished.connect(_on_music_finished)
	for i in range(5):
		var player := AudioStreamPlayer.new()
		player.name = "SFX" + str(i)
		add_child(player)
		sfx_players.append(player)
	_apply_volumes()

func _apply_volumes() -> void:
	if music_player != null:
		music_player.volume_db = _volume_db(music_volume)
	for player in sfx_players:
		player.volume_db = _volume_db(sfx_volume)

func _volume_db(value: float) -> float:
	if muted or value <= 0.001:
		return -80.0
	return linear_to_db(value)

func set_music_volume(value: float) -> void:
	music_volume = clampf(value, 0.0, 1.0)
	_apply_volumes()

func set_sfx_volume(value: float) -> void:
	sfx_volume = clampf(value, 0.0, 1.0)
	_apply_volumes()

func set_muted(value: bool) -> void:
	muted = value
	_apply_volumes()

func toggle_mute() -> bool:
	set_muted(not muted)
	return muted

func is_muted() -> bool:
	return muted

func set_zone(zone: String) -> void:
	current_zone = zone
	if music_player != null:
		match zone:
			"underpass":
				music_player.pitch_scale = 0.94
			"railway":
				music_player.pitch_scale = 1.06
			"village":
				music_player.pitch_scale = 0.88
			"house":
				music_player.pitch_scale = 0.82
			_:
				music_player.pitch_scale = 1.0

func unlock_and_resume(should_play_music: bool = false) -> void:
	if should_play_music:
		start_music()

func start_music() -> void:
	music_wanted = true
	if music_stream == null:
		music_stream = _build_music()
	if music_player != null and music_stream != null:
		music_player.stream = music_stream
		if not music_player.playing:
			music_player.play()

func stop_music() -> void:
	music_wanted = false
	if music_player != null:
		music_player.stop()

func _on_music_finished() -> void:
	if music_wanted and music_player != null:
		music_player.play()

func _new_wav(data: PackedByteArray, samples: int, loop: bool = false) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples
	return stream

func _tone(frequency: float, duration: float, kind: String = "sine", volume: float = 0.22, noise_amount: float = 0.0, seed_value: int = 1) -> AudioStreamWAV:
	var key := "%s_%.3f_%.3f_%.3f_%.3f_%d" % [kind, frequency, duration, volume, noise_amount, seed_value]
	if cache.has(key):
		return cache[key]
	var count := maxi(1, int(rate * duration))
	var data := PackedByteArray()
	data.resize(count * 2)
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	for i in range(count):
		var t := float(i) / float(rate)
		var phase := TAU * frequency * t
		var sample := 0.0
		match kind:
			"square":
				sample = 1.0 if sin(phase) >= 0.0 else -1.0
			"triangle":
				sample = asin(sin(phase)) * 0.6366
			"noise":
				sample = random.randf_range(-1.0, 1.0)
			"pluck":
				sample = sin(phase) * 0.7 + sin(phase * 2.01) * 0.2
			_:
				sample = sin(phase)
		sample += random.randf_range(-1.0, 1.0) * noise_amount
		var attack := minf(1.0, t * 90.0)
		var release := minf(1.0, maxf(0.0, duration - t) * 35.0)
		var envelope := attack * release
		if kind == "pluck":
			envelope *= exp(-t * 5.0)
		var value := int(clampf(sample * envelope * volume, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, value)
	var stream := _new_wav(data, count)
	cache[key] = stream
	return stream

func _play(stream: AudioStreamWAV) -> void:
	if stream == null or sfx_players.is_empty():
		return
	var player: AudioStreamPlayer = sfx_players[sfx_index % sfx_players.size()]
	sfx_index += 1
	player.stream = stream
	player.volume_db = _volume_db(sfx_volume)
	player.play()

func play_footstep(surface: String = "concrete") -> void:
	match surface:
		"gravel":
			_play(_tone(115.0, 0.11, "noise", 0.18, 0.35, 21))
		"wood":
			_play(_tone(145.0, 0.12, "triangle", 0.2, 0.08, 22))
		"brush":
			_play(_tone(880.0, 0.16, "noise", 0.11, 0.7, 23))
		_:
			_play(_tone(95.0, 0.09, "noise", 0.14, 0.25, 24))

func play_paper_flip() -> void:
	_play(_tone(1250.0, 0.18, "noise", 0.12, 0.55, 31))

func play_clock_tick() -> void:
	_play(_tone(1800.0, 0.045, "square", 0.07, 0.0, 32))

func play_sketch_toggle(active: bool) -> void:
	_play(_tone(440.0 if active else 330.0, 0.16, "triangle", 0.13, 0.03, 33))

func play_dice_roll(success: bool) -> void:
	_play(_tone(180.0, 0.12, "noise", 0.2, 0.5, 34))
	_play(_tone(660.0 if success else 220.0, 0.28, "pluck", 0.16, 0.0, 35))

func play_dialogue_click() -> void:
	_play(_tone(540.0, 0.055, "triangle", 0.09, 0.0, 36))

func play_scene_transition() -> void:
	_play(_tone(110.0, 0.5, "triangle", 0.16, 0.05, 37))
	_play(_tone(440.0, 0.65, "pluck", 0.1, 0.0, 38))

func play_passive_chime() -> void:
	_play(_tone(880.0, 0.35, "sine", 0.12, 0.0, 39))
	_play(_tone(1320.0, 0.42, "sine", 0.08, 0.0, 40))

func play_brush_rustle() -> void:
	_play(_tone(1100.0, 0.24, "noise", 0.12, 0.75, 41))

func play_phone_static() -> void:
	_play(_tone(70.0, 0.65, "noise", 0.16, 0.85, 42))
	_play(_tone(1200.0, 0.08, "square", 0.05, 0.0, 43))

func _build_music() -> AudioStreamWAV:
	# Eight-second generative loop: motorik kick, microtonal bass and a free
	# reed-like upper voice.  It is deliberately quiet under the literary text.
	var duration := 8.0
	var count := int(rate * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var random := RandomNumberGenerator.new()
	random.seed = 1989
	var bass_notes := [55.0, 55.0, 61.735, 55.0, 73.416, 61.735, 55.0, 49.0]
	for i in range(count):
		var t := float(i) / float(rate)
		var beat := fmod(t, 0.5)
		var bar := int(t / 1.0) % bass_notes.size()
		var kick := sin(TAU * (48.0 + 70.0 * exp(-beat * 24.0)) * beat) * exp(-beat * 18.0)
		var bass_phase := TAU * float(bass_notes[bar]) * t
		var bass := (sin(bass_phase) * 0.55 + sin(bass_phase * 2.0) * 0.15) * (0.45 + 0.55 * sin(TAU * t * 0.25) * 0.5 + 0.275)
		var organ := sin(TAU * 220.0 * t + sin(TAU * 0.125 * t) * 0.8) * 0.055
		organ += sin(TAU * 277.183 * t) * 0.035
		var hat := random.randf_range(-1.0, 1.0) * exp(-fmod(t, 0.25) * 45.0) * 0.045
		var sample := (kick * 0.24 + bass * 0.17 + organ + hat) * 0.72
		var value := int(clampf(sample, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, value)
	return _new_wav(data, count, true)
