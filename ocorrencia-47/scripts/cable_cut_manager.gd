extends Node
class_name CableCutManager

enum CutPhase {
	SAFE_IDLE,
	TELL_EARLY,
	TELL_IMMINENT,
	CUT,
}

signal cut_tell_triggered(stage: int)
signal cable_cut_executed()

@export var diver: Node3D
@export var tether_cable: Node3D
@export var tell_audio: AudioStreamPlayer

@export_group("Probabilistic Timing")
@export var mission_duration_reference: float = 420.0
@export var safe_mission_fraction: float = 0.30
@export var check_interval: float = 1.0
@export var base_cut_chance_per_sec: float = 0.015
@export var max_cut_chance_per_sec: float = 0.18
@export var tell_early_duration: float = 2.6
@export var tell_imminent_duration: float = 1.6

var phase: CutPhase = CutPhase.SAFE_IDLE
var has_cut_occurred: bool = false
var mission_elapsed: float = 0.0
var submerged_elapsed: float = 0.0

var _check_timer: float = 0.0
var _tell_timer: float = 0.0
var _imminent_wait_duration: float = 1.6
var _rng := RandomNumberGenerator.new()
var _creak_low_wav: AudioStreamWAV
var _creak_high_wav: AudioStreamWAV
var _snap_wav: AudioStreamWAV


func _ready() -> void:
	_rng.randomize()
	if diver == null:
		diver = get_node_or_null("../Diver") as Node3D
	if tether_cable == null:
		tether_cable = get_node_or_null("../TetherCable") as Node3D
	if tell_audio == null:
		tell_audio = get_node_or_null("../TellAudio") as AudioStreamPlayer

	_creak_low_wav = ProceduralSFX.create_rope_creak(false)
	_creak_high_wav = ProceduralSFX.create_rope_creak(true)
	_snap_wav = ProceduralSFX.create_rope_snap()


func is_cut() -> bool:
	return has_cut_occurred or phase == CutPhase.CUT


func get_safe_window_remaining() -> float:
	var safe_seconds: float = mission_duration_reference * safe_mission_fraction
	return maxf(0.0, safe_seconds - mission_elapsed)


func force_cut_now(short_tells: bool = true) -> void:
	if has_cut_occurred or phase != CutPhase.SAFE_IDLE:
		return
	if tether_cable == null or tether_cable.get("is_active") != true:
		return

	var early_dur: float = 1.2 if short_tells else tell_early_duration
	_imminent_wait_duration = 0.9 if short_tells else tell_imminent_duration
	_begin_tell_early(early_dur)


func _physics_process(delta: float) -> void:
	mission_elapsed += delta
	if has_cut_occurred:
		return

	var diver_active: bool = diver != null and diver.get("is_active") == true
	var diver_submerged: bool = diver_active and diver.get("is_submerged") == true
	var cable_active: bool = tether_cable != null and tether_cable.get("is_active") == true

	if diver_submerged and cable_active:
		submerged_elapsed += delta

	match phase:
		CutPhase.SAFE_IDLE:
			if not diver_submerged or not cable_active:
				_check_timer = 0.0
				return
			if get_safe_window_remaining() > 0.0:
				return

			_check_timer += delta
			if _check_timer >= check_interval:
				_check_timer = 0.0
				var prob: float = _compute_cut_probability()
				if _rng.randf() < prob:
					_imminent_wait_duration = tell_imminent_duration
					_begin_tell_early(tell_early_duration)

		CutPhase.TELL_EARLY:
			_tell_timer -= delta
			if _tell_timer <= 0.0:
				_begin_tell_imminent(_imminent_wait_duration)

		CutPhase.TELL_IMMINENT:
			_tell_timer -= delta
			if _tell_timer <= 0.0:
				_execute_cut()


func _compute_cut_probability() -> float:
	var depth: float = float(diver.call("get_depth")) if (diver != null and diver.has_method("get_depth")) else 0.0
	var tension: float = float(tether_cable.get("tension_ratio")) if tether_cable != null else 0.0

	var time_factor: float = clampf(submerged_elapsed / 90.0, 0.0, 1.0)
	var depth_factor: float = clampf(depth / 45.0, 0.0, 1.0)
	var stretch_factor: float = clampf(tension, 0.0, 1.0)

	var combined: float = 0.40 * time_factor + 0.35 * depth_factor + 0.25 * stretch_factor
	return clampf(lerpf(base_cut_chance_per_sec, max_cut_chance_per_sec, combined), 0.0, 0.85)


func _begin_tell_early(duration: float) -> void:
	phase = CutPhase.TELL_EARLY
	_tell_timer = duration
	if tether_cable != null and tether_cable.has_method("set_strain_tell"):
		tether_cable.set_strain_tell(1)
	_play_sound(_creak_low_wav, -3.0)
	cut_tell_triggered.emit(1)


func _begin_tell_imminent(duration: float) -> void:
	phase = CutPhase.TELL_IMMINENT
	_tell_timer = duration
	if tether_cable != null and tether_cable.has_method("set_strain_tell"):
		tether_cable.set_strain_tell(2)
	_play_sound(_creak_high_wav, 0.0)
	cut_tell_triggered.emit(2)


func _execute_cut() -> void:
	phase = CutPhase.CUT
	has_cut_occurred = true
	if tether_cable != null and tether_cable.has_method("cut_cable"):
		tether_cable.cut_cable()
	_play_sound(_snap_wav, 2.0)
	cable_cut_executed.emit()


func _play_sound(wav: AudioStreamWAV, volume_db: float) -> void:
	if tell_audio != null and wav != null:
		tell_audio.stream = wav
		tell_audio.volume_db = volume_db
		tell_audio.play()
