class_name HUDController
extends CanvasLayer
## Atualização de status de movimentação, oxigênio, agonia, game over e prompts [E].

const OXYGEN_COLOR_NORMAL: Color = Color(0.36, 0.56, 0.64, 0.95)
const OXYGEN_COLOR_AGONY: Color = Color(0.84, 0.30, 0.25, 1.0)
const OXYGEN_LABEL_NORMAL: Color = Color(0.76, 0.82, 0.86, 0.92)
const OXYGEN_LABEL_AGONY: Color = Color(0.95, 0.72, 0.68, 1.0)
const OXYGEN_OPACITY_FULL: float = 0.68
const OXYGEN_OPACITY_DRAINING: float = 0.88
const OXYGEN_OPACITY_AGONY: float = 1.0
const DEFAULT_AGONY_THRESHOLD: float = 0.10
const HOTBAR_UI_SCRIPT := preload("res://hud/hotbar/hotbar_ui.gd")
const DREDGE_MINIGAME_UI_SCRIPT := preload("res://hud/dredge_minigame_ui.gd")
const SHOP_UI_SCENE := preload("res://hud/shop_ui.tscn")
const MISSION_BOARD_UI_SCENE := preload("res://hud/mission_board_ui.tscn")

@onready var overlay_root: Control = $OverlayRoot as Control
@onready var agony_vignette: ColorRect = $OverlayRoot/AgonyVignette as ColorRect
@onready var oxygen_bar_container: VBoxContainer = $OverlayRoot/OxygenBarContainer as VBoxContainer
@onready var oxygen_bar: ProgressBar = $OverlayRoot/OxygenBarContainer/OxygenBar as ProgressBar
@onready var oxygen_label: Label = $OverlayRoot/OxygenBarContainer/OxygenLabel as Label
@onready var status_label: Label = $OverlayRoot/StatusLabel as Label
@onready var prompt_label: Label = $OverlayRoot/PromptLabel as Label
@onready var game_over_overlay: ColorRect = $OverlayRoot/GameOverOverlay as ColorRect
@onready var game_over_title: Label = $OverlayRoot/GameOverOverlay/CenterContainer/VBoxContainer/GameOverTitle as Label
@onready var game_over_countdown: Label = $OverlayRoot/GameOverOverlay/CenterContainer/VBoxContainer/GameOverCountdown as Label

var _player: Player = null
var _boat: Boat = null
var _objectives: ObjectivesManager = null
var _economy: EconomyManager = null
var _map: MapController = null
var _psicose: PsicoseManager = null
var _tension_audio: TensionAudioController = null
var _oxygen_system: OxygenSystem = null
var _oxygen_fill_style: StyleBoxFlat = null
var _pilot_crosshair: ColorRect = null
var _hotbar_ui: HotbarUI = null
var _dredge_minigame_ui: DredgeMinigameUI = null
var _shop_ui: ShopUI = null
var _mission_board_ui: MissionBoardUI = null
var _audio_cue_label: Label = null
var _audio_cue_timer: float = 0.0
var _winch_motor: WinchMotorController = null
var _winch_crank: WinchCrankController = null
var _piloting_instruments_overlay: HBoxContainer = null
var _speed_panel_rect: TextureRect = null
var _depth_panel_rect: TextureRect = null
var _item_controller: PlayerItemController = null
var _agony_intensity: float = 0.0
var _vision_penalty_intensity: float = 0.0


func _ready() -> void:
	_setup_oxygen_bar_style()
	_setup_pilot_crosshair()
	_setup_hotbar_ui()
	_setup_dredge_minigame_ui()
	_setup_hub_modals()
	_setup_piloting_instruments_ui()
	_setup_audio_cue_label()
	if status_label != null:
		status_label.add_theme_color_override(&"font_color", Color(0.76, 0.82, 0.86, 1.0))
		status_label.modulate = Color(1.0, 1.0, 1.0, 0.76)
	if prompt_label != null:
		prompt_label.add_theme_color_override(&"font_color", Color(0.84, 0.88, 0.91, 1.0))
		prompt_label.modulate = Color(1.0, 1.0, 1.0, 0.86)
	if overlay_root != null:
		_enforce_mouse_filter_ignore(overlay_root)
	if game_over_overlay != null:
		game_over_overlay.visible = false
	LocalizationManager.connect_language_changed(_on_language_changed)
	_apply_localized_texts()


func _exit_tree() -> void:
	LocalizationManager.disconnect_language_changed(_on_language_changed)


func _on_language_changed(_lang_code: String) -> void:
	_apply_localized_texts()


func _apply_localized_texts() -> void:
	if game_over_title != null:
		game_over_title.text = LocalizationManager.t("hud.game_over.title")
	_sync_oxygen_ui()


func _setup_pilot_crosshair() -> void:
	if overlay_root == null:
		return
	_pilot_crosshair = ColorRect.new()
	_pilot_crosshair.name = "PilotCrosshair"
	_pilot_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pilot_crosshair.color = Color(0.74, 0.80, 0.84, 0.56)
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


func _setup_dredge_minigame_ui() -> void:
	if overlay_root == null:
		return
	_dredge_minigame_ui = DREDGE_MINIGAME_UI_SCRIPT.new() as DredgeMinigameUI
	_dredge_minigame_ui.name = "DredgeMinigameUI"
	_dredge_minigame_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.add_child(_dredge_minigame_ui)
	if game_over_overlay != null:
		overlay_root.move_child(_dredge_minigame_ui, game_over_overlay.get_index())


func get_dredge_minigame_ui() -> DredgeMinigameUI:
	return _dredge_minigame_ui


func _setup_hub_modals() -> void:
	if overlay_root == null:
		return
	_shop_ui = SHOP_UI_SCENE.instantiate() as ShopUI
	if _shop_ui != null:
		_shop_ui.name = "ShopUI"
		overlay_root.add_child(_shop_ui)
		if game_over_overlay != null:
			overlay_root.move_child(_shop_ui, game_over_overlay.get_index())

	_mission_board_ui = MISSION_BOARD_UI_SCENE.instantiate() as MissionBoardUI
	if _mission_board_ui != null:
		_mission_board_ui.name = "MissionBoardUI"
		overlay_root.add_child(_mission_board_ui)
		if game_over_overlay != null:
			overlay_root.move_child(_mission_board_ui, game_over_overlay.get_index())


func get_shop_ui() -> ShopUI:
	return _shop_ui


func get_mission_board_ui() -> MissionBoardUI:
	return _mission_board_ui


func get_active_modal_name() -> String:
	if _shop_ui != null and _shop_ui.is_open():
		return "shop"
	if _mission_board_ui != null and _mission_board_ui.is_open():
		return "mission_board"
	return "none"


func close_active_modals(reason: StringName = &"forced", restore_player_input: bool = true) -> void:
	if _shop_ui != null and _shop_ui.is_open():
		_shop_ui.close_modal(reason, restore_player_input)
	if _mission_board_ui != null and _mission_board_ui.is_open():
		_mission_board_ui.close_modal(reason, restore_player_input)


func consume_escape_if_active() -> bool:
	if _shop_ui != null and _shop_ui.is_open():
		_shop_ui.close_modal(&"escape", true)
		return true
	if _mission_board_ui != null and _mission_board_ui.is_open():
		_mission_board_ui.close_modal(&"escape", true)
		return true
	if _winch_crank != null and is_instance_valid(_winch_crank) and _winch_crank.is_active():
		_winch_crank.cancel_crank(&"escape")
		return true
	return false


func cancel_active_minigame(reason: StringName = &"menu") -> void:
	if _winch_crank != null and is_instance_valid(_winch_crank) and _winch_crank.is_active():
		_winch_crank.cancel_crank(reason)


func _setup_piloting_instruments_ui() -> void:
	if overlay_root == null:
		return
	_piloting_instruments_overlay = HBoxContainer.new()
	_piloting_instruments_overlay.name = "PilotingInstrumentsOverlay"
	_piloting_instruments_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_piloting_instruments_overlay.add_theme_constant_override("separation", 10)
	_piloting_instruments_overlay.anchor_left = 1.0
	_piloting_instruments_overlay.anchor_top = 1.0
	_piloting_instruments_overlay.anchor_right = 1.0
	_piloting_instruments_overlay.anchor_bottom = 1.0
	_piloting_instruments_overlay.offset_left = -318.0
	_piloting_instruments_overlay.offset_top = -168.0
	_piloting_instruments_overlay.offset_right = -16.0
	_piloting_instruments_overlay.offset_bottom = -16.0
	_piloting_instruments_overlay.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_piloting_instruments_overlay.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_piloting_instruments_overlay.visible = false

	_speed_panel_rect = _create_instrument_bezel(_piloting_instruments_overlay, "SpeedPanelRect")
	_depth_panel_rect = _create_instrument_bezel(_piloting_instruments_overlay, "DepthPanelRect")

	overlay_root.add_child(_piloting_instruments_overlay)
	if game_over_overlay != null:
		overlay_root.move_child(_piloting_instruments_overlay, game_over_overlay.get_index())


func _create_instrument_bezel(parent: Control, rect_name: String) -> TextureRect:
	var bezel := PanelContainer.new()
	bezel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.068, 0.084, 0.96)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.border_color = Color(0.24, 0.28, 0.32, 0.95)
	style.corner_radius_top_left = 5
	style.corner_radius_top_right = 5
	style.corner_radius_bottom_right = 5
	style.corner_radius_bottom_left = 5
	style.content_margin_left = 4.0
	style.content_margin_top = 4.0
	style.content_margin_right = 4.0
	style.content_margin_bottom = 4.0
	bezel.add_theme_stylebox_override(&"panel", style)
	parent.add_child(bezel)

	var tex_rect := TextureRect.new()
	tex_rect.name = rect_name
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex_rect.custom_minimum_size = Vector2(136.0, 136.0)
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bezel.add_child(tex_rect)
	return tex_rect


func _sync_piloting_instruments_textures() -> void:
	if _boat == null or not _boat.has_method(&"get_panel_instruments"):
		return
	var instruments: BoatPanelInstruments = _boat.get_panel_instruments()
	if instruments == null:
		return
	if _speed_panel_rect != null:
		var speed_tex: Texture2D = instruments.get_speed_texture()
		if _speed_panel_rect.texture != speed_tex:
			_speed_panel_rect.texture = speed_tex
	if _depth_panel_rect != null:
		var depth_tex: Texture2D = instruments.get_depth_texture()
		if _depth_panel_rect.texture != depth_tex:
			_depth_panel_rect.texture = depth_tex


func get_piloting_instruments_overlay() -> Control:
	return _piloting_instruments_overlay


func get_hotbar_ui() -> HotbarUI:
	return _hotbar_ui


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
	if oxygen_label != null:
		oxygen_label.add_theme_color_override(&"font_color", OXYGEN_LABEL_NORMAL)
	if oxygen_bar_container != null:
		oxygen_bar_container.modulate = Color(1.0, 1.0, 1.0, OXYGEN_OPACITY_FULL)


func _enforce_mouse_filter_ignore(root: Control) -> void:
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in root.get_children():
		if child is Control:
			_enforce_mouse_filter_ignore(child as Control)


func _setup_audio_cue_label() -> void:
	if overlay_root == null:
		return
	_audio_cue_label = Label.new()
	_audio_cue_label.name = "AudioCueLabel"
	_audio_cue_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_audio_cue_label.anchor_left = 0.5
	_audio_cue_label.anchor_top = 1.0
	_audio_cue_label.anchor_right = 0.5
	_audio_cue_label.anchor_bottom = 1.0
	_audio_cue_label.offset_left = -280.0
	_audio_cue_label.offset_top = -232.0
	_audio_cue_label.offset_right = 280.0
	_audio_cue_label.offset_bottom = -202.0
	_audio_cue_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_audio_cue_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_audio_cue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_audio_cue_label.add_theme_font_size_override(&"font_size", 14)
	_audio_cue_label.add_theme_color_override(&"font_color", Color(0.76, 0.84, 0.88, 0.90))
	_audio_cue_label.visible = false
	overlay_root.add_child(_audio_cue_label)
	if game_over_overlay != null:
		overlay_root.move_child(_audio_cue_label, game_over_overlay.get_index())


func show_audio_cue(cue_key: String, duration_sec: float = 3.6) -> void:
	if _audio_cue_label == null:
		return
	var text_val: String = LocalizationManager.t(cue_key, {}, cue_key)
	_audio_cue_label.text = text_val
	_audio_cue_label.modulate = Color(1.0, 1.0, 1.0, 0.88)
	_audio_cue_label.visible = not text_val.is_empty()
	_audio_cue_timer = maxf(duration_sec, 0.8)


func get_audio_cue_label() -> Label:
	return _audio_cue_label


func bind_systems(
	target_player: Player,
	target_boat: Boat,
	target_objectives: ObjectivesManager = null,
	target_economy: EconomyManager = null,
	target_map: MapController = null,
	target_psicose: PsicoseManager = null
) -> void:
	_disconnect_oxygen_signals()
	_disconnect_item_signals()
	_disconnect_winch_signals()
	_disconnect_player_modal_signals()
	_disconnect_audio_cue_signals()
	_player = target_player
	_boat = target_boat
	_objectives = target_objectives
	_economy = target_economy
	_map = target_map
	_psicose = target_psicose
	if _psicose != null and _psicose.has_method(&"get_tension_audio_controller"):
		_tension_audio = _psicose.get_tension_audio_controller()
		if _tension_audio != null and not _tension_audio.critical_audio_cue.is_connected(_on_critical_audio_cue):
			_tension_audio.critical_audio_cue.connect(_on_critical_audio_cue)
	_oxygen_system = _player.oxygen_system if _player != null else null
	_item_controller = _player.item_controller if _player != null else null
	if _player != null:
		if not _player.vendor_interact_requested.is_connected(_on_vendor_interact_requested):
			_player.vendor_interact_requested.connect(_on_vendor_interact_requested)
		if not _player.mission_board_interact_requested.is_connected(_on_mission_board_interact_requested):
			_player.mission_board_interact_requested.connect(_on_mission_board_interact_requested)
		if _player.state_machine != null and not _player.state_machine.state_changed.is_connected(_on_player_state_changed):
			_player.state_machine.state_changed.connect(_on_player_state_changed)
	if _shop_ui != null:
		_shop_ui.bind_systems(_player, _boat, _economy)
	if _mission_board_ui != null:
		_mission_board_ui.bind_systems(_player, _objectives)
	if _boat != null and _boat.has_method(&"get_tether_reel"):
		var reel: TetherReel = _boat.get_tether_reel()
		if reel != null:
			_winch_motor = reel.get_motor_controller()
			_winch_crank = reel.get_crank_controller()

	if _winch_motor != null and not _winch_motor.feedback_requested.is_connected(_on_winch_feedback_requested):
		_winch_motor.feedback_requested.connect(_on_winch_feedback_requested)
	if _winch_crank != null and not _winch_crank.feedback_requested.is_connected(_on_winch_feedback_requested):
		_winch_crank.feedback_requested.connect(_on_winch_feedback_requested)
	if _dredge_minigame_ui != null:
		_dredge_minigame_ui.bind_crank_controller(_winch_crank)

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
	_sync_piloting_instruments_textures()

	_sync_oxygen_ui()


func _disconnect_item_signals() -> void:
	if _item_controller == null:
		return
	if _item_controller.vision_penalty_changed.is_connected(_on_vision_penalty_changed):
		_item_controller.vision_penalty_changed.disconnect(_on_vision_penalty_changed)


func _disconnect_winch_signals() -> void:
	if _winch_motor != null and is_instance_valid(_winch_motor):
		if _winch_motor.feedback_requested.is_connected(_on_winch_feedback_requested):
			_winch_motor.feedback_requested.disconnect(_on_winch_feedback_requested)
	if _winch_crank != null and is_instance_valid(_winch_crank):
		if _winch_crank.feedback_requested.is_connected(_on_winch_feedback_requested):
			_winch_crank.feedback_requested.disconnect(_on_winch_feedback_requested)
	_winch_motor = null
	_winch_crank = null


func _on_winch_feedback_requested(message: String, is_error: bool) -> void:
	if _item_controller != null and is_instance_valid(_item_controller):
		_item_controller.emit_feedback(message, is_error)


func _disconnect_player_modal_signals() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if _player.vendor_interact_requested.is_connected(_on_vendor_interact_requested):
		_player.vendor_interact_requested.disconnect(_on_vendor_interact_requested)
	if _player.mission_board_interact_requested.is_connected(_on_mission_board_interact_requested):
		_player.mission_board_interact_requested.disconnect(_on_mission_board_interact_requested)
	if _player.state_machine != null and _player.state_machine.state_changed.is_connected(_on_player_state_changed):
		_player.state_machine.state_changed.disconnect(_on_player_state_changed)


func _on_vendor_interact_requested() -> void:
	if _oxygen_system != null and _oxygen_system.is_dead:
		return
	if get_active_modal_name() != "none":
		return
	if _shop_ui != null:
		_shop_ui.open_modal()


func _on_mission_board_interact_requested() -> void:
	if _oxygen_system != null and _oxygen_system.is_dead:
		return
	if get_active_modal_name() != "none":
		return
	if _mission_board_ui != null:
		_mission_board_ui.open_modal()


func _on_player_state_changed(state_name: StringName) -> void:
	if state_name != &"Walking":
		close_active_modals(&"state_changed", true)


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


func _process(delta: float) -> void:
	if _audio_cue_timer > 0.0:
		_audio_cue_timer = maxf(_audio_cue_timer - delta, 0.0)
		if _audio_cue_label != null:
			if _audio_cue_timer <= 0.0:
				_audio_cue_label.visible = false
				_audio_cue_label.text = ""
			elif _audio_cue_timer < 0.75:
				_audio_cue_label.modulate = Color(1.0, 1.0, 1.0, clampf(_audio_cue_timer / 0.75, 0.0, 1.0) * 0.88)

	var dead: bool = _oxygen_system != null and _oxygen_system.is_dead
	if dead:
		if game_over_overlay != null:
			game_over_overlay.visible = true
		if game_over_countdown != null:
			game_over_countdown.text = LocalizationManager.t("hud.game_over.countdown", {
				"seconds": "%.1f" % maxf(_oxygen_system.get_respawn_time_left(), 0.0),
			})

	if _player == null or _player.state_machine == null:
		return

	var sm: PlayerStateMachine = _player.state_machine
	var is_piloting: bool = not dead and sm.get_main_state() == PlayerStateMachine.MainState.PILOTING

	if status_label != null:
		if not is_piloting:
			status_label.text = ""
			status_label.visible = false
		else:
			var parts: Array[String] = []
			if _boat != null and _boat.autopilot_enabled:
				parts.append(LocalizationManager.t("hud.piloting_autopilot", {
					"autopilot": LocalizationManager.t("common.on"),
				}))
			if _objectives != null and _objectives.get_total_target_count() > 0:
				parts.append(LocalizationManager.t("hud.piloting_rescues", {
					"rescued": _objectives.get_rescued_count(),
					"total": _objectives.get_total_target_count(),
				}))
			var cable_cut: bool = _winch_crank != null and is_instance_valid(_winch_crank) and _winch_crank.is_cable_cut()
			if not cable_cut and _objectives != null and _objectives.active_mission != null and not _objectives.active_area_hint.is_empty():
				parts.append(LocalizationManager.t("hud.piloting_mission_hint", {
					"hint": _objectives.active_area_hint,
				}))
			var combined: String = " | ".join(parts)
			status_label.text = combined
			status_label.visible = not combined.is_empty()

	if _piloting_instruments_overlay != null:
		var show_tp_instruments: bool = (
			is_piloting
			and sm.last_pilot_camera_mode == PlayerStateMachine.PilotCameraMode.EXTERNAL_TP
		)
		_piloting_instruments_overlay.visible = show_tp_instruments
		if show_tp_instruments:
			_sync_piloting_instruments_textures()

	var aimed_btn: StringName = _update_pilot_crosshair(sm)
	if prompt_label != null:
		prompt_label.text = "" if dead else _resolve_prompt(sm, aimed_btn)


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
			Color(0.86, 0.82, 0.66, 0.92)
			if aimed_btn != &""
			else Color(0.74, 0.80, 0.84, 0.56)
		)
	return aimed_btn


func _disconnect_audio_cue_signals() -> void:
	if _tension_audio != null and is_instance_valid(_tension_audio):
		if _tension_audio.critical_audio_cue.is_connected(_on_critical_audio_cue):
			_tension_audio.critical_audio_cue.disconnect(_on_critical_audio_cue)
	_tension_audio = null


func _on_critical_audio_cue(cue_key: String, _world_pos: Vector3, _is_positional: bool) -> void:
	show_audio_cue(cue_key, 3.6)


func _on_oxygen_changed(current: float, max_value: float, ratio: float) -> void:
	if oxygen_bar != null:
		oxygen_bar.max_value = maxf(max_value, 0.001)
		oxygen_bar.value = current
	if oxygen_label != null:
		oxygen_label.text = LocalizationManager.t("hud.oxygen_label", {
			"pct": roundi(clampf(ratio, 0.0, 1.0) * 100.0),
		})

	var threshold: float = _oxygen_system.agony_threshold_ratio if _oxygen_system != null else DEFAULT_AGONY_THRESHOLD
	var in_agony: bool = ratio < threshold
	if _oxygen_fill_style != null:
		_oxygen_fill_style.bg_color = OXYGEN_COLOR_AGONY if in_agony else OXYGEN_COLOR_NORMAL
	if oxygen_label != null:
		oxygen_label.add_theme_color_override(&"font_color", OXYGEN_LABEL_AGONY if in_agony else OXYGEN_LABEL_NORMAL)
	if oxygen_bar_container != null:
		var target_alpha: float = OXYGEN_OPACITY_AGONY if in_agony else (OXYGEN_OPACITY_DRAINING if ratio < 0.995 else OXYGEN_OPACITY_FULL)
		oxygen_bar_container.modulate = Color(1.0, 1.0, 1.0, target_alpha)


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
	close_active_modals(&"drowned", true)
	if game_over_overlay != null:
		game_over_overlay.visible = true
	if game_over_title != null:
		game_over_title.text = LocalizationManager.t("hud.game_over.title")
	if game_over_countdown != null and _oxygen_system != null:
		game_over_countdown.text = LocalizationManager.t("hud.game_over.countdown", {
			"seconds": "%.1f" % maxf(_oxygen_system.get_respawn_time_left(), 0.0),
		})


func _on_respawn_completed() -> void:
	close_active_modals(&"respawn", true)
	if game_over_overlay != null:
		game_over_overlay.visible = false


func _resolve_prompt(sm: PlayerStateMachine, aimed_btn: StringName = &"") -> String:
	var main_state: PlayerStateMachine.MainState = sm.get_main_state()
	if main_state == PlayerStateMachine.MainState.PILOTING:
		if aimed_btn == &"botao_farol":
			var key: String = "hud.prompts.headlight_off" if (_boat != null and _boat.is_headlight_enabled()) else "hud.prompts.headlight_on"
			return LocalizationManager.t(key)
		if aimed_btn == &"botao_sirene":
			var key: String = "hud.prompts.siren_off" if (_boat != null and _boat.is_siren_enabled()) else "hud.prompts.siren_on"
			return LocalizationManager.t(key)
		return LocalizationManager.t("hud.prompts.piloting_controls", {
			"interact": _get_action_key_label(&"interact", "E"),
			"camera": _get_action_key_label(&"toggle_camera", "Tab"),
			"autopilot": _get_action_key_label(&"toggle_autopilot", "T"),
			"headlight": _get_action_key_label(&"toggle_headlight", "1"),
			"siren": _get_action_key_label(&"toggle_siren", "2"),
		})

	if get_active_modal_name() != "none":
		return ""

	var nearby: StringName = _player.get_nearby_interaction_group()
	match nearby:
		&"boat_control_panel":
			return LocalizationManager.t("hud.prompts.pilot_boat", {
				"key": _get_action_key_label(&"interact", "E"),
			})
		&"dock_vendor":
			return LocalizationManager.t("hud.prompts.dock_vendor", {
				"key": _get_action_key_label(&"interact", "E"),
			})
		&"dock_mission_board":
			return LocalizationManager.t("hud.prompts.dock_mission_board", {
				"key": _get_action_key_label(&"interact", "E"),
			})
		&"dock_berth":
			var key_lbl_d: String = _get_action_key_label(&"interact", "E")
			return LocalizationManager.t("hud.prompts.dock_disembark" if _player.is_on_boat() else "hud.prompts.dock_board", {
				"key": key_lbl_d,
			})
		&"boat_winch_crank":
			var key_lbl: String = _get_action_key_label(&"interact", "E")
			if _winch_crank != null and _winch_crank.is_cable_cut():
				return LocalizationManager.t("hud.prompts.crank_cable_cut")
			if _winch_crank != null and _winch_crank.is_active():
				if _winch_crank.simplified_hold_mode:
					return LocalizationManager.t("hud.prompts.crank_hold_simplified", {"key": key_lbl})
				return LocalizationManager.t("hud.prompts.crank_active")
			if _winch_crank != null and _winch_crank.simplified_hold_mode:
				return LocalizationManager.t("hud.prompts.crank_hold_simplified", {"key": key_lbl})
			if _winch_motor != null and _winch_motor.motor_broken:
				return LocalizationManager.t("hud.prompts.crank_start_broken_motor", {"key": key_lbl})
			return LocalizationManager.t("hud.prompts.crank_start", {"key": key_lbl})
		&"boat_tether_winch":
			var key_lbl: String = _get_action_key_label(&"interact", "E")
			if _player != null and _player.tether_cable != null and _player.tether_cable.is_attached_to_heavy_target():
				var target: RescueTarget = _player.tether_cable.get_attached_heavy_target()
				var target_name: String = target.get_display_name() if target != null else LocalizationManager.t("objectives.targets.default_heavy_object")
				if _winch_motor != null and _winch_motor.motor_broken:
					return LocalizationManager.t("hud.prompts.winch_motor_broken_hint", {
						"key": key_lbl,
						"target": target_name,
					})
				if _player.tether_cable.is_winching_heavy_target():
					return LocalizationManager.t("hud.prompts.winch_winching", {
						"target": target_name,
						"distance": "%.1f" % _player.tether_cable.get_heavy_target_distance(),
					})
				return LocalizationManager.t("hud.prompts.winch_start", {
					"key": key_lbl,
					"target": target_name,
				})
			return LocalizationManager.t("hud.prompts.tether_detach" if sm.has_tether_attached else "hud.prompts.tether_attach", {
				"key": key_lbl,
			})
		&"boat_ladder":
			if main_state == PlayerStateMachine.MainState.SWIMMING:
				return LocalizationManager.t("hud.prompts.climb_ladder", {
					"key": _get_action_key_label(&"interact", "E"),
				})
		&"heavy_rescue_target":
			var key_lbl: String = _get_action_key_label(&"interact", "E")
			var target: RescueTarget = _player.get_nearby_heavy_rescue_target(true)
			if target != null:
				var target_name: String = target.get_display_name()
				if sm.is_linked and target.can_attach_tether():
					return LocalizationManager.t("hud.prompts.target_attach", {
						"key": key_lbl,
						"target": target_name,
					})
				if target.is_tethered():
					return LocalizationManager.t("hud.prompts.target_tethered", {
						"target": target_name,
					})
				if _player.tether_cable != null and _player.tether_cable.is_attached_to_heavy_target():
					return LocalizationManager.t("hud.prompts.target_cable_busy")
				return LocalizationManager.t("hud.prompts.target_need_tether", {
					"target": target_name,
				})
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
