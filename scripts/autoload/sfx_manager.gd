extends Node
## Audio manager: loads optional assets/audio/ files or falls back to procedural retro AudioStreamWAV SFX.

const MIX_RATE: int = 44100

@export var master_volume_db: float = -4.0
@export var pool_size: int = 16
@export var shoot_min_interval: float = 0.02
@export var bounce_min_interval: float = 0.028

var is_muted: bool = false

var _streams: Dictionary = {}
var _source_types: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_idx: int = 0
var _last_play_ms: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _pitch_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 20261207
	_pitch_rng.randomize()
	_allocate_player_pool()
	_load_or_synthesize_all()


func _allocate_player_pool() -> void:
	for i: int in range(maxi(1, pool_size)):
		var player := AudioStreamPlayer.new()
		player.name = "SfxVoice_%d" % i
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_players.append(player)


func _load_or_synthesize_all() -> void:
	_streams.clear()
	_source_types.clear()

	for key_var: Variant in GameConfig.SFX_BASE_PATHS.keys():
		var sfx_name: StringName = key_var as StringName
		var base_path: String = str(GameConfig.SFX_BASE_PATHS[sfx_name])
		var file_stream: AudioStream = _try_load_audio_file(base_path)
		if file_stream != null:
			_streams[sfx_name] = file_stream
			_source_types[sfx_name] = "file"
		else:
			_streams[sfx_name] = _synthesize_sfx(sfx_name)
			_source_types[sfx_name] = "procedural"


func _try_load_audio_file(base_path: String) -> AudioStream:
	for ext: String in [".wav", ".ogg"]:
		var full_path: String = base_path + ext
		if ResourceLoader.exists(full_path):
			var stream: AudioStream = ResourceLoader.load(full_path) as AudioStream
			if stream != null:
				return stream
	return null


func _synthesize_sfx(sfx_name: StringName) -> AudioStreamWAV:
	match sfx_name:
		&"shoot":
			return _synth_shoot()
		&"bounce":
			return _synth_bounce()
		&"explode":
			return _synth_explode()
		&"round_win":
			return _synth_round_win()
		&"draw":
			return _synth_draw()
		&"pickup":
			return _synth_pickup()
		&"ui_hover":
			return _synth_ui_hover()
		&"ui_click":
			return _synth_ui_click()
		&"countdown_tick":
			return _synth_countdown_tick()
		&"bullet_expire":
			return _synth_bullet_expire()
		&"radar_ping":
			return _synth_radar_ping()
		&"match_start":
			return _synth_match_start()
		&"laser_fire":
			return _synth_laser_fire()
		&"frag_burst":
			return _synth_frag_burst()
		&"shield_break":
			return _synth_shield_break()
		&"missile_fire":
			return _synth_missile_fire()
		&"portal_warp":
			return _synth_portal_warp()
		&"sudden_death":
			return _synth_sudden_death()
		_:
			return _synth_bounce()


func _synth_shoot() -> AudioStreamWAV:
	var duration: float = 0.15
	var count: int = int(round(duration * float(MIX_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	var lp_noise: float = 0.0
	var dt: float = 1.0 / float(MIX_RATE)

	for i: int in range(count):
		var t: float = float(i) * dt
		var freq: float = 56.0 + (190.0 - 56.0) * exp(-26.0 * t)
		phase += TAU * freq * dt
		var body: float = sin(phase) * exp(-21.0 * t)

		var raw_noise: float = _rng.randf_range(-1.0, 1.0)
		lp_noise = lerpf(lp_noise, raw_noise, 0.28)
		var punch: float = lp_noise * exp(-34.0 * t) * 0.55

		samples[i] = tanh((body * 0.85 + punch) * 1.15) * 0.82
	return _encode_wav(samples)


func _synth_bounce() -> AudioStreamWAV:
	var duration: float = 0.08
	var count: int = int(round(duration * float(MIX_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	var dt: float = 1.0 / float(MIX_RATE)

	for i: int in range(count):
		var t: float = float(i) * dt
		var u: float = clampf(t / 0.018, 0.0, 1.0)
		var freq: float = lerpf(620.0, 960.0, u) if t < 0.018 else lerpf(960.0, 760.0, clampf((t - 0.018) / 0.04, 0.0, 1.0))
		phase += TAU * freq * dt
		var env: float = exp(-42.0 * t)
		var tone: float = sin(phase) * 0.8 + sin(phase * 2.0) * 0.2
		samples[i] = tone * env * 0.78
	return _encode_wav(samples)


func _synth_explode() -> AudioStreamWAV:
	var duration: float = 0.45
	var count: int = int(round(duration * float(MIX_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	var lp1: float = 0.0
	var lp2: float = 0.0
	var dt: float = 1.0 / float(MIX_RATE)

	for i: int in range(count):
		var t: float = float(i) * dt
		var freq: float = 26.0 + (110.0 - 26.0) * exp(-12.0 * t)
		phase += TAU * freq * dt
		var sub_boom: float = sin(phase) * exp(-7.5 * t) * 0.65

		var white: float = _rng.randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, white, 0.14)
		lp2 = lerpf(lp2, lp1, 0.22)
		var rumble: float = lp2 * exp(-5.5 * t) * 0.95
		var crack: float = lp1 * exp(-24.0 * t) * 0.45

		samples[i] = tanh((sub_boom + rumble + crack) * 1.35) * 0.85
	return _encode_wav(samples)


func _synth_round_win() -> AudioStreamWAV:
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.50]
	var note_dur: float = 0.105
	var tail_dur: float = 0.185
	var total_dur: float = note_dur * 3.0 + tail_dur
	return _synth_arpeggio(notes, note_dur, tail_dur, total_dur)


func _synth_draw() -> AudioStreamWAV:
	var notes: Array[float] = [329.63, 311.13, 261.63]
	var note_dur: float = 0.12
	var tail_dur: float = 0.16
	var total_dur: float = note_dur * 2.0 + tail_dur
	return _synth_arpeggio(notes, note_dur, tail_dur, total_dur)


func _synth_pickup() -> AudioStreamWAV:
	var notes: Array[float] = [520.0, 780.0, 1040.0]
	var note_dur: float = 0.055
	var tail_dur: float = 0.07
	var total_dur: float = note_dur * 2.0 + tail_dur
	return _synth_arpeggio(notes, note_dur, tail_dur, total_dur)


func _synth_ui_hover() -> AudioStreamWAV:
	var duration: float = 0.035
	var count: int = int(round(duration * float(MIX_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	var dt: float = 1.0 / float(MIX_RATE)
	for i: int in range(count):
		var t: float = float(i) * dt
		var freq: float = lerpf(980.0, 1240.0, clampf(t / duration, 0.0, 1.0))
		phase += TAU * freq * dt
		samples[i] = sin(phase) * exp(-85.0 * t) * 0.48
	return _encode_wav(samples)


func _synth_ui_click() -> AudioStreamWAV:
	var duration: float = 0.06
	var count: int = int(round(duration * float(MIX_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	var lp: float = 0.0
	var dt: float = 1.0 / float(MIX_RATE)
	for i: int in range(count):
		var t: float = float(i) * dt
		var freq: float = lerpf(680.0, 440.0, clampf(t / 0.035, 0.0, 1.0))
		phase += TAU * freq * dt
		lp = lerpf(lp, _rng.randf_range(-1.0, 1.0), 0.35)
		samples[i] = (sin(phase) * exp(-55.0 * t) * 0.72 + lp * exp(-120.0 * t) * 0.25)
	return _encode_wav(samples)


func _synth_countdown_tick() -> AudioStreamWAV:
	var duration: float = 0.055
	var count: int = int(round(duration * float(MIX_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	var dt: float = 1.0 / float(MIX_RATE)
	for i: int in range(count):
		var t: float = float(i) * dt
		phase += TAU * 880.0 * dt
		var env: float = exp(-62.0 * t)
		samples[i] = (sin(phase) * 0.76 + sin(phase * 1.5) * 0.24) * env * 0.68
	return _encode_wav(samples)


func _synth_bullet_expire() -> AudioStreamWAV:
	var duration: float = 0.065
	var count: int = int(round(duration * float(MIX_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var lp: float = 0.0
	var dt: float = 1.0 / float(MIX_RATE)
	for i: int in range(count):
		var t: float = float(i) * dt
		lp = lerpf(lp, _rng.randf_range(-1.0, 1.0), 0.22)
		samples[i] = lp * exp(-52.0 * t) * 0.62
	return _encode_wav(samples)


func _synth_radar_ping() -> AudioStreamWAV:
	var duration: float = 0.13
	var count: int = int(round(duration * float(MIX_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	var dt: float = 1.0 / float(MIX_RATE)
	for i: int in range(count):
		var t: float = float(i) * dt
		var freq: float = lerpf(1380.0, 1180.0, clampf(t / duration, 0.0, 1.0))
		phase += TAU * freq * dt
		var env: float = minf(t / 0.005, 1.0) * exp(-24.0 * t)
		var tone: float = sin(phase) * 0.72 + sin(phase * 1.5) * 0.28
		samples[i] = tone * env * 0.70
	return _encode_wav(samples)


func _synth_match_start() -> AudioStreamWAV:
	return _synth_arpeggio([440.0, 554.37, 659.25, 880.0], 0.055, 0.115, 0.28)


func _synth_laser_fire() -> AudioStreamWAV:
	var duration: float = 0.22
	var count: int = int(round(duration * float(MIX_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	var dt: float = 1.0 / float(MIX_RATE)
	for i: int in range(count):
		var t: float = float(i) * dt
		var frac: float = clampf(t / duration, 0.0, 1.0)
		var freq: float = lerpf(1800.0, 280.0, pow(frac, 0.55))
		phase += TAU * freq * dt
		var env: float = minf(t / 0.004, 1.0) * exp(-10.5 * t)
		var wave: float = sin(phase) * 0.68 + sin(phase * 2.02) * 0.22 + sin(phase * 3.0) * 0.10
		samples[i] = tanh(wave * 1.15) * env * 0.78
	return _encode_wav(samples)


func _synth_frag_burst() -> AudioStreamWAV:
	var duration: float = 0.18
	var count: int = int(round(duration * float(MIX_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	var lp: float = 0.0
	var dt: float = 1.0 / float(MIX_RATE)
	for i: int in range(count):
		var t: float = float(i) * dt
		var freq: float = 95.0 + 260.0 * exp(-28.0 * t)
		phase += TAU * freq * dt
		var punch: float = sin(phase) * exp(-18.0 * t)
		var raw: float = _rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, raw, 0.42)
		var crackle: float = (raw * 0.45 + lp * 0.55) * exp(-22.0 * t)
		samples[i] = tanh((punch * 0.55 + crackle * 0.65) * 1.25) * 0.80
	return _encode_wav(samples)


func _synth_shield_break() -> AudioStreamWAV:
	var duration: float = 0.20
	var count: int = int(round(duration * float(MIX_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var p1: float = 0.0
	var p2: float = 0.0
	var dt: float = 1.0 / float(MIX_RATE)
	for i: int in range(count):
		var t: float = float(i) * dt
		var f1: float = lerpf(1560.0, 720.0, clampf(t / duration, 0.0, 1.0))
		var f2: float = lerpf(2180.0, 960.0, clampf(t / duration, 0.0, 1.0))
		p1 += TAU * f1 * dt
		p2 += TAU * f2 * dt
		var env: float = minf(t / 0.003, 1.0) * exp(-14.0 * t)
		var raw_noise: float = _rng.randf_range(-1.0, 1.0) * exp(-42.0 * t) * 0.28
		samples[i] = ((sin(p1) * 0.55 + sin(p2) * 0.45) * env + raw_noise) * 0.76
	return _encode_wav(samples)


func _synth_arpeggio(notes: Array[float], note_dur: float, last_dur: float, total_dur: float) -> AudioStreamWAV:
	var count: int = int(round(total_dur * float(MIX_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)

	var phase: float = 0.0
	var dt: float = 1.0 / float(MIX_RATE)
	var last_idx: int = notes.size() - 1

	for i: int in range(count):
		var t: float = float(i) * dt
		var idx: int = mini(int(t / note_dur), last_idx)
		var local_t: float = t - float(idx) * note_dur
		var cur_dur: float = last_dur if idx == last_idx else note_dur
		var freq: float = notes[idx]

		phase += TAU * freq * dt
		var cycle: float = fmod(phase / TAU, 1.0)
		var tri: float = 1.0 - 4.0 * absf(cycle - 0.5)
		var sine: float = sin(phase)
		var env: float = minf(local_t / 0.006, 1.0) * exp(-4.8 * (local_t / cur_dur))
		samples[i] = (tri * 0.45 + sine * 0.55) * env * 0.72
	return _encode_wav(samples)


func _encode_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var count: int = samples.size()
	var fade_samples: int = mini(int(0.002 * float(MIX_RATE)), count / 4)

	var peak: float = 0.0001
	for i: int in range(count):
		var amp: float = absf(samples[i])
		if amp > peak:
			peak = amp
	var norm_scale: float = minf(1.0, 0.85 / peak)

	var data := PackedByteArray()
	data.resize(count * 2)
	for i: int in range(count):
		var env_edge: float = 1.0
		if fade_samples > 0:
			if i < fade_samples:
				env_edge = float(i) / float(fade_samples)
			elif i >= count - fade_samples:
				env_edge = float(count - 1 - i) / float(fade_samples)
		var v: float = clampf(samples[i] * norm_scale * env_edge, -1.0, 1.0)
		data.encode_s16(i * 2, int(round(v * 32767.0)))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav


## Plays a named SFX using the voice pool, returning false if muted, missing, or throttled.
func play_sfx(
	sfx_name: StringName,
	volume_offset_db: float = 0.0,
	pitch_min: float = 1.0,
	pitch_max: float = 1.0,
	min_interval: float = 0.0
) -> bool:
	if is_muted or not _streams.has(sfx_name):
		return false

	var now_ms: int = Time.get_ticks_msec()
	if min_interval > 0.0:
		var last_ms: int = int(_last_play_ms.get(sfx_name, -999999))
		if float(now_ms - last_ms) < min_interval * 1000.0:
			return false
	_last_play_ms[sfx_name] = now_ms

	var player: AudioStreamPlayer = _acquire_player()
	if player == null:
		return false

	player.stream = _streams[sfx_name] as AudioStream
	player.volume_db = master_volume_db + volume_offset_db
	player.pitch_scale = pitch_min if is_equal_approx(pitch_min, pitch_max) else _pitch_rng.randf_range(pitch_min, pitch_max)
	player.play()
	return true


func _acquire_player() -> AudioStreamPlayer:
	if _players.is_empty():
		return null
	for p: AudioStreamPlayer in _players:
		if not p.playing:
			return p
	var chosen: AudioStreamPlayer = _players[_next_idx]
	_next_idx = (_next_idx + 1) % _players.size()
	return chosen


func play_shoot() -> bool:
	return play_sfx(&"shoot", -1.5, 0.95, 1.05, shoot_min_interval)


func play_bounce() -> bool:
	return play_sfx(&"bounce", -5.5, 0.90, 1.10, bounce_min_interval)


func play_explode() -> bool:
	return play_sfx(&"explode", 1.0, 0.92, 1.08, 0.0)


func play_round_win() -> bool:
	return play_sfx(&"round_win", -1.5, 1.0, 1.0, 0.0)


func play_draw() -> bool:
	return play_sfx(&"draw", -2.0, 1.0, 1.0, 0.0)


func play_pickup() -> bool:
	return play_sfx(&"pickup", -2.0, 0.98, 1.06, 0.0)


func play_ui_hover() -> bool:
	return play_sfx(&"ui_hover", -14.0, 0.98, 1.04, 0.04)


func play_ui_click() -> bool:
	return play_sfx(&"ui_click", -6.0, 0.96, 1.04, 0.03)


func play_countdown_tick(urgency: float = 0.0) -> bool:
	var p: float = lerpf(0.95, 1.32, clampf(urgency, 0.0, 1.0))
	return play_sfx(&"countdown_tick", -5.5, p, p, 0.0)


func play_bullet_expire() -> bool:
	return play_sfx(&"bullet_expire", -11.0, 0.90, 1.12, 0.04)


func play_radar_ping() -> bool:
	return play_sfx(&"radar_ping", -8.0, 0.96, 1.08, 0.05)


func play_match_start() -> bool:
	return play_sfx(&"match_start", -3.0, 1.0, 1.0, 0.0)


func play_laser_fire() -> bool:
	return play_sfx(&"laser_fire", -1.5, 0.96, 1.05, 0.0)


func play_frag_burst() -> bool:
	return play_sfx(&"frag_burst", -1.0, 0.94, 1.06, 0.0)


func play_shield_break() -> bool:
	return play_sfx(&"shield_break", -1.5, 0.96, 1.04, 0.0)


func play_missile_fire() -> bool:
	return play_sfx(&"missile_fire", -1.2, 0.95, 1.05, 0.0)


func play_portal_warp() -> bool:
	return play_sfx(&"portal_warp", -4.0, 0.94, 1.08, 0.06)


func play_sudden_death() -> bool:
	return play_sfx(&"sudden_death", -0.5, 1.0, 1.0, 0.0)


func _synth_missile_fire() -> AudioStreamWAV:
	var duration: float = 0.28
	var count: int = int(round(duration * float(MIX_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var dt: float = 1.0 / float(MIX_RATE)
	var phase: float = 0.0
	var lp: float = 0.0
	for i: int in range(count):
		var t: float = float(i) * dt
		var freq: float = lerpf(160.0, 520.0, clampf(t / 0.14, 0.0, 1.0)) * exp(-1.6 * t)
		phase += TAU * freq * dt
		var tone: float = sin(phase) * exp(-6.5 * t) * 0.42
		lp = lerpf(lp, _rng.randf_range(-1.0, 1.0), 0.18)
		var whoosh: float = lp * sin(minf(t / 0.08, 1.0) * PI * 0.5) * exp(-5.2 * t) * 0.72
		samples[i] = clampf(tone + whoosh, -1.0, 1.0)
	return _encode_wav(samples)


func _synth_portal_warp() -> AudioStreamWAV:
	var duration: float = 0.24
	var count: int = int(round(duration * float(MIX_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var dt: float = 1.0 / float(MIX_RATE)
	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) * dt
		var freq: float = 420.0 + 480.0 * sin(t / duration * PI) + 55.0 * sin(t * 48.0)
		phase += TAU * freq * dt
		var env: float = sin(t / duration * PI) * exp(-2.5 * t)
		samples[i] = clampf((sin(phase) * 0.65 + sin(phase * 1.5) * 0.25) * env * 0.65, -1.0, 1.0)
	return _encode_wav(samples)


func _synth_sudden_death() -> AudioStreamWAV:
	var duration: float = 0.62
	var count: int = int(round(duration * float(MIX_RATE)))
	var samples := PackedFloat32Array()
	samples.resize(count)
	var dt: float = 1.0 / float(MIX_RATE)
	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) * dt
		var pulse: float = 1.0 if fmod(t, 0.20) < 0.14 else 0.15
		var freq: float = 440.0 if t < 0.20 else (554.37 if t < 0.40 else 659.25)
		phase += TAU * freq * dt
		var wave: float = clampf(sin(phase) * 1.3 + sin(phase * 2.0) * 0.35, -1.0, 1.0)
		var env: float = pulse * exp(-1.8 * t) * minf(t / 0.015, 1.0)
		samples[i] = clampf(wave * env * 0.58, -1.0, 1.0)
	return _encode_wav(samples)


func set_muted(muted: bool) -> void:
	is_muted = muted
	if is_muted:
		for p: AudioStreamPlayer in _players:
			p.stop()


func toggle_mute() -> bool:
	set_muted(not is_muted)
	return is_muted


func get_stream(sfx_name: StringName) -> AudioStream:
	return _streams.get(sfx_name, null) as AudioStream


func get_source_type(sfx_name: StringName) -> String:
	return str(_source_types.get(sfx_name, ""))
