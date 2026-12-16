class_name HUDController
extends CanvasLayer
## Atualização de status de movimentação, oxigênio, agonia, game over e prompts [E].

const OXYGEN_COLOR_NORMAL: Color = Color(0.42, 0.80, 0.96, 1.0)
const OXYGEN_COLOR_AGONY: Color = Color(0.92, 0.28, 0.22, 1.0)
const DEFAULT_AGONY_THRESHOLD: float = 0.10
const HOTBAR_UI_SCRIPT := preload("res://hud/hotbar/hotbar_ui.gd")

@onready var overlay_root: Control = $OverlayRoot as Control
@onready var agony_vignette: ColorRect = $OverlayRoot/AgonyVignette as ColorRect
@onready var oxygen_bar: ProgressBar = $OverlayRoot/OxygenBarContainer/OxygenBar as ProgressBar
@onready var oxygen_label: Label = $OverlayRoot/OxygenBarContainer/OxygenLabel as Label
@onready var status_label: Label = $OverlayRoot/StatusLabel as Label
@onready var prompt_label: Label = $OverlayRoot/PromptLabel as Label
@onready var game_over_overlay: ColorRect = $OverlayRoot/GameOverOverlay as ColorRect
@onready var game_over_countdown: Label = $OverlayRoot/GameOverOverlay/CenterContainer/VBoxContainer/GameOverCountdown as Label

var _player: Player = null
var _boat: Boat = null
var _objectives: ObjectivesManager = null
var _oxygen_system: OxygenSystem = null
var _oxygen_fill_style: StyleBoxFlat = null
var _pilot_crosshair: ColorRect = null
var _hotbar_ui: HotbarUI = null
var _item_controller: PlayerItemController = null
var _agony_intensity: float = 0.0
var _vision_penalty_intensity: float = 0.0


func _ready() -> void:
	_setup_oxygen_bar_style()
	_setup_pilot_crosshair()
	_setup_hotbar_ui()
	if overlay_root != null:
		_enforce_mouse_filter_ignore(overlay_root)
	if game_over_overlay != null:
		game_over_overlay.visible = false
	_sync_oxygen_ui()


func _setup_pilot_crosshair() -> void:
	if overlay_root == null:
		return
	_pilot_crosshair = ColorRect.new()
	_pilot_crosshair.name = "PilotCrosshair"
	_pilot_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pilot_crosshair.color = Color(0.86, 0.92, 0.96, 0.72)
	_pilot_crosshair.anchor_left = 0.5
	_pilot_crosshair.anchor_top = 0.5
	_pilot_crosshair.anchor_right = 0.5
	_pilot_crosshair.anchor_bottom = 0.5
	_pilot_crosshair.offset_left = -2.0
	_pilot_crosshair.offset_top = -2.0
	_pilot_crosshair.offset_right = 2.0
	_pilot_crosshair.offset_bottom = 2.0
	_pilot_crosshair.visible = false
	overlay_root.add_child(_pilot_crosshair)


func _setup_hotbar_ui() -> void:
	if overlay_root == null:
		return
	_hotbar_ui = HOTBAR_UI_SCRIPT.new() as HotbarUI
	_hotbar_ui.name = "HotbarUI"
	_hotbar_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hotbar_ui.anchor_left = 0.5
	_hotbar_ui.anchor_top = 1.0
	_hotbar_ui.anchor_right = 0.5
	_hotbar_ui.anchor_bottom = 1.0
	_hotbar_ui.offset_left = -280.0
	_hotbar_ui.offset_top = -172.0
	_hotbar_ui.offset_right = 280.0
	_hotbar_ui.offset_bottom = -8.0
	_hotbar_ui.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hotbar_ui.grow_vertical = Control.GROW_DIRECTION_BEGIN
	overlay_root.add_child(_hotbar_ui)
	if game_over_overlay != null:
		overlay_root.move_child(_hotbar_ui, game_over_overlay.get_index())


func _setup_oxygen_bar_style() -> void:
	if oxygen_bar == null:
		return
	var existing: StyleBox = oxygen_bar.get_theme_stylebox(&"fill")
	if existing is StyleBoxFlat:
		_oxygen_fill_style = existing.duplicate() as StyleBoxFlat
	else:
		_oxygen_fill_style = StyleBoxFlat.new()
	_oxygen_fill_style.bg_color = OXYGEN_COLOR_NORMAL
	oxygen_bar.add_theme_stylebox_override(&"fill", _oxygen_fill_style)


func _enforce_mouse_filter_ignore(root: Control) -> void:
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in root.get_children():
		if child is Control:
			_enforce_mouse_filter_ignore(child as Control)


func bind_systems(
	target_player: Player,
	target_boat: Boat,
	target_objectives: ObjectivesManager = null
) -> void:
	_disconnect_oxygen_signals()
	_disconnect_item_signals()
	_player = target_player
	_boat = target_boat
	_objectives = target_objectives
	_oxygen_system = _player.oxygen_system if _player != null else null
	_item_controller = _player.item_controller if _player != null else null

	if _oxygen_system != null:
		if not _oxygen_system.oxygen_changed.is_connected(_on_oxygen_changed):
			_oxygen_system.oxygen_changed.connect(_on_oxygen_changed)
		if not _oxygen_system.agony_changed.is_connected(_on_agony_changed):
			_oxygen_system.agony_changed.connect(_on_agony_changed)
		if not _oxygen_system.drowned.is_connected(_on_drowned):
			_oxygen_system.drowned.connect(_on_drowned)
		if not _oxygen_system.respawn_completed.is_connected(_on_respawn_completed):
			_oxygen_system.respawn_completed.connect(_on_respawn_completed)

	if _item_controller != null:
		if not _item_controller.vision_penalty_changed.is_connected(_on_vision_penalty_changed):
			_item_controller.vision_penalty_changed.connect(_on_vision_penalty_changed)
	if _hotbar_ui != null:
		_hotbar_ui.bind_item_controller(_item_controller)

	_sync_oxygen_ui()


func _disconnect_item_signals() -> void:
	if _item_controller == null:
		return
	if _item_controller.vision_penalty_changed.is_connected(_on_vision_penalty_changed):
		_item_controller.vision_penalty_changed.disconnect(_on_vision_penalty_changed)


func _disconnect_oxygen_signals() -> void:
	if _oxygen_system == null:
		return
	if _oxygen_system.oxygen_changed.is_connected(_on_oxygen_changed):
		_oxygen_system.oxygen_changed.disconnect(_on_oxygen_changed)
	if _oxygen_system.agony_changed.is_connected(_on_agony_changed):
		_oxygen_system.agony_changed.disconnect(_on_agony_changed)
	if _oxygen_system.drowned.is_connected(_on_drowned):
		_oxygen_system.drowned.disconnect(_on_drowned)
	if _oxygen_system.respawn_completed.is_connected(_on_respawn_completed):
		_oxygen_system.respawn_completed.disconnect(_on_respawn_completed)


func _sync_oxygen_ui() -> void:
	if _oxygen_system == null:
		return
	_on_oxygen_changed(
		_oxygen_system.current_oxygen,
		_oxygen_system.max_oxygen,
		_oxygen_system.get_oxygen_ratio()
	)
	_on_agony_changed(_oxygen_system.get_agony_intensity())
	if _oxygen_system.is_dead:
		_on_drowned()
	elif game_over_overlay != null:
		game_over_overlay.visible = false


func _process(_delta: float) -> void:
	if _oxygen_system != null and _oxygen_system.is_dead:
		if game_over_overlay != null:
			game_over_overlay.visible = true
		if game_over_countdown != null:
			game_over_countdown.text = "Retornando ao barco em %.1fs..." % maxf(_oxygen_system.get_respawn_time_left(), 0.0)

	if _player == null or _player.state_machine == null:
		return

	var sm: PlayerStateMachine = _player.state_machine
	var state_name: String = str(sm.current_state.name) if sm.current_state != null else "None"
	var autopilot_text: String = "ON" if (_boat != null and _boat.autopilot_enabled) else "OFF"
	var tether_text: String = _format_tether_status(sm)

	if status_label != null:
		var speed_text: String = ""
		if state_name == "Piloting" and _boat != null:
			speed_text = " | %.1f km/h" % _boat.get_forward_speed_kmh()
		var depth_text: String = ""
		if _player.ocean != null and _player.ocean.has_method(&"get_seabed_info_at"):
			var info: Dictionary = _player.ocean.get_seabed_info_at(_player.global_position.x, _player.global_position.z)
			if not info.is_empty():
				depth_text = " | Fundo: %.1fm (%s)" % [float(info.get("depth", 0.0)), str(info.get("biome_name", ""))]
		var rescue_text: String = ""
		if _objectives != null and _objectives.get_total_target_count() > 0:
			rescue_text = " | Resgates: %d/%d" % [_objectives.get_rescued_count(), _objectives.get_total_target_count()]
		status_label.text = "Estado: %s%s | Cabo: %s | Piloto Auto: %s%s%s" % [
			state_name,
			speed_text,
			tether_text,
			autopilot_text,
			depth_text,
			rescue_text,
		]

	var aimed_btn: StringName = _update_pilot_crosshair(sm)
	if prompt_label != null:
		prompt_label.text = "" if (_oxygen_system != null and _oxygen_system.is_dead) else _resolve_prompt(sm, aimed_btn)


func _update_pilot_crosshair(sm: PlayerStateMachine) -> StringName:
	var dead: bool = _oxygen_system != null and _oxygen_system.is_dead
	var show_crosshair: bool = (
		not dead
		and sm.get_main_state() == PlayerStateMachine.MainState.PILOTING
		and sm.last_pilot_camera_mode == PlayerStateMachine.PilotCameraMode.CABIN_FP
	)
	if _pilot_crosshair != null:
		_pilot_crosshair.visible = show_crosshair
	if not show_crosshair or _boat == null or _player == null or _player.camera_rig == null:
		return &""

	var aimed_btn: StringName = _boat.get_aimed_panel_button(_player.camera_rig.camera)
	if _pilot_crosshair != null:
		_pilot_crosshair.color = (
			Color(1.0, 0.94, 0.65, 0.95)
			if aimed_btn != &""
			else Color(0.86, 0.92, 0.96, 0.68)
		)
	return aimed_btn


func _format_tether_status(sm: PlayerStateMachine) -> String:
	if _player != null and _player.tether_cable != null:
		if _player.tether_cable.is_winching_heavy_target():
			var target: RescueTarget = _player.tether_cable.get_attached_heavy_target()
			var t_name: String = target.display_name if target != null else "Objeto"
			return "Içando %s (%.1fm)" % [t_name, _player.tether_cable.get_heavy_target_distance()]
		if _player.tether_cable.is_attached_to_heavy_target():
			var target: RescueTarget = _player.tether_cable.get_attached_heavy_target()
			var t_name: String = target.display_name if target != null else "Objeto"
			var stretch: float = _player.tether_cable.get_stretch_ratio()
			return "Preso em %s (%d%%)" % [t_name, roundi(clampf(stretch, 0.0, 1.0) * 100.0)]
	if sm.is_linked:
		if _player != null and _player.tether_cable != null and _player.tether_cable.has_method(&"get_stretch_ratio"):
			var stretch: float = float(_player.tether_cable.call(&"get_stretch_ratio"))
			return "Vinculado (%d%%)" % roundi(clampf(stretch, 0.0, 1.0) * 100.0)
		return "Vinculado"
	if sm.has_tether_attached:
		return "Amarrado"
	return "Não"


func _on_oxygen_changed(current: float, max_value: float, ratio: float) -> void:
	if oxygen_bar != null:
		oxygen_bar.max_value = maxf(max_value, 0.001)
		oxygen_bar.value = current
	if oxygen_label != null:
		oxygen_label.text = "Oxigênio: %d%%" % roundi(clampf(ratio, 0.0, 1.0) * 100.0)

	var threshold: float = _oxygen_system.agony_threshold_ratio if _oxygen_system != null else DEFAULT_AGONY_THRESHOLD
	var in_agony: bool = ratio < threshold
	if _oxygen_fill_style != null:
		_oxygen_fill_style.bg_color = OXYGEN_COLOR_AGONY if in_agony else OXYGEN_COLOR_NORMAL


func _on_agony_changed(intensity: float) -> void:
	_agony_intensity = clampf(intensity, 0.0, 1.0)
	_apply_vignette_intensity()


func _on_vision_penalty_changed(intensity: float) -> void:
	_vision_penalty_intensity = clampf(intensity, 0.0, 1.0)
	_apply_vignette_intensity()


func _apply_vignette_intensity() -> void:
	if agony_vignette == null:
		return
	var combined: float = maxf(_agony_intensity, _vision_penalty_intensity * 0.58)
	var mat: ShaderMaterial = agony_vignette.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter(&"intensity", clampf(combined, 0.0, 1.0))


func _on_drowned() -> void:
	if game_over_overlay != null:
		game_over_overlay.visible = true
	if game_over_countdown != null and _oxygen_system != null:
		game_over_countdown.text = "Retornando ao barco em %.1fs..." % maxf(_oxygen_system.get_respawn_time_left(), 0.0)


func _on_respawn_completed() -> void:
	if game_over_overlay != null:
		game_over_overlay.visible = false


func _resolve_prompt(sm: PlayerStateMachine, aimed_btn: StringName = &"") -> String:
	var main_state: PlayerStateMachine.MainState = sm.get_main_state()
	if main_state == PlayerStateMachine.MainState.PILOTING:
		if aimed_btn == &"botao_farol":
			var farol_verb: String = "Desligar" if (_boat != null and _boat.is_headlight_enabled()) else "Ligar"
			return "[Clique] %s Farol" % farol_verb
		if aimed_btn == &"botao_sirene":
			var sirene_verb: String = "Desligar" if (_boat != null and _boat.is_siren_enabled()) else "Ligar"
			return "[Clique] %s Sirene" % sirene_verb
		return "[%s] Sair | [%s] Câmera | [%s] Piloto Auto | [%s] Farol | [%s] Sirene" % [
			_get_action_key_label(&"interact", "E"),
			_get_action_key_label(&"toggle_camera", "Tab"),
			_get_action_key_label(&"toggle_autopilot", "T"),
			_get_action_key_label(&"toggle_headlight", "1"),
			_get_action_key_label(&"toggle_siren", "2"),
		]

	var nearby: StringName = _player.get_nearby_interaction_group()
	match nearby:
		&"boat_control_panel":
			return "[%s] Pilotar Barco" % _get_action_key_label(&"interact", "E")
		&"boat_tether_winch":
			var key_lbl: String = _get_action_key_label(&"interact", "E")
			if _player != null and _player.tether_cable != null and _player.tether_cable.is_attached_to_heavy_target():
				var target: RescueTarget = _player.tether_cable.get_attached_heavy_target()
				var target_name: String = target.display_name if target != null else "Objeto Pesado"
				if _player.tether_cable.is_winching_heavy_target():
					return "Içando %s... (%.1fm)" % [target_name, _player.tether_cable.get_heavy_target_distance()]
				return "[%s] Ativar Guincho (Içar %s)" % [key_lbl, target_name]
			return "[%s] Soltar Cabo" % key_lbl if sm.has_tether_attached else "[%s] Amarrar Cabo" % key_lbl
		&"boat_ladder":
			if main_state == PlayerStateMachine.MainState.SWIMMING:
				return "[%s] Subir Escada" % _get_action_key_label(&"interact", "E")
		&"heavy_rescue_target":
			var key_lbl: String = _get_action_key_label(&"interact", "E")
			var target: RescueTarget = _player.get_nearby_heavy_rescue_target(true)
			if target != null:
				if sm.is_linked and target.can_attach_tether():
					return "[%s] Prender Cabo em %s" % [key_lbl, target.display_name]
				if target.is_tethered():
					return "Cabo preso em %s — volte ao barco para ativar o guincho" % target.display_name
				if _player.tether_cable != null and _player.tether_cable.is_attached_to_heavy_target():
					return "Cabo já preso em outro objeto — recolha no barco"
				return "Amarre-se ao cabo no barco para resgatar %s" % target.display_name
	return ""


func _get_action_key_label(action_name: StringName, fallback: String) -> String:
	if not InputMap.has_action(action_name):
		return fallback
	for ev: InputEvent in InputMap.action_get_events(action_name):
		if ev is InputEventKey:
			var kev: InputEventKey = ev as InputEventKey
			var code: Key = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
			if code != KEY_NONE:
				return OS.get_keycode_string(code)
	return fallback
