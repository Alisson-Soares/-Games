class_name TensionAudioController
extends Node3D
## Áudio procedural leve de tensão, zumbido do cardume bioluminescente (corte seco na fuga),
## silêncio súbito como evento e sinais de acessibilidade para legendas discretas no HUD.

signal critical_audio_cue(cue_key: String, world_pos: Vector3, is_positional: bool)
signal silence_state_changed(active: bool, remaining_seconds: float)

const SAMPLE_RATE: int = 22050

@export var bio_audible_distance: float = 34.0
@export var bio_volume_db: float = -16.0
@export var tension_volume_db: float = -22.0
@export var tell_volume_db: float = -11.0
@export var silence_after_bio_flee_sec: float = 3.5

var _bio_player: AudioStreamPlayer3D = null
var _tension_player: AudioStreamPlayer = null
var _tell_player_3d: AudioStreamPlayer3D = null
var _tell_player_nonpos: AudioStreamPlayer = null

var _bio_loop_wav: AudioStreamWAV = null
var _tension_loop_wav: AudioStreamWAV = null
var _tell_wav: AudioStreamWAV = null

var _player: Player = null
var _marine_ambient: MarineAmbient = null
var _silence_timer: float = 0.0
var _silence_active: bool = false
var _last_bio_stop_was_hard: bool = false


func _ready() -> void:
	_build_procedural_streams()
	_setup_players()
	sync_audio_buses()


func _process(delta: float) -> void:
	if _silence_active:
		_silence_timer = maxf(_silence_timer - delta, 0.0)
		if _silence_timer <= 0.0:
			_silence_active = false
			silence_state_changed.emit(false, 0.0)
		return

	_update_bio_loop()


func bind_systems(target_player: Player, target_ambient: MarineAmbient) -> void:
	_disconnect_ambient()
	_player = target_player
	_marine_ambient = target_ambient
	if _marine_ambient != null and is_instance_valid(_marine_ambient):
		if not _marine_ambient.bioluminescent_school_fled.is_connected(_on_bioluminescent_school_fled):
			_marine_ambient.bioluminescent_school_fled.connect(_on_bioluminescent_school_fled)
	sync_audio_buses()


func sync_audio_buses() -> void:
	for bus_name: String in ["Ambient", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx: int = AudioServer.get_bus_count() - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, &"Master")

	if _bio_player != null:
		_bio_player.bus = &"Ambient"
	if _tension_player != null:
		_tension_player.bus = &"Ambient"
	if _tell_player_3d != null:
		_tell_player_3d.bus = &"SFX"
	if _tell_player_nonpos != null:
		_tell_player_nonpos.bus = &"SFX"


func trigger_sudden_silence(duration_sec: float = 5.0, emit_cue: bool = true) -> void:
	var dur: float = maxf(duration_sec, 0.5)
	_silence_active = true
	_silence_timer = maxf(_silence_timer, dur)
	# Corte seco imediato nas camadas de ambiência/fauna (motor e respiração seguem separados).
	if _bio_player != null:
		_bio_player.stop()
	if _tension_player != null:
		_tension_player.stop()
	silence_state_changed.emit(true, _silence_timer)
	if emit_cue:
		critical_audio_cue.emit("audio.cues.sudden_silence", Vector3.ZERO, false)


func play_unknown_resonance(
	world_pos: Vector3,
	is_positional: bool = false,
	cue_key: String = "audio.cues.unknown_resonance"
) -> void:
	if _silence_active:
		return
	if is_positional and _tell_player_3d != null:
		_tell_player_3d.global_position = world_pos
		_tell_player_3d.play()
	elif _tell_player_nonpos != null:
		_tell_player_nonpos.play()
	critical_audio_cue.emit(cue_key, world_pos, is_positional)


func emit_cue_only(cue_key: String, world_pos: Vector3, is_positional: bool) -> void:
	critical_audio_cue.emit(cue_key, world_pos, is_positional)


func start_bio_loop_for_test(world_pos: Vector3) -> void:
	if _bio_player != null and not _silence_active:
		_bio_player.global_position = world_pos
		if not _bio_player.playing:
			_bio_player.play()


func is_silence_active() -> bool:
	return _silence_active


func get_silence_remaining() -> float:
	return _silence_timer if _silence_active else 0.0


func is_bio_loop_playing() -> bool:
	return _bio_player != null and _bio_player.playing


func did_last_bio_stop_hard() -> bool:
	return _last_bio_stop_was_hard


func get_audio_buses_summary() -> Dictionary:
	return {
		"bio_bus": String(_bio_player.bus) if _bio_player != null else "",
		"tension_bus": String(_tension_player.bus) if _tension_player != null else "",
		"tell_3d_bus": String(_tell_player_3d.bus) if _tell_player_3d != null else "",
		"tell_nonpos_bus": String(_tell_player_nonpos.bus) if _tell_player_nonpos != null else "",
	}


func reset_audio() -> void:
	_silence_active = false
	_silence_timer = 0.0
	_last_bio_stop_was_hard = false
	if _bio_player != null:
		_bio_player.stop()
	if _tension_player != null:
		_tension_player.stop()
	if _tell_player_3d != null:
		_tell_player_3d.stop()
	if _tell_player_nonpos != null:
		_tell_player_nonpos.stop()
	silence_state_changed.emit(false, 0.0)


func _on_bioluminescent_school_fled(world_pos: Vector3, _role: int) -> void:
	# Corte seco instantâneo — sem fade out.
	if _bio_player != null:
		_bio_player.stop()
	_last_bio_stop_was_hard = true
	trigger_sudden_silence(silence_after_bio_flee_sec, false)
	critical_audio_cue.emit("audio.cues.bio_school_fled_silence", world_pos, true)


func _update_bio_loop() -> void:
	if _bio_player == null or _marine_ambient == null or not is_instance_valid(_marine_ambient):
		return
	var should_play: bool = _marine_ambient.is_bioluminescent_audible() and not _marine_ambient.is_marine_life_suppressed()
	if should_play and _player != null and is_instance_valid(_player):
		var bio_pos: Vector3 = _marine_ambient.get_bioluminescent_world_position()
		var dist: float = _player.global_position.distance_to(bio_pos)
		should_play = dist <= bio_audible_distance
		_bio_player.global_position = bio_pos

	if should_play:
		if not _bio_player.playing:
			_bio_player.play()
	else:
		if _bio_player.playing:
			_bio_player.stop()


func _setup_players() -> void:
	_bio_player = AudioStreamPlayer3D.new()
	_bio_player.name = "BioSchoolAudio3D"
	_bio_player.stream = _bio_loop_wav
	_bio_player.volume_db = bio_volume_db
	_bio_player.unit_size = 7.0
	_bio_player.max_distance = bio_audible_distance
	add_child(_bio_player)

	_tension_player = AudioStreamPlayer.new()
	_tension_player.name = "TensionDroneAudio"
	_tension_player.stream = _tension_loop_wav
	_tension_player.volume_db = tension_volume_db
	add_child(_tension_player)

	_tell_player_3d = AudioStreamPlayer3D.new()
	_tell_player_3d.name = "UnknownTellAudio3D"
	_tell_player_3d.stream = _tell_wav
	_tell_player_3d.volume_db = tell_volume_db
	_tell_player_3d.unit_size = 9.0
	_tell_player_3d.max_distance = 45.0
	add_child(_tell_player_3d)

	_tell_player_nonpos = AudioStreamPlayer.new()
	_tell_player_nonpos.name = "UnknownTellAudioGlobal"
	_tell_player_nonpos.stream = _tell_wav
	_tell_player_nonpos.volume_db = tell_volume_db - 2.0
	add_child(_tell_player_nonpos)


func _build_procedural_streams() -> void:
	_bio_loop_wav = _make_loop_wav(1.5, 293.66, 440.0, 0.08, true)
	_tension_loop_wav = _make_loop_wav(2.0, 52.0, 78.0, 0.14, false)
	_tell_wav = _make_pulse_wav(1.35, 61.0, 91.5, 0.34)


func _make_loop_wav(dur_sec: float, freq_a: float, freq_b: float, amp: float, shimmer: bool) -> AudioStreamWAV:
	var sample_count: int = int(float(SAMPLE_RATE) * dur_sec)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i: int in range(sample_count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var mod: float = 0.72 + 0.28 * sin(TAU * (1.0 / dur_sec) * t) if shimmer else (0.85 + 0.15 * sin(TAU * (1.0 / dur_sec) * t))
		var sample: float = (sin(TAU * freq_a * t) * 0.6 + sin(TAU * freq_b * t) * 0.4) * amp * mod
		var s_int: int = clampi(int(round(sample * 32767.0)), -32767, 32767)
		data[i * 2] = s_int & 0xFF
		data[i * 2 + 1] = (s_int >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = sample_count
	wav.data = data
	return wav


func _make_pulse_wav(dur_sec: float, freq_a: float, freq_b: float, amp: float) -> AudioStreamWAV:
	var sample_count: int = int(float(SAMPLE_RATE) * dur_sec)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i: int in range(sample_count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = sin(clampf(t / 0.14, 0.0, 1.0) * PI * 0.5) * exp(-t * 2.1)
		var sample: float = (sin(TAU * freq_a * t) * 0.68 + sin(TAU * freq_b * t) * 0.32) * env * amp
		var s_int: int = clampi(int(round(sample * 32767.0)), -32767, 32767)
		data[i * 2] = s_int & 0xFF
		data[i * 2 + 1] = (s_int >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = data
	return wav


func _disconnect_ambient() -> void:
	if _marine_ambient != null and is_instance_valid(_marine_ambient):
		if _marine_ambient.bioluminescent_school_fled.is_connected(_on_bioluminescent_school_fled):
			_marine_ambient.bioluminescent_school_fled.disconnect(_on_bioluminescent_school_fled)
