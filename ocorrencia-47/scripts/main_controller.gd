extends Node3D
class_name MainController

enum PlayerState {
	ON_BOAT,
	IN_WATER,
}

enum MissionState {
	ACTIVE,
	COMPLETED,
	GAME_OVER,
}

signal player_state_changed(new_state: PlayerState)
signal mission_state_changed(new_state: MissionState)

@export var boat: RigidBody3D
@export var diver: CharacterBody3D
@export var ocean: Node3D
@export var camera_controller: Node3D
@export var tether_cable: Node3D
@export var cable_cut_manager: Node
@export var predator_traces: Node3D
@export var bioluminescent_school: Node3D
@export var weather_system: Node3D
@export var core_boundary: Node3D
@export var oxygen_system: Node
@export var rescue_target: Node3D
@export var seabed: Node3D
@export var water_entry_point: Marker3D
@export var boarding_point: Marker3D
@export var change_vision_area: Area3D
@export var interaction_hint: Label
@export var oxygen_bar: ProgressBar
@export var oxygen_label: Label
@export var compass_label: Label
@export var objective_label: Label
@export var biome_indicator: Label
@export var alert_label: Label
@export var status_banner: Label
@export var agony_vignette: ColorRect
@export var agony_audio: AudioStreamPlayer
@export var boarding_range: float = 4.5
@export var game_over_restart_delay: float = 3.0
@export_range(5.0, 10.0, 0.5) var agony_duration: float = 7.5

var player_state: PlayerState = PlayerState.ON_BOAT
var mission_state: MissionState = MissionState.ACTIVE
var is_emergency: bool = false
var is_boat_first_person: bool = false

var _restart_timer: float = 0.0
var _end_lockout: float = 0.0
var _biome_indicator_visible: bool = false
var _diver_in_change_vision: bool = false
var _in_agony: bool = false
var _agony_timer: float = 0.0
var _agony_time: float = 0.0
var _alert_timer: float = 0.0
var _debug_cut_armed: bool = false
var _debug_cut_timer: float = 0.0


func _ready() -> void:
	if boat == null:
		boat = get_node_or_null("Boat") as RigidBody3D
	if diver == null:
		diver = get_node_or_null("Diver") as CharacterBody3D
	if ocean == null:
		ocean = get_node_or_null("Ocean") as Node3D
	if camera_controller == null:
		camera_controller = get_node_or_null("CameraRig") as Node3D
	if tether_cable == null:
		tether_cable = get_node_or_null("TetherCable") as Node3D
	if cable_cut_manager == null:
		cable_cut_manager = get_node_or_null("CableCutManager")
	if predator_traces == null:
		predator_traces = get_node_or_null("PredatorTraces") as Node3D
	if bioluminescent_school == null:
		bioluminescent_school = get_node_or_null("BioluminescentSchool") as Node3D
	if weather_system == null:
		weather_system = get_node_or_null("WeatherSystem") as Node3D
	if core_boundary == null:
		core_boundary = get_node_or_null("CoreBoundary") as Node3D
	if oxygen_system == null:
		oxygen_system = get_node_or_null("OxygenSystem")
	if rescue_target == null:
		rescue_target = get_node_or_null("RescueTarget") as Node3D
	if seabed == null:
		seabed = get_node_or_null("Seabed") as Node3D
	if water_entry_point == null and boat != null:
		water_entry_point = boat.get_node_or_null("WaterEntryPoint") as Marker3D
	if boarding_point == null and boat != null:
		boarding_point = boat.get_node_or_null("BoardingPoint") as Marker3D
	if change_vision_area == null and boat != null:
		change_vision_area = boat.get_node_or_null("change_vision") as Area3D
	if interaction_hint == null:
		interaction_hint = get_node_or_null("OverlayLayer/InteractionHint") as Label
	if oxygen_bar == null:
		oxygen_bar = get_node_or_null("OverlayLayer/OxygenPanel/OxygenBar") as ProgressBar
	if oxygen_label == null:
		oxygen_label = get_node_or_null("OverlayLayer/OxygenPanel/OxygenLabel") as Label
	if compass_label == null:
		compass_label = get_node_or_null("OverlayLayer/CompassLabel") as Label
	if objective_label == null:
		objective_label = get_node_or_null("OverlayLayer/ObjectiveLabel") as Label
	if biome_indicator == null:
		biome_indicator = get_node_or_null("OverlayLayer/BiomeIndicator") as Label
	if alert_label == null:
		alert_label = get_node_or_null("OverlayLayer/AlertLabel") as Label
	if status_banner == null:
		status_banner = get_node_or_null("OverlayLayer/StatusBanner") as Label
	if agony_vignette == null:
		agony_vignette = get_node_or_null("OverlayLayer/AgonyVignette") as ColorRect
	if agony_audio == null:
		agony_audio = get_node_or_null("AgonyAudio") as AudioStreamPlayer

	if agony_audio != null and agony_audio.stream == null:
		agony_audio.stream = ProceduralSFX.create_agony_breath_loop()

	if boat != null and boat.has_method("set_controls_enabled"):
		boat.set_controls_enabled(true)
	if diver != null and diver.has_method("exit_water"):
		diver.exit_water()
	if tether_cable != null and tether_cable.has_method("set_active"):
		tether_cable.set_active(false)
	if ocean != null and ocean.has_method("set_follow_target") and boat != null:
		ocean.set_follow_target(boat)

	if oxygen_system != null:
		if oxygen_system.has_signal("oxygen_changed") and not oxygen_system.oxygen_changed.is_connected(_on_oxygen_changed):
			oxygen_system.oxygen_changed.connect(_on_oxygen_changed)
		if oxygen_system.has_signal("oxygen_depleted") and not oxygen_system.oxygen_depleted.is_connected(_on_oxygen_depleted):
			oxygen_system.oxygen_depleted.connect(_on_oxygen_depleted)
		var max_ox: float = float(oxygen_system.get("max_oxygen"))
		var cur_ox: float = float(oxygen_system.get("current_oxygen"))
		_on_oxygen_changed(cur_ox, max_ox, clampf(cur_ox / maxf(max_ox, 0.01), 0.0, 1.0))

	if cable_cut_manager != null:
		if cable_cut_manager.has_signal("cut_tell_triggered") and not cable_cut_manager.cut_tell_triggered.is_connected(_on_cut_tell_triggered):
			cable_cut_manager.cut_tell_triggered.connect(_on_cut_tell_triggered)
		if cable_cut_manager.has_signal("cable_cut_executed") and not cable_cut_manager.cable_cut_executed.is_connected(_on_cable_cut_executed):
			cable_cut_manager.cable_cut_executed.connect(_on_cable_cut_executed)

	if core_boundary != null and core_boundary.has_signal("boundary_proximity_changed"):
		if not core_boundary.boundary_proximity_changed.is_connected(_on_boundary_proximity_changed):
			core_boundary.boundary_proximity_changed.connect(_on_boundary_proximity_changed)

	if change_vision_area != null:
		if not change_vision_area.body_entered.is_connected(_on_change_vision_body_entered):
			change_vision_area.body_entered.connect(_on_change_vision_body_entered)
		if not change_vision_area.body_exited.is_connected(_on_change_vision_body_exited):
			change_vision_area.body_exited.connect(_on_change_vision_body_exited)

	if status_banner != null:
		status_banner.visible = false
	if biome_indicator != null:
		biome_indicator.visible = false
	if alert_label != null:
		alert_label.visible = false
	_set_agony_vignette(0.0, 0.0)

	_update_ui()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo:
			var code: Key = key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
			if code == KEY_F:
				if mission_state == MissionState.ACTIVE and player_state == PlayerState.ON_BOAT:
					_enter_water()
					get_viewport().set_input_as_handled()
			elif code == KEY_P:
				_biome_indicator_visible = not _biome_indicator_visible
				if biome_indicator != null:
					biome_indicator.visible = _biome_indicator_visible
				_update_biome_indicator()
				get_viewport().set_input_as_handled()
			elif code == KEY_F6:
				var settings: Node = get_node_or_null("/root/GameSettings")
				var debug_ok: bool = settings != null and settings.get("debug_unlocked") == true
				if debug_ok and mission_state == MissionState.ACTIVE and weather_system != null:
					var next_w: int = int(settings.cycle_weather_mode()) if settings.has_method("cycle_weather_mode") else 0
					if weather_system.has_method("set_weather"):
						weather_system.set_weather(next_w, false)
					var w_name: String = str(settings.get_weather_display_name(next_w)) if settings.has_method("get_weather_display_name") else str(weather_system.get_weather_name())
					var eff_fog: int = int(roundf(float(weather_system.get_effective_fog_distance()))) if weather_system.has_method("get_effective_fog_distance") else 115
					_show_alert("[DEBUG] Clima: %s | Névoa efetiva: %d m | FPS: %d" % [w_name, eff_fog, Engine.get_frames_per_second()], Color(0.74, 0.92, 1.0, 1.0), 2.5)
					get_viewport().set_input_as_handled()
			elif code == KEY_MINUS or code == KEY_KP_SUBTRACT or code == KEY_EQUAL or code == KEY_KP_ADD:
				var settings: Node = get_node_or_null("/root/GameSettings")
				var debug_ok: bool = settings != null and settings.get("debug_unlocked") == true
				if debug_ok and mission_state == MissionState.ACTIVE and weather_system != null:
					var step: float = -15.0 if (code == KEY_MINUS or code == KEY_KP_SUBTRACT) else 15.0
					var base_dist: float = float(settings.get_fog_distance()) if settings.has_method("get_fog_distance") else 115.0
					var next_dist: float = clampf(base_dist + step, 50.0, 240.0)
					if settings.has_method("set_fog_distance"):
						settings.set_fog_distance(next_dist)
					if weather_system.has_method("set_base_fog_distance"):
						weather_system.set_base_fog_distance(next_dist)
					var w_name: String = str(weather_system.get_weather_name()) if weather_system.has_method("get_weather_name") else "Dia"
					_show_alert("[DEBUG] Névoa base: %d m (%s) | FPS: %d" % [int(roundf(next_dist)), w_name, Engine.get_frames_per_second()], Color(0.74, 0.92, 1.0, 1.0), 2.2)
					get_viewport().set_input_as_handled()
			elif code == KEY_F7:
				var settings: Node = get_node_or_null("/root/GameSettings")
				var debug_ok: bool = settings != null and settings.get("debug_unlocked") == true
				if debug_ok and mission_state == MissionState.ACTIVE and player_state == PlayerState.IN_WATER:
					if cable_cut_manager != null and cable_cut_manager.has_method("force_cut_now"):
						cable_cut_manager.force_cut_now(true)
						get_viewport().set_input_as_handled()
			elif code == KEY_F8:
				var settings: Node = get_node_or_null("/root/GameSettings")
				var debug_ok: bool = settings != null and settings.get("debug_unlocked") == true
				if debug_ok and mission_state == MissionState.ACTIVE and predator_traces != null and predator_traces.has_method("trigger_debug_trace"):
					var desc: String = str(predator_traces.trigger_debug_trace())
					_show_alert("[DEBUG] Rastro indireto: %s" % desc, Color(0.68, 0.88, 1.0, 1.0), 2.2)
					get_viewport().set_input_as_handled()
			elif code == KEY_F9:
				var settings: Node = get_node_or_null("/root/GameSettings")
				var debug_ok: bool = settings != null and settings.get("debug_unlocked") == true
				if debug_ok and mission_state == MissionState.ACTIVE and bioluminescent_school != null and bioluminescent_school.has_method("trigger_flee"):
					var school_center: Vector3 = bioluminescent_school.get_centroid() if bioluminescent_school.has_method("get_centroid") else bioluminescent_school.global_position
					var stimulus_pos: Vector3 = school_center + Vector3(6.0, -2.0, -6.0)
					bioluminescent_school.trigger_flee(stimulus_pos)
					_show_alert("[DEBUG] Estímulo no cardume (fuga + silêncio súbito)", Color(0.45, 0.96, 0.92, 1.0), 2.0)
					get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if mission_state == MissionState.GAME_OVER:
		_end_lockout = maxf(0.0, _end_lockout - delta)
		_restart_timer -= delta
		if status_banner != null:
			status_banner.text = "OXIGÊNIO ESGOTADO — GAME OVER\nReiniciando em %.1fs... (ou aperte [%s])" % [maxf(_restart_timer, 0.0), _get_interact_key_text()]
		if _restart_timer <= 0.0 or (_end_lockout <= 0.0 and Input.is_action_just_pressed("interact")):
			get_tree().reload_current_scene()
		return

	if mission_state == MissionState.COMPLETED:
		_end_lockout = maxf(0.0, _end_lockout - delta)
		if _end_lockout <= 0.0 and Input.is_action_just_pressed("interact"):
			get_tree().reload_current_scene()
		return

	if _debug_cut_armed and player_state == PlayerState.IN_WATER:
		_debug_cut_timer -= delta
		if _debug_cut_timer <= 0.0:
			_debug_cut_armed = false
			if cable_cut_manager != null and cable_cut_manager.has_method("force_cut_now"):
				cable_cut_manager.force_cut_now(true)

	if _alert_timer > 0.0:
		_alert_timer -= delta
		if _alert_timer <= 0.0 and alert_label != null:
			alert_label.visible = false

	if Input.is_action_just_pressed("interact"):
		if player_state == PlayerState.ON_BOAT:
			_set_boat_first_person(not is_boat_first_person)
		elif player_state == PlayerState.IN_WATER:
			if _can_collect_target():
				rescue_target.collect()
			elif _is_diver_in_change_vision():
				_board_boat(true)
			elif _can_board_boat():
				_board_boat(false)

	if _in_agony:
		_update_agony(delta)

	_update_ui()


func _enter_water() -> void:
	if boat == null or diver == null or camera_controller == null:
		return

	is_boat_first_person = false
	_diver_in_change_vision = false

	var spawn_pos: Vector3 = water_entry_point.global_position if water_entry_point != null else (boat.global_position + boat.global_basis.x * 2.2)
	if ocean != null and ocean.has_method("get_wave_height"):
		spawn_pos.y = ocean.get_wave_height(spawn_pos.x, spawn_pos.z) - 0.30

	var outward := Vector3(spawn_pos.x - boat.global_position.x, 0.0, spawn_pos.z - boat.global_position.z)
	var spawn_yaw: float = atan2(-outward.x, -outward.z) if outward.length_squared() > 0.001 else 0.0

	if boat.has_method("set_controls_enabled"):
		boat.set_controls_enabled(false)

	diver.enter_water(spawn_pos, spawn_yaw)

	var already_cut: bool = cable_cut_manager != null and cable_cut_manager.has_method("is_cut") and cable_cut_manager.is_cut() == true
	if not already_cut and tether_cable != null and tether_cable.has_method("set_active"):
		tether_cable.set_active(true)

	if ocean != null and ocean.has_method("set_follow_target"):
		ocean.set_follow_target(diver)

	if camera_controller.has_method("set_first_person_anchor") and diver.has_method("get_head_anchor"):
		camera_controller.set_first_person_anchor(diver.get_head_anchor())
	if camera_controller.has_method("set_look_yaw"):
		camera_controller.set_look_yaw(spawn_yaw)
	if camera_controller.has_method("set_mode"):
		camera_controller.set_mode(CameraController.CameraMode.FIRST_PERSON)

	player_state = PlayerState.IN_WATER
	player_state_changed.emit(player_state)

	var settings: Node = get_node_or_null("/root/GameSettings")
	if not already_cut and settings != null and settings.has_method("get_force_cut_on_dive") and settings.get_force_cut_on_dive() == true:
		_debug_cut_armed = true
		_debug_cut_timer = 1.2
	if settings != null and settings.has_method("get_predator_debug_enabled") and settings.get_predator_debug_enabled() == true:
		if predator_traces != null and predator_traces.has_method("arm_early_debug_trace"):
			predator_traces.arm_early_debug_trace(4.5)


func _board_boat(enter_first_person: bool = false) -> void:
	if boat == null or diver == null or camera_controller == null:
		return

	_stop_agony()
	_debug_cut_armed = false
	_diver_in_change_vision = false
	is_boat_first_person = enter_first_person

	diver.exit_water()

	if tether_cable != null and tether_cable.has_method("set_active"):
		tether_cable.set_active(false)

	if boat.has_method("stop_emergency_drift"):
		boat.stop_emergency_drift()
	if boat.has_method("set_controls_enabled"):
		boat.set_controls_enabled(true)

	if ocean != null and ocean.has_method("set_follow_target"):
		ocean.set_follow_target(boat)

	if camera_controller.has_method("set_mode"):
		var target_cam_mode := CameraController.CameraMode.FIRST_PERSON_BOAT if enter_first_person else CameraController.CameraMode.THIRD_PERSON_BOAT
		camera_controller.set_mode(target_cam_mode)

	player_state = PlayerState.ON_BOAT
	player_state_changed.emit(player_state)

	if rescue_target != null and rescue_target.get("is_collected") == true:
		_trigger_mission_complete()


func _set_boat_first_person(enabled: bool) -> void:
	if player_state != PlayerState.ON_BOAT or camera_controller == null:
		return
	is_boat_first_person = enabled
	if diver != null and diver.get("is_active") == true and diver.has_method("exit_water"):
		diver.exit_water()
	if boat != null and boat.has_method("set_controls_enabled"):
		boat.set_controls_enabled(true)
	if camera_controller.has_method("set_mode"):
		var target_cam_mode := CameraController.CameraMode.FIRST_PERSON_BOAT if enabled else CameraController.CameraMode.THIRD_PERSON_BOAT
		camera_controller.set_mode(target_cam_mode)


func _on_change_vision_body_entered(body: Node3D) -> void:
	if body == diver:
		_diver_in_change_vision = true


func _on_change_vision_body_exited(body: Node3D) -> void:
	if body == diver:
		_diver_in_change_vision = false


func _is_diver_in_change_vision() -> bool:
	if player_state != PlayerState.IN_WATER or diver == null or change_vision_area == null:
		return false
	return _diver_in_change_vision or change_vision_area.overlaps_body(diver)


func _can_board_boat() -> bool:
	if diver == null or boarding_point == null:
		return false
	return diver.global_position.distance_to(boarding_point.global_position) <= boarding_range


func _can_collect_target() -> bool:
	if diver == null or rescue_target == null or not rescue_target.has_method("can_collect"):
		return false
	return rescue_target.can_collect(diver.global_position)


func _on_cut_tell_triggered(stage: int) -> void:
	if stage == 1:
		_show_alert("O cabo está estalando sob tensão...", Color(1.0, 0.84, 0.32, 1.0), 2.4)
	elif stage >= 2:
		_show_alert("CABO PRESTES A ROMPER!", Color(1.0, 0.36, 0.22, 1.0), 2.2)


func _on_cable_cut_executed() -> void:
	is_emergency = true
	if boat != null and boat.has_method("start_emergency_drift"):
		boat.start_emergency_drift(boat.global_position)
	if oxygen_system != null and oxygen_system.has_method("apply_emergency_pressure"):
		oxygen_system.apply_emergency_pressure()
	_show_alert("EMERGÊNCIA: CABO CORTADO! Siga luz, som do motor e bolhas.", Color(1.0, 0.26, 0.22, 1.0), 5.5)


func _on_boundary_proximity_changed(proximity_ratio: float, at_limit: bool) -> void:
	if mission_state != MissionState.ACTIVE or _in_agony or _alert_timer > 0.25:
		return
	if at_limit:
		_show_alert("LIMITE DO NÚCLEO ATINGIDO — RETORNE À ÁREA JOGÁVEL", Color(1.0, 0.56, 0.26, 1.0), 1.4)
	elif proximity_ratio >= 0.45:
		_show_alert("Aproximando-se do limite do núcleo...", Color(1.0, 0.84, 0.42, 1.0), 1.0)


func _on_oxygen_depleted() -> void:
	if mission_state != MissionState.ACTIVE or _in_agony:
		return
	_start_agony()


func _start_agony() -> void:
	_in_agony = true
	_agony_timer = agony_duration
	_agony_time = 0.0
	if agony_audio != null and agony_audio.stream != null:
		agony_audio.pitch_scale = 1.0
		agony_audio.volume_db = -6.0
		agony_audio.play()
	_show_alert("SEM OXIGÊNIO — SUBA AGORA!", Color(1.0, 0.22, 0.22, 1.0), agony_duration)


func _update_agony(delta: float) -> void:
	var diver_submerged: bool = player_state == PlayerState.IN_WATER and diver != null and diver.get("is_submerged") == true
	if not diver_submerged:
		_stop_agony()
		return

	_agony_timer -= delta
	_agony_time += delta
	var progress: float = clampf(1.0 - _agony_timer / maxf(agony_duration, 0.1), 0.0, 1.0)
	var pulse: float = 0.5 + 0.5 * sin(_agony_time * lerpf(5.0, 12.0, progress))
	_set_agony_vignette(lerpf(0.32, 0.98, progress), pulse)

	if agony_audio != null and agony_audio.playing:
		agony_audio.pitch_scale = lerpf(1.0, 1.55, progress)
		agony_audio.volume_db = lerpf(-6.0, 1.5, progress)

	if _agony_timer <= 0.0:
		_stop_agony()
		_trigger_game_over()


func _stop_agony() -> void:
	if not _in_agony:
		return
	_in_agony = false
	_agony_timer = 0.0
	_set_agony_vignette(0.0, 0.0)
	if agony_audio != null and agony_audio.playing:
		agony_audio.stop()
	if alert_label != null and mission_state == MissionState.ACTIVE:
		alert_label.visible = false


func _set_agony_vignette(intensity_val: float, pulse_val: float) -> void:
	if agony_vignette == null:
		return
	agony_vignette.visible = intensity_val > 0.005
	var mat := agony_vignette.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("intensity", intensity_val)
		mat.set_shader_parameter("pulse", pulse_val)


func _trigger_game_over() -> void:
	if mission_state != MissionState.ACTIVE:
		return
	mission_state = MissionState.GAME_OVER
	_restart_timer = game_over_restart_delay
	_end_lockout = 0.45

	if diver != null:
		diver.set_physics_process(false)
	if boat != null and boat.has_method("set_controls_enabled"):
		boat.set_controls_enabled(false)
	if interaction_hint != null:
		interaction_hint.visible = false
	if alert_label != null:
		alert_label.visible = false
	if status_banner != null:
		status_banner.modulate = Color(1.0, 0.38, 0.34, 1.0)
		status_banner.text = "OXIGÊNIO ESGOTADO — GAME OVER\nReiniciando em %.1fs... (ou aperte [%s])" % [_restart_timer, _get_interact_key_text()]
		status_banner.visible = true

	mission_state_changed.emit(mission_state)


func _trigger_mission_complete() -> void:
	mission_state = MissionState.COMPLETED
	_end_lockout = 0.45

	if oxygen_system != null:
		oxygen_system.set("enabled", false)
	if boat != null and boat.has_method("set_controls_enabled"):
		boat.set_controls_enabled(false)
	if interaction_hint != null:
		interaction_hint.visible = false
	if alert_label != null:
		alert_label.visible = false
	if objective_label != null:
		objective_label.text = "Missão concluída!"
	if status_banner != null:
		status_banner.modulate = Color(0.45, 1.0, 0.65, 1.0)
		status_banner.text = "MISSÃO CONCLUÍDA — Alvo resgatado!\nAperte [%s] para testar novamente" % _get_interact_key_text()
		status_banner.visible = true

	mission_state_changed.emit(mission_state)


func _on_oxygen_changed(current: float, maximum: float, ratio: float) -> void:
	if oxygen_bar != null:
		oxygen_bar.max_value = maximum
		oxygen_bar.value = current
		var low_thresh_ratio: float = 0.30
		if oxygen_system != null:
			low_thresh_ratio = float(oxygen_system.get("low_oxygen_threshold")) / maxf(maximum, 0.01)
		if ratio <= low_thresh_ratio:
			oxygen_bar.modulate = Color(1.0, 0.28, 0.22, 1.0)
		elif ratio < 0.45:
			oxygen_bar.modulate = Color(1.0, 0.85, 0.25, 1.0)
		else:
			oxygen_bar.modulate = Color(0.55, 0.92, 1.0, 1.0)

	if oxygen_label != null:
		var suffix: String = ""
		if oxygen_system != null and oxygen_system.get("is_draining") == true and float(oxygen_system.get("active_tension_ratio")) > 0.15:
			suffix = "  [CABO TENSIONADO]"
		elif is_emergency:
			suffix = "  [EMERGÊNCIA]"
		oxygen_label.text = "O2: %d/%d (%d%%)%s" % [
			int(roundf(current)),
			int(roundf(maximum)),
			int(roundf(ratio * 100.0)),
			suffix,
		]


func _show_alert(msg: String, col: Color, duration: float) -> void:
	if alert_label == null:
		return
	alert_label.text = msg
	alert_label.modulate = col
	alert_label.visible = true
	_alert_timer = duration


func _update_ui() -> void:
	_update_compass()

	if objective_label != null:
		if rescue_target != null and rescue_target.get("is_collected") == true:
			if is_emergency:
				objective_label.text = "EMERGÊNCIA: Intercepte o barco (luz, som e bolhas)"
			else:
				objective_label.text = "Alvo coletado — retorne ao barco!"
		elif rescue_target != null:
			var ref_node: Node3D = boat
			if player_state == PlayerState.IN_WATER and diver != null:
				ref_node = diver
			var dist: float = ref_node.global_position.distance_to(rescue_target.global_position) if ref_node != null else 0.0
			if is_emergency:
				objective_label.text = "EMERGÊNCIA (sem cabo) | Alvo: %d m" % int(roundf(dist))
			else:
				objective_label.text = "Objetivo: Colete o alvo no fundo (%d m)" % int(roundf(dist))

	if _biome_indicator_visible:
		_update_biome_indicator()

	if interaction_hint == null:
		return

	var key_text: String = _get_interact_key_text()
	if player_state == PlayerState.ON_BOAT:
		if is_boat_first_person:
			interaction_hint.text = "[%s] Voltar para 3ª pessoa  |  [F] Entrar na água" % key_text
		else:
			interaction_hint.text = "[%s] 1ª pessoa na cabine  |  [F] Entrar na água" % key_text
		interaction_hint.visible = true
	elif _can_collect_target():
		interaction_hint.text = "[%s] Coletar alvo" % key_text
		interaction_hint.visible = true
	elif _is_diver_in_change_vision():
		var target_done: bool = rescue_target != null and rescue_target.get("is_collected") == true
		interaction_hint.text = "[%s] Entrar em 1ª pessoa na cabine (concluir)" % key_text if target_done else "[%s] Entrar em 1ª pessoa na cabine" % key_text
		interaction_hint.visible = true
	elif _can_board_boat():
		var target_done: bool = rescue_target != null and rescue_target.get("is_collected") == true
		interaction_hint.text = "[%s] Subir no barco (concluir)" % key_text if target_done else "[%s] Subir no barco" % key_text
		interaction_hint.visible = true
	else:
		interaction_hint.visible = false


func _update_compass() -> void:
	if compass_label == null or camera_controller == null:
		return
	var yaw: float = float(camera_controller.call("get_aim_yaw")) if camera_controller.has_method("get_aim_yaw") else 0.0
	var heading_deg: float = fposmod(rad_to_deg(-yaw), 360.0)
	var dirs: Array[String] = ["N", "NE", "L", "SE", "S", "SO", "O", "NO"]
	var idx: int = int(floorf((heading_deg + 22.5) / 45.0)) % 8
	compass_label.text = "Bússola: %s (%03d°)" % [dirs[idx], int(roundf(heading_deg)) % 360]


func _update_biome_indicator() -> void:
	if not _biome_indicator_visible or biome_indicator == null or seabed == null:
		return
	if not seabed.has_method("get_biome_at") or not seabed.has_method("get_biome_display_name"):
		return

	var ref_node: Node3D = boat
	if player_state == PlayerState.IN_WATER and diver != null:
		ref_node = diver
	if ref_node == null:
		return

	var pos: Vector3 = ref_node.global_position
	var biome: int = int(seabed.get_biome_at(pos.x, pos.z))
	var biome_name: String = str(seabed.get_biome_display_name(biome))
	var floor_y: float = float(seabed.get_height_at(pos.x, pos.z)) if seabed.has_method("get_height_at") else -12.0
	var floor_depth: float = maxf(0.0, -floor_y)
	var current_depth: float = float(diver.get_depth()) if (player_state == PlayerState.IN_WATER and diver != null and diver.has_method("get_depth")) else 0.0
	var trans_info: String = str(seabed.get_transition_info_at(pos.x, pos.z)) if seabed.has_method("get_transition_info_at") else ""

	biome_indicator.text = "Bioma: %s\nFundo: %.1f m | Prof.: %.1f m\n%s" % [
		biome_name,
		floor_depth,
		current_depth,
		trans_info,
	]

	match biome:
		ProceduralSeabed.Biome.LAND:
			biome_indicator.modulate = Color(0.85, 0.92, 0.62, 1.0)
		ProceduralSeabed.Biome.SHALLOW:
			biome_indicator.modulate = Color(0.62, 0.96, 0.88, 1.0)
		ProceduralSeabed.Biome.OCEANIC:
			biome_indicator.modulate = Color(0.55, 0.82, 1.0, 1.0)
		ProceduralSeabed.Biome.ABYSSAL:
			biome_indicator.modulate = Color(0.76, 0.65, 1.0, 1.0)


func _get_interact_key_text() -> String:
	var settings: Node = get_node_or_null("/root/GameSettings")
	if settings != null and settings.has_method("get_action_key_label"):
		return str(settings.get_action_key_label(&"interact"))
	return "E"
