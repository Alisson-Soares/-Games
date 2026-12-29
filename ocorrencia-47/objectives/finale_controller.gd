class_name FinaleController
extends Node
## Esqueleto desacoplado da FSM do Finale em duas fases (3 desfechos sem game over em NONE_SAVED).

signal finale_state_changed(new_state: FinaleState, old_state: FinaleState)
signal survivor_stage_changed(survivor_index: int, new_stage: SurvivorCallStage)
signal finale_completed(outcome: FinaleOutcome, saved_count: int, remaining_bodies: int)

enum FinaleState {
	INACTIVE = 0,
	PHASE1_SURFACE_STORM = 1,
	TRANSITION_SILENCE = 2,
	PHASE2_SUBMERGED_RECOVERY = 3,
	COMPLETED = 4,
}

enum FinaleOutcome {
	NONE = 0,
	ALL_SAVED = 1,
	PARTIAL_SAVED = 2,
	NONE_SAVED = 3,
}

enum SurvivorCallStage {
	STRONG_CALL = 0,
	WEAK_CALL = 1,
	FAINT_CALL = 2,
	SILENT = 3,
	SAVED = 4,
}

@export var survivor_count: int = 3
@export var survivor_hidden_timers: PackedFloat32Array = PackedFloat32Array([90.0, 125.0, 160.0])
@export var weight_speed_penalty_per_survivor: float = 0.08
@export var transition_silence_duration: float = 4.5

var state: FinaleState = FinaleState.INACTIVE
var outcome: FinaleOutcome = FinaleOutcome.NONE
var saved_count: int = 0
var remaining_bodies: int = 0

var _boat: Boat = null
var _psicose: PsicoseManager = null
var _tension_audio: TensionAudioController = null

var _survivor_time_left: PackedFloat32Array = PackedFloat32Array()
var _survivor_max_time: PackedFloat32Array = PackedFloat32Array()
var _survivor_stages: Array[SurvivorCallStage] = []
var _silence_countdown: float = 0.0


func bind_systems(
	target_boat: Boat,
	target_psicose: PsicoseManager,
	target_tension_audio: TensionAudioController
) -> void:
	_boat = target_boat
	_psicose = target_psicose
	_tension_audio = target_tension_audio


func _process(delta: float) -> void:
	if state == FinaleState.PHASE1_SURFACE_STORM:
		_tick_survivors(delta)
	elif state == FinaleState.TRANSITION_SILENCE:
		_silence_countdown = maxf(_silence_countdown - delta, 0.0)
		if _silence_countdown <= 0.0:
			_enter_phase2_submerged_recovery()


func start_finale_phase1() -> void:
	var count: int = maxi(survivor_count, 1)
	_survivor_time_left.resize(count)
	_survivor_max_time.resize(count)
	_survivor_stages.clear()
	saved_count = 0
	remaining_bodies = 0
	outcome = FinaleOutcome.NONE
	_silence_countdown = 0.0

	for i: int in range(count):
		var t_val: float = survivor_hidden_timers[i] if i < survivor_hidden_timers.size() else (90.0 + float(i) * 35.0)
		t_val = maxf(t_val, 5.0)
		_survivor_time_left[i] = t_val
		_survivor_max_time[i] = t_val
		_survivor_stages.append(SurvivorCallStage.STRONG_CALL)

	_apply_boat_weight()
	_set_state(FinaleState.PHASE1_SURFACE_STORM)


func rescue_survivor(index: int) -> bool:
	if state != FinaleState.PHASE1_SURFACE_STORM:
		return false
	if index < 0 or index >= _survivor_stages.size():
		return false
	if _survivor_stages[index] == SurvivorCallStage.SAVED or _survivor_stages[index] == SurvivorCallStage.SILENT:
		return false
	_survivor_stages[index] = SurvivorCallStage.SAVED
	saved_count += 1
	_apply_boat_weight()
	survivor_stage_changed.emit(index, SurvivorCallStage.SAVED)
	return true


func resolve_phase1() -> FinaleOutcome:
	if state != FinaleState.PHASE1_SURFACE_STORM:
		return outcome
	var total: int = _survivor_stages.size()
	var saved: int = 0
	for st: SurvivorCallStage in _survivor_stages:
		if st == SurvivorCallStage.SAVED:
			saved += 1
	saved_count = saved
	remaining_bodies = maxi(total - saved, 0)

	if saved >= total and total > 0:
		outcome = FinaleOutcome.ALL_SAVED
		_set_state(FinaleState.COMPLETED)
		finale_completed.emit(outcome, saved_count, 0)
		return outcome

	outcome = FinaleOutcome.PARTIAL_SAVED if saved > 0 else FinaleOutcome.NONE_SAVED
	_enter_transition_silence()
	return outcome


func simulate_phase1_resolution(saved_target: int) -> FinaleOutcome:
	if state == FinaleState.INACTIVE or state == FinaleState.COMPLETED:
		start_finale_phase1()
	elif state != FinaleState.PHASE1_SURFACE_STORM:
		start_finale_phase1()

	var clamped_saved: int = clampi(saved_target, 0, _survivor_stages.size())
	saved_count = 0
	for i: int in range(_survivor_stages.size()):
		if i < clamped_saved:
			_survivor_stages[i] = SurvivorCallStage.SAVED
			saved_count += 1
			survivor_stage_changed.emit(i, SurvivorCallStage.SAVED)
		else:
			_survivor_stages[i] = SurvivorCallStage.SILENT
			survivor_stage_changed.emit(i, SurvivorCallStage.SILENT)
	_apply_boat_weight()
	return resolve_phase1()


func advance_transition_silence_now() -> void:
	if state == FinaleState.TRANSITION_SILENCE:
		_silence_countdown = 0.0
		_enter_phase2_submerged_recovery()


func recover_body() -> bool:
	if state != FinaleState.PHASE2_SUBMERGED_RECOVERY:
		return false
	if remaining_bodies <= 0:
		return false
	remaining_bodies -= 1
	if remaining_bodies <= 0:
		_set_state(FinaleState.COMPLETED)
		finale_completed.emit(outcome, saved_count, 0)
	return true


func reset_finale() -> void:
	saved_count = 0
	remaining_bodies = 0
	outcome = FinaleOutcome.NONE
	_silence_countdown = 0.0
	_survivor_time_left.clear()
	_survivor_max_time.clear()
	_survivor_stages.clear()
	if _boat != null and is_instance_valid(_boat) and _boat.has_method(&"set_external_weight_speed_multiplier"):
		_boat.set_external_weight_speed_multiplier(1.0)
	_set_state(FinaleState.INACTIVE)


func get_boat_weight_multiplier() -> float:
	if saved_count <= 0:
		return 1.0
	return clampf(1.0 - float(saved_count) * weight_speed_penalty_per_survivor, 0.45, 1.0)


func get_saved_count() -> int:
	return saved_count


func get_remaining_bodies_count() -> int:
	return remaining_bodies


func get_state_name() -> String:
	match state:
		FinaleState.PHASE1_SURFACE_STORM:
			return "PHASE1"
		FinaleState.TRANSITION_SILENCE:
			return "SILENCE"
		FinaleState.PHASE2_SUBMERGED_RECOVERY:
			return "PHASE2"
		FinaleState.COMPLETED:
			return "COMPLETED"
		_:
			return "INACTIVE"


func get_outcome_name() -> String:
	match outcome:
		FinaleOutcome.ALL_SAVED:
			return "ALL_SAVED"
		FinaleOutcome.PARTIAL_SAVED:
			return "PARTIAL_SAVED"
		FinaleOutcome.NONE_SAVED:
			return "NONE_SAVED"
		_:
			return "NONE"


func get_debug_snapshot() -> Dictionary:
	return {
		"state": get_state_name(),
		"outcome": get_outcome_name(),
		"saved_count": saved_count,
		"remaining_bodies": remaining_bodies,
		"weight_mult": get_boat_weight_multiplier(),
		"silence_left": _silence_countdown,
	}


func _tick_survivors(delta: float) -> void:
	var any_active: bool = false
	for i: int in range(_survivor_stages.size()):
		if _survivor_stages[i] == SurvivorCallStage.SAVED or _survivor_stages[i] == SurvivorCallStage.SILENT:
			continue
		any_active = true
		_survivor_time_left[i] = maxf(_survivor_time_left[i] - delta, 0.0)
		var ratio: float = _survivor_time_left[i] / maxf(_survivor_max_time[i], 0.001)
		var next_stage: SurvivorCallStage = SurvivorCallStage.STRONG_CALL
		if ratio <= 0.0:
			next_stage = SurvivorCallStage.SILENT
		elif ratio <= 0.25:
			next_stage = SurvivorCallStage.FAINT_CALL
		elif ratio <= 0.58:
			next_stage = SurvivorCallStage.WEAK_CALL
		if next_stage != _survivor_stages[i]:
			_survivor_stages[i] = next_stage
			survivor_stage_changed.emit(i, next_stage)

	if not any_active and not _survivor_stages.is_empty():
		resolve_phase1()


func _enter_transition_silence() -> void:
	_silence_countdown = maxf(transition_silence_duration, 0.5)
	if _tension_audio != null and is_instance_valid(_tension_audio):
		_tension_audio.trigger_sudden_silence(_silence_countdown, false)
		_tension_audio.emit_cue_only("audio.cues.finale_transition_silence", Vector3.ZERO, false)
	_set_state(FinaleState.TRANSITION_SILENCE)


func _enter_phase2_submerged_recovery() -> void:
	if _psicose != null and is_instance_valid(_psicose):
		_psicose.set_mission_predator_and_cut_allowed(true)
	_set_state(FinaleState.PHASE2_SUBMERGED_RECOVERY)


func _apply_boat_weight() -> void:
	if _boat != null and is_instance_valid(_boat) and _boat.has_method(&"set_external_weight_speed_multiplier"):
		_boat.set_external_weight_speed_multiplier(get_boat_weight_multiplier())


func _set_state(next_state: FinaleState) -> void:
	if state == next_state:
		return
	var old_state: FinaleState = state
	state = next_state
	finale_state_changed.emit(next_state, old_state)
