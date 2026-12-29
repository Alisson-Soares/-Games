class_name PlayerItemController
extends Node
## Controlador da hotbar de 4 bóias, entrada (clicar/segurar/trocar), rig da lanterna e efeitos ativos.

signal hotbar_disabled_changed(disabled: bool)
signal reorder_mode_changed(enabled: bool)
signal swap_source_changed(slot_index: int)
signal hold_progress_changed(slot_index: int, progress: float)
signal feedback_emitted(message: String, is_error: bool)
signal slot_error_flash(slot_index: int)
signal vision_penalty_changed(intensity: float)

const SLOT_ACTIONS: Array[StringName] = [
	&"hotbar_slot_1",
	&"hotbar_slot_2",
	&"hotbar_slot_3",
	&"hotbar_slot_4",
]
const REORDER_ACTION: StringName = &"hotbar_reorder"

@export_group("Test Overrides")
@export_range(1.0, 3600.0, 1.0) var calmative_cooldown_override_sec: float = 1200.0
@export_range(1.0, 3600.0, 1.0) var caffeine_cooldown_override_sec: float = 900.0
@export_range(5.0, 900.0, 5.0) var caffeine_repeat_window_override_sec: float = 300.0

var hotbar: HotbarData = HotbarData.new()

var _player: Player = null
var _weather: WeatherSystem = null
var _psicose: PsicoseManager = null
var _context: ItemUseContext = ItemUseContext.new()

var _flashlight_influence: WaterLightInfluence = null
var _flashlight_spot: SpotLight3D = null

var _last_hotbar_disabled: bool = false
var _reorder_mode: bool = false
var _swap_source_index: int = -1

var _holding_slot_index: int = -1
var _holding_source: StringName = &""
var _holding_elapsed: float = 0.0
var _holding_duration: float = 0.0

var _calmative_effects: Array[Dictionary] = []
var _caffeine_speed_timer: float = 0.0
var _caffeine_speed_mult: float = 1.0
var _time_since_last_caffeine: float = -1.0
var _caffeine_vision_timer: float = 0.0
var _caffeine_vision_strength: float = 0.0


func _ready() -> void:
	_player = get_parent() as Player
	_ensure_input_actions()
	_populate_initial_hotbar()
	_setup_flashlight_rig()
	_bind_state_machine()
	call_deferred(&"_auto_bind_world_systems")


func _ensure_input_actions() -> void:
	var key_defaults: Dictionary = {
		&"hotbar_slot_1": KEY_1,
		&"hotbar_slot_2": KEY_2,
		&"hotbar_slot_3": KEY_3,
		&"hotbar_slot_4": KEY_4,
		&"hotbar_reorder": KEY_R,
	}
	for action_name: StringName in key_defaults.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		if InputMap.action_get_events(action_name).is_empty():
			var ev := InputEventKey.new()
			ev.physical_keycode = key_defaults[action_name] as Key
			InputMap.action_add_event(action_name, ev)


func _populate_initial_hotbar() -> void:
	var flashlight := BasicFlashlightItem.new()
	var calmative := CalmativeMedicineItem.new()
	calmative.cooldown_seconds = calmative_cooldown_override_sec
	var caffeine := CaffeineItem.new()
	caffeine.cooldown_seconds = caffeine_cooldown_override_sec
	caffeine.repeat_penalty_window_seconds = caffeine_repeat_window_override_sec
	var emergency_winch := EmergencyWinchItem.new()

	_connect_item_signals(flashlight)
	_connect_item_signals(calmative)
	_connect_item_signals(caffeine)
	_connect_item_signals(emergency_winch)

	hotbar.set_slot(0, flashlight)
	hotbar.set_slot(1, calmative)
	hotbar.set_slot(2, caffeine)
	hotbar.set_slot(3, emergency_winch)


func emit_feedback(message: String, is_error: bool = false) -> void:
	if not message.is_empty():
		feedback_emitted.emit(message, is_error)


func get_shop_item_status(item_id: StringName, is_equipment: bool = false) -> StringName:
	var idx: int = hotbar.find_item_by_id(item_id)
	if idx != -1:
		var existing: ItemBase = hotbar.get_slot(idx)
		if is_equipment or existing is ContinuousItem:
			return &"already_owned"
		if existing != null and existing.get_max_charges() > 0:
			if existing.get_remaining_charges() >= existing.get_max_charges():
				return &"full"
			return &"refill"
		return &"already_owned"
	if hotbar.find_first_empty() == -1:
		return &"no_space"
	return &"equip"


func grant_or_refill_item(item_id: StringName) -> bool:
	var idx: int = hotbar.find_item_by_id(item_id)
	if idx != -1:
		var existing: ItemBase = hotbar.get_slot(idx)
		if existing == null:
			return false
		existing.restore_charges()
		feedback_emitted.emit(LocalizationManager.t("shop.refilled_item", {"name": existing.get_display_name()}), false)
		return true

	var empty_idx: int = hotbar.find_first_empty()
	if empty_idx == -1:
		return false

	var new_item: ItemBase = null
	match item_id:
		&"calmative_medicine":
			var calm := CalmativeMedicineItem.new()
			calm.cooldown_seconds = calmative_cooldown_override_sec
			new_item = calm
		&"caffeine":
			var caf := CaffeineItem.new()
			caf.cooldown_seconds = caffeine_cooldown_override_sec
			caf.repeat_penalty_window_seconds = caffeine_repeat_window_override_sec
			new_item = caf
		&"basic_flashlight":
			new_item = BasicFlashlightItem.new()
		_:
			return false

	_connect_item_signals(new_item)
	hotbar.set_slot(empty_idx, new_item)
	feedback_emitted.emit(LocalizationManager.t("shop.equipped_item", {"name": new_item.get_display_name()}), false)
	return true


func _connect_item_signals(item: ItemBase) -> void:
	if item is ContinuousItem:
		var cont: ContinuousItem = item as ContinuousItem
		if not cont.auto_deactivated.is_connected(_on_continuous_auto_deactivated):
			cont.auto_deactivated.connect(_on_continuous_auto_deactivated.bind(cont))


func _setup_flashlight_rig() -> void:
	if _player == null or _player.camera_rig == null or _player.camera_rig.camera == null:
		return
	if _flashlight_influence != null and is_instance_valid(_flashlight_influence):
		return

	_flashlight_influence = WaterLightInfluence.new()
	_flashlight_influence.name = "FlashlightWaterInfluence"
	_flashlight_influence.enabled = false
	_flashlight_influence.penetration_depth = 15.0
	_flashlight_influence.custom_range_override = 15.0
	_flashlight_influence.custom_angle_degrees_override = 17.0
	_flashlight_influence.volumetric_beam_enabled = false
	_flashlight_influence.refraction_downward_bias = 0.0
	_flashlight_influence.underwater_intensity_scale = 1.35
	_player.camera_rig.camera.add_child(_flashlight_influence)

	_flashlight_spot = SpotLight3D.new()
	_flashlight_spot.name = "FlashlightSpot"
	_flashlight_spot.position = Vector3(0.14, -0.10, -0.15)
	_flashlight_spot.spot_range = 15.0
	_flashlight_spot.spot_angle = 17.0
	_flashlight_spot.spot_angle_attenuation = 1.65
	_flashlight_spot.spot_attenuation = 1.1
	_flashlight_spot.light_energy = 8.5
	_flashlight_spot.light_color = Color(1.0, 0.95, 0.84, 1.0)
	_flashlight_spot.shadow_enabled = true
	_flashlight_spot.visible = false
	_flashlight_spot.add_to_group(&"fear_light_source")
	_flashlight_spot.set_meta(&"fear_relief_radius", 6.0)
	_flashlight_influence.add_child(_flashlight_spot)


func _bind_state_machine() -> void:
	if _player == null or _player.state_machine == null:
		return
	if not _player.state_machine.state_changed.is_connected(_on_player_state_changed):
		_player.state_machine.state_changed.connect(_on_player_state_changed)


func _auto_bind_world_systems() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var root: Node = tree.current_scene
	if root == null:
		return
	if _weather == null:
		_weather = root.get_node_or_null(NodePath("Weather")) as WeatherSystem
	if _psicose == null:
		_psicose = root.get_node_or_null(NodePath("Psicose")) as PsicoseManager


func bind_world_systems(target_weather: WeatherSystem, target_psicose: PsicoseManager) -> void:
	_weather = target_weather
	_psicose = target_psicose


func get_use_context() -> ItemUseContext:
	_context.player = _player
	_context.boat = _player.boat if _player != null else null
	_context.ocean = _player.ocean if _player != null else null
	_context.weather = _weather
	_context.psicose = _psicose
	_context.effects_target = self
	return _context


func is_hotbar_disabled() -> bool:
	if _player == null:
		return true
	if _player.is_dead or _player.input_blocked:
		return true
	if _player.state_machine != null:
		var ms: PlayerStateMachine.MainState = _player.state_machine.get_main_state()
		if ms == PlayerStateMachine.MainState.PILOTING or ms == PlayerStateMachine.MainState.CLIMBING_LADDER:
			return true
	return false


func is_reorder_mode() -> bool:
	return _reorder_mode


func get_swap_source_index() -> int:
	return _swap_source_index


func get_holding_slot_index() -> int:
	return _holding_slot_index


func get_holding_progress() -> float:
	if _holding_slot_index == -1 or _holding_duration <= 0.001:
		return 0.0
	return clampf(_holding_elapsed / _holding_duration, 0.0, 1.0)


func get_move_speed_multiplier() -> float:
	if _caffeine_speed_timer > 0.0:
		return _caffeine_speed_mult
	return 1.0


func handle_input(event: InputEvent) -> void:
	if is_hotbar_disabled():
		return

	if event.is_action_pressed(REORDER_ACTION):
		toggle_reorder_mode()
		return

	for i: int in range(SLOT_ACTIONS.size()):
		var action_name: StringName = SLOT_ACTIONS[i]
		if event.is_action_pressed(action_name):
			if _reorder_mode:
				_handle_reorder_slot_key(i)
			else:
				begin_slot_press(i, &"key")
			return
		if event.is_action_released(action_name):
			if not _reorder_mode:
				end_slot_press(i, &"key")
			return


func _process(delta: float) -> void:
	var disabled_now: bool = is_hotbar_disabled()
	if disabled_now != _last_hotbar_disabled:
		_last_hotbar_disabled = disabled_now
		if disabled_now:
			_cancel_hold()
			if _reorder_mode:
				_exit_reorder_mode_silently()
		hotbar_disabled_changed.emit(disabled_now)

	if _player != null and _player.input_blocked and _reorder_mode:
		_exit_reorder_mode_silently()

	var ctx: ItemUseContext = get_use_context()
	for i: int in range(HotbarData.SLOT_COUNT):
		var item: ItemBase = hotbar.get_slot(i)
		if item != null:
			item.tick(delta, ctx)

	_tick_hold_activation(delta, ctx)
	_tick_active_effects(delta)


func toggle_reorder_mode() -> void:
	if is_hotbar_disabled():
		return
	set_reorder_mode(not _reorder_mode)


func set_reorder_mode(enabled: bool) -> void:
	if enabled and is_hotbar_disabled():
		return
	if _reorder_mode == enabled:
		return

	_reorder_mode = enabled
	_cancel_hold()
	_set_swap_source(-1)

	if not DisplayServer.get_name().to_lower().contains("headless"):
		if enabled:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif _player != null and not _player.input_blocked:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	reorder_mode_changed.emit(_reorder_mode)
	if _reorder_mode:
		feedback_emitted.emit(LocalizationManager.t("items.feedback.reorder_start"), false)


func _exit_reorder_mode_silently() -> void:
	if not _reorder_mode:
		return
	_reorder_mode = false
	_set_swap_source(-1)
	reorder_mode_changed.emit(false)


func _handle_reorder_slot_key(slot_index: int) -> void:
	if not hotbar.is_valid_index(slot_index):
		return
	if _swap_source_index == -1:
		_set_swap_source(slot_index)
		feedback_emitted.emit(LocalizationManager.t("items.feedback.reorder_selected", {"slot": slot_index + 1}), false)
		return
	if _swap_source_index == slot_index:
		_set_swap_source(-1)
		feedback_emitted.emit(LocalizationManager.t("items.feedback.reorder_cancelled"), false)
		return

	var from_idx: int = _swap_source_index
	_set_swap_source(-1)
	swap_hotbar_slots(from_idx, slot_index)


func _set_swap_source(slot_index: int) -> void:
	if _swap_source_index != slot_index:
		_swap_source_index = slot_index
		swap_source_changed.emit(_swap_source_index)


func select_or_swap_slot_in_reorder(slot_index: int) -> void:
	if is_hotbar_disabled() or not _reorder_mode:
		return
	_handle_reorder_slot_key(slot_index)


func swap_hotbar_slots(from_index: int, to_index: int) -> bool:
	if is_hotbar_disabled():
		feedback_emitted.emit(LocalizationManager.t("items.feedback.reorder_disabled_piloting"), true)
		return false
	if from_index == to_index:
		return false
	_cancel_hold()
	_set_swap_source(-1)
	var swapped: bool = hotbar.swap_slots(from_index, to_index)
	if swapped:
		feedback_emitted.emit(LocalizationManager.t("items.feedback.reorder_swapped", {
			"from": from_index + 1,
			"to": to_index + 1,
		}), false)
	return swapped


func begin_slot_press(slot_index: int, source: StringName = &"key") -> void:
	if is_hotbar_disabled():
		return
	if not hotbar.is_valid_index(slot_index):
		return

	var item: ItemBase = hotbar.get_slot(slot_index)
	if item == null:
		return

	if item.activation_mode == ItemBase.ActivationMode.CLICK:
		_activate_slot(slot_index)
		return

	var ctx: ItemUseContext = get_use_context()
	var validation: Dictionary = item.validate_requirements(ctx)
	if not bool(validation.get("ok", false)):
		slot_error_flash.emit(slot_index)
		feedback_emitted.emit(str(validation.get("reason", "")), true)
		return

	_cancel_hold()
	_holding_slot_index = slot_index
	_holding_source = source
	_holding_elapsed = 0.0
	_holding_duration = maxf(item.hold_duration_seconds, 0.15)
	hold_progress_changed.emit(slot_index, 0.0)


func end_slot_press(slot_index: int, source: StringName = &"key") -> void:
	if _holding_slot_index != slot_index:
		return
	if source != &"" and _holding_source != source:
		return
	_cancel_hold()


func cancel_hold() -> void:
	_cancel_hold()


func _cancel_hold() -> void:
	if _holding_slot_index == -1:
		return
	var prev_idx: int = _holding_slot_index
	_holding_slot_index = -1
	_holding_source = &""
	_holding_elapsed = 0.0
	_holding_duration = 0.0
	hold_progress_changed.emit(prev_idx, 0.0)


func _tick_hold_activation(delta: float, ctx: ItemUseContext) -> void:
	if _holding_slot_index == -1:
		return
	if is_hotbar_disabled() or _reorder_mode:
		_cancel_hold()
		return

	var item: ItemBase = hotbar.get_slot(_holding_slot_index)
	if item == null:
		_cancel_hold()
		return

	var validation: Dictionary = item.validate_requirements(ctx)
	if not bool(validation.get("ok", false)):
		var failed_slot: int = _holding_slot_index
		_cancel_hold()
		slot_error_flash.emit(failed_slot)
		feedback_emitted.emit(str(validation.get("reason", "")), true)
		return

	_holding_elapsed += delta
	var progress: float = clampf(_holding_elapsed / maxf(_holding_duration, 0.05), 0.0, 1.0)
	hold_progress_changed.emit(_holding_slot_index, progress)

	if _holding_elapsed >= _holding_duration:
		var completed_slot: int = _holding_slot_index
		_cancel_hold()
		_activate_slot(completed_slot)


func _activate_slot(slot_index: int) -> void:
	var item: ItemBase = hotbar.get_slot(slot_index)
	if item == null:
		return
	var ctx: ItemUseContext = get_use_context()
	var result: Dictionary = item.try_activate(ctx)
	var ok: bool = bool(result.get("ok", false))
	var msg: String = str(result.get("message", ""))

	if not ok:
		slot_error_flash.emit(slot_index)
	if msg != "":
		feedback_emitted.emit(msg, not ok)


func _tick_active_effects(delta: float) -> void:
	if delta <= 0.0:
		return

	if _time_since_last_caffeine >= 0.0:
		_time_since_last_caffeine += delta

	var sim_paused: bool = _psicose != null and _psicose.simulation_paused
	if not _calmative_effects.is_empty() and not sim_paused:
		var next_effects: Array[Dictionary] = []
		for eff: Dictionary in _calmative_effects:
			var rem: float = float(eff.get("remaining_points", 0.0))
			var rate: float = float(eff.get("rate_per_sec", 0.0))
			var step_pts: float = minf(rem, rate * delta)
			if _psicose != null and step_pts > 0.0:
				_psicose.add_fear(-step_pts)
			rem -= step_pts
			if rem > 0.001:
				eff["remaining_points"] = rem
				next_effects.append(eff)
		_calmative_effects = next_effects

	if _caffeine_speed_timer > 0.0:
		_caffeine_speed_timer = maxf(_caffeine_speed_timer - delta, 0.0)
		if _caffeine_speed_timer <= 0.0:
			_caffeine_speed_mult = 1.0

	if _caffeine_vision_timer > 0.0:
		_caffeine_vision_timer = maxf(_caffeine_vision_timer - delta, 0.0)
		var active_strength: float = _caffeine_vision_strength if _caffeine_vision_timer > 0.0 else 0.0
		_apply_vision_penalty(active_strength)
		if _caffeine_vision_timer <= 0.0:
			_caffeine_vision_strength = 0.0


func set_flashlight_state(enabled: bool, config: Dictionary = {}) -> void:
	if _flashlight_spot == null or _flashlight_influence == null:
		_setup_flashlight_rig()
	if _flashlight_spot == null or _flashlight_influence == null:
		return

	var r_m: float = float(config.get("range", 15.0))
	var ang_deg: float = float(config.get("angle_deg", 17.0))
	var ang_atten: float = float(config.get("angle_attenuation", 1.65))
	var energy: float = float(config.get("energy", 8.5))
	var col: Color = config.get("color", Color(1.0, 0.95, 0.84, 1.0)) as Color

	_flashlight_spot.spot_range = r_m
	_flashlight_spot.spot_angle = ang_deg
	_flashlight_spot.spot_angle_attenuation = ang_atten
	_flashlight_spot.light_energy = energy
	_flashlight_spot.light_color = col
	_flashlight_spot.visible = enabled

	_flashlight_influence.penetration_depth = r_m
	_flashlight_influence.custom_range_override = r_m
	_flashlight_influence.custom_angle_degrees_override = ang_deg
	_flashlight_influence.enabled = enabled


func apply_calmative_effect(points: float, duration_seconds: float) -> void:
	var pts: float = maxf(points, 0.0)
	var dur: float = maxf(duration_seconds, 0.1)
	_calmative_effects.append({
		"remaining_points": pts,
		"rate_per_sec": pts / dur,
	})


func apply_caffeine_effect(
	speed_multiplier: float,
	speed_duration_seconds: float,
	repeat_window_seconds: float,
	vision_penalty_duration_seconds: float,
	vision_penalty_strength: float
) -> bool:
	_caffeine_speed_mult = maxf(speed_multiplier, 1.0)
	_caffeine_speed_timer = maxf(speed_duration_seconds, 1.0)

	var triggered_penalty: bool = (
		_time_since_last_caffeine >= 0.0
		and _time_since_last_caffeine < maxf(repeat_window_seconds, 0.0)
	)
	_time_since_last_caffeine = 0.0

	if triggered_penalty:
		_caffeine_vision_timer = maxf(vision_penalty_duration_seconds, 1.0)
		_caffeine_vision_strength = clampf(vision_penalty_strength, 0.0, 1.0)
		_apply_vision_penalty(_caffeine_vision_strength)

	return triggered_penalty


func _apply_vision_penalty(strength: float) -> void:
	var clamped: float = clampf(strength, 0.0, 1.0)
	if _weather != null and _weather.water_atmosphere != null:
		_weather.water_atmosphere.set_caffeine_vision_penalty(clamped)
	vision_penalty_changed.emit(clamped)


func _on_player_state_changed(state_name: StringName) -> void:
	if state_name == &"Piloting":
		_cancel_hold()
		_exit_reorder_mode_silently()
		_deactivate_all_continuous_items(LocalizationManager.t("items.feedback.piloting_started"))


func _deactivate_all_continuous_items(reason: String) -> void:
	var ctx: ItemUseContext = get_use_context()
	for i: int in range(HotbarData.SLOT_COUNT):
		var item: ItemBase = hotbar.get_slot(i)
		if item is ContinuousItem and item.is_active:
			item.force_deactivate(ctx, reason)


func _on_continuous_auto_deactivated(reason: String, item: ContinuousItem) -> void:
	var item_name: String = item.get_display_name() if item != null else LocalizationManager.t("items.common.default_item_name")
	if reason != "":
		feedback_emitted.emit(LocalizationManager.t("items.feedback.auto_deactivated_reason", {
			"name": item_name,
			"reason": reason,
		}), false)
	else:
		feedback_emitted.emit(LocalizationManager.t("items.feedback.auto_deactivated", {
			"name": item_name,
		}), false)


func on_player_drowned() -> void:
	_cancel_hold()
	_exit_reorder_mode_silently()
	_deactivate_all_continuous_items(LocalizationManager.t("items.feedback.player_unconscious"))


func on_player_respawned() -> void:
	_caffeine_vision_timer = 0.0
	_caffeine_vision_strength = 0.0
	_apply_vision_penalty(0.0)


func reset_all_cooldowns() -> void:
	for i: int in range(HotbarData.SLOT_COUNT):
		var item: ItemBase = hotbar.get_slot(i)
		if item != null:
			item.reset_cooldown()
	feedback_emitted.emit(LocalizationManager.t("items.feedback.debug_cooldowns_cleared"), false)


func restore_initial_items() -> void:
	_cancel_hold()
	_deactivate_all_continuous_items(LocalizationManager.t("items.feedback.items_restored_reason"))
	_calmative_effects.clear()
	_caffeine_speed_timer = 0.0
	_caffeine_speed_mult = 1.0
	_time_since_last_caffeine = -1.0
	_caffeine_vision_timer = 0.0
	_caffeine_vision_strength = 0.0
	_apply_vision_penalty(0.0)
	if _player != null and _player.tether_cable != null:
		_player.tether_cable.reset_winch_motor()
	_populate_initial_hotbar()
	feedback_emitted.emit(LocalizationManager.t("items.feedback.debug_hotbar_restored"), false)


func get_active_effects_summary() -> Dictionary:
	var calm_pts: float = 0.0
	var calm_time: float = 0.0
	for eff: Dictionary in _calmative_effects:
		var rem: float = float(eff.get("remaining_points", 0.0))
		var rate: float = maxf(float(eff.get("rate_per_sec", 0.01)), 0.01)
		calm_pts += rem
		calm_time = maxf(calm_time, rem / rate)

	return {
		"flashlight_on": _flashlight_spot != null and _flashlight_spot.visible,
		"calmative_remaining_points": calm_pts,
		"calmative_time_left": calm_time,
		"caffeine_speed_left": _caffeine_speed_timer,
		"caffeine_speed_mult": get_move_speed_multiplier(),
		"caffeine_repeat_elapsed": _time_since_last_caffeine,
		"caffeine_vision_penalty_left": _caffeine_vision_timer,
		"caffeine_vision_penalty_strength": _caffeine_vision_strength,
	}


func get_debug_snapshot() -> Dictionary:
	return get_active_effects_summary()
