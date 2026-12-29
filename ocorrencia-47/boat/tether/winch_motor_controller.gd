class_name WinchMotorController
extends Node3D
## Controlador do motor elétrico do guincho: uso único de emergência, indicador físico, FX e áudio procedural.

signal motor_state_changed(is_broken: bool, uses_remaining: int)
signal motor_burned_out()
signal motor_repaired()
signal emergency_pull_started(player: Player)
signal emergency_pull_finished(player: Player, reason: StringName)
signal feedback_requested(message: String, is_error: bool)

const INDICATOR_COLOR_OK: Color = Color(0.32, 0.76, 0.44, 1.0)
const INDICATOR_COLOR_ACTIVE: Color = Color(0.92, 0.64, 0.20, 1.0)
const INDICATOR_COLOR_BROKEN: Color = Color(0.92, 0.18, 0.14, 1.0)
const INDICATOR_COLOR_OFF: Color = Color(0.16, 0.12, 0.12, 1.0)

@export var max_electric_uses: int = 1
@export var deck_dredge_consumes_motor: bool = false
@export_range(3.0, 18.0, 0.25) var emergency_pull_speed: float = 8.5
@export_range(0.0, 25.0, 0.5) var emergency_pull_fear_gain: float = 6.0
@export_range(1.0, 4.0, 0.1) var emergency_arrival_distance: float = 1.9
@export_range(4.0, 25.0, 0.5) var emergency_pull_max_duration: float = 12.0

var motor_broken: bool = false
var electric_uses_remaining: int = 1
var is_emergency_pulling: bool = false
var is_emergency_heavy_pulling: bool = false

var _reel: TetherReel = null
var _pull_player: Player = null
var _pull_elapsed: float = 0.0
var _deck_haul_active: bool = false
var _burn_on_deck_finish: bool = false
var _blink_phase: float = 0.0

var _indicator_mesh: MeshInstance3D = null
var _indicator_material: StandardMaterial3D = null
var _indicator_light: OmniLight3D = null

var _spark_light: OmniLight3D = null
var _spark_timer: float = 0.0
var _smoke_puffs: Array[Dictionary] = []

var _hum_player: AudioStreamPlayer3D = null
var _burn_player: AudioStreamPlayer3D = null
var _hum_stream: AudioStreamWAV = null
var _burn_stream: AudioStreamWAV = null


func _ready() -> void:
	electric_uses_remaining = maxi(max_electric_uses, 1)
	if _reel == null and get_parent() is TetherReel:
		_reel = get_parent() as TetherReel
	_setup_indicator()
	_setup_fx()
	_setup_audio()
	_refresh_indicator(0.0)


func setup(reel: TetherReel) -> void:
	_reel = reel


func _process(delta: float) -> void:
	_blink_phase = fmod(_blink_phase + delta * 2.0, 1.0)
	_refresh_indicator(delta)
	_tick_fx(delta)

	if is_emergency_pulling:
		_pull_elapsed += delta
		if _pull_player == null or not is_instance_valid(_pull_player) or _pull_player.is_dead:
			cancel_emergency_pull(&"player_invalid")
		elif _pull_elapsed >= emergency_pull_max_duration:
			_finish_emergency_pull(&"timeout", true)


func can_electric_deck_dredge() -> bool:
	if motor_broken:
		return false
	if deck_dredge_consumes_motor and electric_uses_remaining <= 0:
		return false
	return true


func is_any_electric_pull_active() -> bool:
	return is_emergency_pulling or is_emergency_heavy_pulling or _deck_haul_active


func on_deck_electric_haul_started() -> void:
	_deck_haul_active = true
	if deck_dredge_consumes_motor and electric_uses_remaining > 0:
		electric_uses_remaining = maxi(electric_uses_remaining - 1, 0)
		if electric_uses_remaining <= 0:
			_burn_on_deck_finish = true
		motor_state_changed.emit(motor_broken, electric_uses_remaining)
	_start_hum_audio()


func on_deck_electric_haul_stopped() -> void:
	_deck_haul_active = false
	if not is_emergency_pulling:
		_stop_hum_audio()
	if _burn_on_deck_finish and not motor_broken:
		_burn_on_deck_finish = false
		motor_broken = true
		_trigger_burnout_fx()
		motor_burned_out.emit()
		motor_state_changed.emit(motor_broken, electric_uses_remaining)
		feedback_requested.emit(LocalizationManager.t("winch.feedback.motor_burned_out"), true)


func can_trigger_emergency_pull(player: Player, psicose: PsicoseManager = null) -> Dictionary:
	if player == null or not is_instance_valid(player):
		return {"ok": false, "reason": LocalizationManager.t("items.common.context_unavailable")}
	if player.is_dead:
		return {"ok": false, "reason": LocalizationManager.t("items.common.unavailable_unconscious")}
	if is_emergency_pulling or is_emergency_heavy_pulling:
		return {"ok": false, "reason": LocalizationManager.t("winch.feedback.already_pulling")}
	if motor_broken or electric_uses_remaining <= 0:
		return {"ok": false, "reason": LocalizationManager.t("winch.feedback.motor_broken")}

	var resolved_psicose: PsicoseManager = _resolve_psicose(psicose)
	if resolved_psicose != null and resolved_psicose.cable_cut_manager != null and resolved_psicose.cable_cut_manager.has_cut_occurred:
		return {"ok": false, "reason": LocalizationManager.t("winch.feedback.cable_cut")}

	if _reel == null or not is_instance_valid(_reel):
		return {"ok": false, "reason": LocalizationManager.t("items.common.context_unavailable")}

	var att_mode: TetherReel.AttachmentMode = _reel.get_attachment_mode()
	var valid_player: bool = (att_mode == TetherReel.AttachmentMode.PLAYER)
	var valid_heavy: bool = (att_mode == TetherReel.AttachmentMode.HEAVY_TARGET and _reel.is_attached_to_heavy_target())
	if not valid_player and not valid_heavy:
		return {"ok": false, "reason": LocalizationManager.t("winch.feedback.nothing_attached")}

	return {"ok": true, "reason": ""}


func trigger_emergency_pull(player: Player, psicose: PsicoseManager = null) -> Dictionary:
	var check: Dictionary = can_trigger_emergency_pull(player, psicose)
	if not bool(check.get("ok", false)):
		return {"ok": false, "message": str(check.get("reason", ""))}

	if player.boat != null and player.boat.has_method(&"stop_autopilot"):
		player.boat.stop_autopilot()

	electric_uses_remaining = maxi(electric_uses_remaining - 1, 0)
	motor_broken = true
	_burn_on_deck_finish = false
	_pull_player = player
	_pull_elapsed = 0.0

	var resolved_psicose: PsicoseManager = _resolve_psicose(psicose)
	if resolved_psicose != null and emergency_pull_fear_gain > 0.0:
		resolved_psicose.add_fear(emergency_pull_fear_gain)

	if _reel.get_attachment_mode() == TetherReel.AttachmentMode.HEAVY_TARGET:
		is_emergency_heavy_pulling = true
		_reel.start_emergency_heavy_winch(emergency_pull_speed)
		_start_hum_audio()
		_refresh_indicator(0.0)
		motor_state_changed.emit(motor_broken, electric_uses_remaining)
		emergency_pull_started.emit(player)
		var target_msg: String = LocalizationManager.t("winch.feedback.pull_started_target")
		feedback_requested.emit(target_msg, false)
		return {"ok": true, "message": target_msg}

	is_emergency_pulling = true
	if _reel != null and is_instance_valid(_reel):
		_reel.set_emergency_player_pull_active(true)

	_start_hum_audio()
	_refresh_indicator(0.0)
	motor_state_changed.emit(motor_broken, electric_uses_remaining)
	emergency_pull_started.emit(player)
	var msg: String = LocalizationManager.t("winch.feedback.pull_started")
	feedback_requested.emit(msg, false)
	return {"ok": true, "message": msg}


func on_emergency_heavy_haul_finished(_completed: bool, reason: StringName) -> void:
	var prev_player: Player = _pull_player
	is_emergency_heavy_pulling = false
	_pull_player = null
	_pull_elapsed = 0.0
	if not is_emergency_pulling and not _deck_haul_active:
		_stop_hum_audio()
	_trigger_burnout_fx()
	motor_burned_out.emit()
	feedback_requested.emit(LocalizationManager.t("winch.feedback.motor_burned_out"), true)
	_refresh_indicator(0.0)
	emergency_pull_finished.emit(prev_player, reason)


func step_emergency_pull_velocity(player: Player, user_wish_dir: Vector3, _delta: float) -> Vector3:
	if not is_emergency_pulling or player == null or not is_instance_valid(player):
		return Vector3.ZERO
	if player != _pull_player:
		return Vector3.ZERO

	var boat: Boat = player.boat
	if boat == null or not is_instance_valid(boat):
		cancel_emergency_pull(&"boat_invalid")
		return Vector3.ZERO

	var sm: PlayerStateMachine = player.state_machine
	if sm != null and sm.get_main_state() == PlayerStateMachine.MainState.WALKING:
		var reel_pos: Vector3 = _reel.get_anchor_global_position() if (_reel != null and is_instance_valid(_reel)) else boat.get_tether_anchor_global_position()
		var to_reel := Vector3(reel_pos.x - player.global_position.x, 0.0, reel_pos.z - player.global_position.z)
		if to_reel.length() <= emergency_arrival_distance:
			_finish_emergency_pull(&"arrived", true)
			return Vector3.ZERO
		var pull_dir_deck: Vector3 = to_reel.normalized()
		return pull_dir_deck * emergency_pull_speed + user_wish_dir * (emergency_pull_speed * 0.12)

	var water_y: float = player.get_water_height()
	var anchors: Dictionary = boat.get_ladder_climb_anchors_local()
	var ladder_bottom_local: Vector3 = anchors.get("bottom_local", Vector3(2.4, -0.3, 2.5)) as Vector3
	var ladder_goal_world: Vector3 = boat.to_global(ladder_bottom_local)
	ladder_goal_world.y = maxf(ladder_goal_world.y, water_y - 0.45)

	var dist_to_ladder: float = player.global_position.distance_to(ladder_goal_world)
	if dist_to_ladder <= emergency_arrival_distance:
		_finish_emergency_pull(&"arrived", true)
		return Vector3.ZERO

	var move_target: Vector3 = ladder_goal_world
	var hull_aabb: AABB = boat.get_hull_aabb_local()
	var local_player: Vector3 = boat.to_local(player.global_position)
	# Se o jogador estiver no bordo oposto à escada (bombordo, -Z), contorna pela popa exterior.
	if local_player.z < hull_aabb.position.z + 0.15 and local_player.y < hull_aabb.end.y + 0.4:
		var stern_waypoint_local := Vector3(
			hull_aabb.end.x + 1.15,
			0.0,
			clampf(local_player.z, hull_aabb.position.z - 0.65, hull_aabb.end.z + 0.65)
		)
		var stern_world: Vector3 = boat.to_global(stern_waypoint_local)
		stern_world.y = maxf(water_y - 0.35, ladder_goal_world.y)
		if local_player.x < hull_aabb.end.x + 0.45:
			move_target = stern_world

	var to_target: Vector3 = move_target - player.global_position
	if to_target.length_squared() <= 0.0001:
		return Vector3.ZERO

	var pull_dir: Vector3 = to_target.normalized()
	var base_vel: Vector3 = pull_dir * emergency_pull_speed
	var steer_vel: Vector3 = user_wish_dir * (emergency_pull_speed * 0.12)
	return base_vel + steer_vel


func cancel_emergency_pull(reason: StringName = &"cancelled") -> void:
	if not is_emergency_pulling:
		return
	var should_fx: bool = (reason == &"cable_cut")
	_finish_emergency_pull(reason, should_fx)


func _finish_emergency_pull(reason: StringName, with_burnout_fx: bool) -> void:
	var prev_player: Player = _pull_player
	is_emergency_pulling = false
	_pull_player = null
	_pull_elapsed = 0.0

	if not _deck_haul_active:
		_stop_hum_audio()

	if _reel != null and is_instance_valid(_reel):
		_reel.set_emergency_player_pull_active(false)

	if with_burnout_fx:
		_trigger_burnout_fx()
		motor_burned_out.emit()
		feedback_requested.emit(LocalizationManager.t("winch.feedback.motor_burned_out"), true)

	_refresh_indicator(0.0)
	emergency_pull_finished.emit(prev_player, reason)


func break_motor(with_fx: bool = true) -> void:
	_burn_on_deck_finish = false
	is_emergency_heavy_pulling = false
	var was_broken: bool = motor_broken
	if is_emergency_pulling:
		_finish_emergency_pull(&"motor_broken", false)
	if _reel != null and is_instance_valid(_reel) and _reel.is_electric_hauling():
		_reel.stop_electric_haul_with_ratchet()
	_deck_haul_active = false
	_stop_hum_audio()

	electric_uses_remaining = 0
	motor_broken = true
	if with_fx:
		_trigger_burnout_fx()
	_refresh_indicator(0.0)
	if not was_broken:
		motor_burned_out.emit()
	motor_state_changed.emit(motor_broken, electric_uses_remaining)


func repair_motor() -> void:
	_burn_on_deck_finish = false
	is_emergency_heavy_pulling = false
	if is_emergency_pulling:
		_finish_emergency_pull(&"repaired", false)
	motor_broken = false
	electric_uses_remaining = maxi(max_electric_uses, 1)
	_refresh_indicator(0.0)
	motor_repaired.emit()
	motor_state_changed.emit(motor_broken, electric_uses_remaining)


func reset_motor_state() -> void:
	_burn_on_deck_finish = false
	_deck_haul_active = false
	is_emergency_heavy_pulling = false
	_stop_hum_audio()
	if is_emergency_pulling:
		_finish_emergency_pull(&"reset", false)
	motor_broken = false
	electric_uses_remaining = maxi(max_electric_uses, 1)
	_spark_timer = 0.0
	if _spark_light != null:
		_spark_light.visible = false
		_spark_light.light_energy = 0.0
	for puff: Dictionary in _smoke_puffs:
		var m: MeshInstance3D = puff["mesh"] as MeshInstance3D
		if m != null:
			m.visible = false
		puff["active"] = false
	_refresh_indicator(0.0)
	motor_state_changed.emit(motor_broken, electric_uses_remaining)


func _resolve_psicose(explicit_psicose: PsicoseManager) -> PsicoseManager:
	if explicit_psicose != null and is_instance_valid(explicit_psicose):
		return explicit_psicose
	if is_inside_tree():
		var scene_root: Node = get_tree().current_scene
		if scene_root != null:
			return scene_root.get_node_or_null(NodePath("Psicose")) as PsicoseManager
	return null


func _setup_indicator() -> void:
	if _indicator_mesh != null:
		return
	var housing := MeshInstance3D.new()
	housing.name = "indicador_motor_guincho_base"
	var housing_box := BoxMesh.new()
	housing_box.size = Vector3(0.11, 0.11, 0.07)
	housing.mesh = housing_box
	housing.position = Vector3(-0.24, 0.22, 0.13)
	var housing_mat := StandardMaterial3D.new()
	housing_mat.albedo_color = Color(0.15, 0.17, 0.19, 1.0)
	housing_mat.metallic = 0.55
	housing_mat.roughness = 0.62
	housing.material_override = housing_mat
	add_child(housing)

	_indicator_mesh = MeshInstance3D.new()
	_indicator_mesh.name = "indicador_motor_guincho"
	var lamp_sphere := SphereMesh.new()
	lamp_sphere.radius = 0.036
	lamp_sphere.height = 0.072
	lamp_sphere.radial_segments = 8
	lamp_sphere.rings = 4
	_indicator_mesh.mesh = lamp_sphere
	_indicator_mesh.position = Vector3(-0.24, 0.22, 0.17)

	_indicator_material = StandardMaterial3D.new()
	_indicator_material.albedo_color = INDICATOR_COLOR_OK
	_indicator_material.emission_enabled = true
	_indicator_material.emission = INDICATOR_COLOR_OK
	_indicator_material.emission_energy_multiplier = 1.6
	_indicator_material.roughness = 0.35
	_indicator_mesh.material_override = _indicator_material
	add_child(_indicator_mesh)

	_indicator_light = OmniLight3D.new()
	_indicator_light.name = "MotorIndicatorLight"
	_indicator_light.position = Vector3(-0.24, 0.22, 0.22)
	_indicator_light.light_color = INDICATOR_COLOR_OK
	_indicator_light.light_energy = 0.35
	_indicator_light.light_specular = 0.0
	_indicator_light.omni_range = 1.4
	add_child(_indicator_light)


func _refresh_indicator(_delta: float) -> void:
	if _indicator_material == null or _indicator_light == null:
		return
	var col: Color = INDICATOR_COLOR_OK
	var energy: float = 1.6
	var light_e: float = 0.35

	if motor_broken and not is_emergency_pulling:
		var blink_on: bool = _blink_phase < 0.5
		col = INDICATOR_COLOR_BROKEN if blink_on else INDICATOR_COLOR_OFF
		energy = 2.6 if blink_on else 0.0
		light_e = 0.55 if blink_on else 0.0
	elif is_any_electric_pull_active():
		var pulse: float = 0.5 + 0.5 * sin(_blink_phase * TAU * 2.0)
		col = INDICATOR_COLOR_ACTIVE
		energy = lerpf(1.2, 2.8, pulse)
		light_e = lerpf(0.28, 0.65, pulse)

	_indicator_material.albedo_color = col
	_indicator_material.emission = col
	_indicator_material.emission_energy_multiplier = energy
	_indicator_light.light_color = col
	_indicator_light.light_energy = light_e


func _setup_fx() -> void:
	if _spark_light != null:
		return
	_spark_light = OmniLight3D.new()
	_spark_light.name = "MotorSparkLight"
	_spark_light.position = Vector3(-0.22, 0.16, 0.18)
	_spark_light.light_color = Color(1.0, 0.72, 0.34, 1.0)
	_spark_light.light_energy = 0.0
	_spark_light.omni_range = 2.4
	_spark_light.visible = false
	add_child(_spark_light)

	var puff_mesh := SphereMesh.new()
	puff_mesh.radius = 0.055
	puff_mesh.height = 0.11
	puff_mesh.radial_segments = 6
	puff_mesh.rings = 3

	for i: int in range(4):
		var m := MeshInstance3D.new()
		m.name = "MotorSmokePuff_%d" % i
		m.mesh = puff_mesh
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.22, 0.22, 0.24, 0.0)
		m.material_override = mat
		m.visible = false
		add_child(m)
		_smoke_puffs.append({
			"mesh": m,
			"material": mat,
			"active": false,
			"age": 0.0,
			"duration": 0.9,
			"origin": Vector3(-0.24, 0.24, 0.12),
			"vel": Vector3.ZERO,
		})


func _trigger_burnout_fx() -> void:
	_spark_timer = 0.35
	if _spark_light != null:
		_spark_light.visible = true
		_spark_light.light_energy = 3.2
	for i: int in range(_smoke_puffs.size()):
		var puff: Dictionary = _smoke_puffs[i]
		var m: MeshInstance3D = puff["mesh"] as MeshInstance3D
		var spread_x: float = (float(i) - 1.5) * 0.09
		var spread_z: float = 0.06 + float(i % 2) * 0.08
		puff["active"] = true
		puff["age"] = -float(i) * 0.08
		puff["duration"] = 0.85 + float(i) * 0.12
		puff["origin"] = Vector3(-0.24 + spread_x * 0.3, 0.24, 0.12)
		puff["vel"] = Vector3(spread_x, 0.55 + float(i) * 0.08, spread_z)
		if m != null:
			m.position = puff["origin"] as Vector3
			m.scale = Vector3.ONE * 0.65
			m.visible = true
	_play_burnout_audio()


func _tick_fx(delta: float) -> void:
	if _spark_timer > 0.0:
		_spark_timer = maxf(_spark_timer - delta, 0.0)
		if _spark_light != null:
			var t: float = _spark_timer / 0.35
			_spark_light.light_energy = 3.2 * t * (0.4 + 0.6 * absf(sin(t * 28.0)))
			if _spark_timer <= 0.0:
				_spark_light.visible = false
				_spark_light.light_energy = 0.0

	for puff: Dictionary in _smoke_puffs:
		if not bool(puff.get("active", false)):
			continue
		var age: float = float(puff["age"]) + delta
		puff["age"] = age
		var dur: float = maxf(float(puff["duration"]), 0.1)
		var m: MeshInstance3D = puff["mesh"] as MeshInstance3D
		var mat: StandardMaterial3D = puff["material"] as StandardMaterial3D
		if age < 0.0:
			if m != null:
				m.visible = false
			continue
		if age >= dur:
			puff["active"] = false
			if m != null:
				m.visible = false
			continue
		var norm: float = age / dur
		var origin: Vector3 = puff["origin"] as Vector3
		var vel: Vector3 = puff["vel"] as Vector3
		if m != null:
			m.visible = true
			m.position = origin + vel * age
			var puff_size: float = lerpf(0.65, 2.2, norm)
			m.scale = Vector3.ONE * puff_size
		if mat != null:
			mat.albedo_color = Color(0.22, 0.22, 0.24, (1.0 - norm) * 0.52)


func _setup_audio() -> void:
	if _hum_player != null:
		return
	var sfx_idx: int = AudioServer.get_bus_index(&"SFX")

	_hum_player = AudioStreamPlayer3D.new()
	_hum_player.name = "MotorHumAudio"
	if sfx_idx != -1:
		_hum_player.bus = &"SFX"
	_hum_player.unit_size = 5.0
	_hum_player.max_distance = 28.0
	_hum_player.volume_db = -11.0
	add_child(_hum_player)
	_hum_stream = _build_motor_hum_wav()
	_hum_player.stream = _hum_stream

	_burn_player = AudioStreamPlayer3D.new()
	_burn_player.name = "MotorBurnoutAudio"
	if sfx_idx != -1:
		_burn_player.bus = &"SFX"
	_burn_player.unit_size = 6.0
	_burn_player.max_distance = 32.0
	_burn_player.volume_db = -5.5
	add_child(_burn_player)
	_burn_stream = _build_burnout_wav()
	_burn_player.stream = _burn_stream


func _start_hum_audio() -> void:
	if _hum_player != null and _hum_stream != null and not _hum_player.playing:
		_hum_player.play()


func _stop_hum_audio() -> void:
	if _hum_player != null and _hum_player.playing:
		_hum_player.stop()


func _play_burnout_audio() -> void:
	if _burn_player != null and _burn_stream != null:
		_burn_player.play()


func _build_motor_hum_wav() -> AudioStreamWAV:
	var sample_rate: int = 16000
	var duration_sec: float = 0.5
	var sample_count: int = int(float(sample_rate) * duration_sec)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i: int in range(sample_count):
		var t: float = float(i) / float(sample_rate)
		var f1: float = sin(TAU * 110.0 * t) * 0.45
		var f2: float = sin(TAU * 220.0 * t) * 0.25
		var f3: float = sin(TAU * 56.0 * t) * 0.20
		var buzz: float = (f1 + f2 + f3) * 0.55
		var s: int = clampi(int(round(buzz * 32767.0)), -32767, 32767)
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = sample_count
	wav.data = data
	return wav


func _build_burnout_wav() -> AudioStreamWAV:
	var sample_rate: int = 22050
	var duration_sec: float = 0.42
	var sample_count: int = int(float(sample_rate) * duration_sec)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 47047
	for i: int in range(sample_count):
		var t: float = float(i) / float(sample_rate)
		var pop: float = rng.randf_range(-1.0, 1.0) * exp(-t * 36.0) * 0.80
		var whine_freq: float = lerpf(620.0, 90.0, clampf(t / 0.35, 0.0, 1.0))
		var whine: float = sin(TAU * whine_freq * t) * exp(-t * 7.5) * 0.45
		var hiss: float = rng.randf_range(-1.0, 1.0) * exp(-t * 6.0) * 0.18
		var sample: float = (pop + whine + hiss) * 0.72
		var s: int = clampi(int(round(sample * 32767.0)), -32767, 32767)
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = data
	return wav
