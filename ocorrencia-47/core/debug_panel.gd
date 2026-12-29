class_name DebugPanel
extends VBoxContainer
## Painel de Debug migrado para dentro do Menu de Escolhas (revelado via wwssadadzx).

var _weather: WeatherSystem = null
var _player: Player = null
var _map: MapController = null
var _psicose: PsicoseManager = null
var _settings: GameSettings = null
var _economy: EconomyManager = null
var _objectives: ObjectivesManager = null
var _hud: HUDController = null

var _header_label: Label = null
var _stats_header: Label = null
var _stats_label: Label = null
var _dredge_label: Label = null
var _winch_telemetry_label: Label = null
var _hub_telemetry_label: Label = null
var _nav_telemetry_label: Label = null
var _wreck_diag_label: Label = null
var _ambient_telemetry_label: Label = null
var _fear_label: Label = null
var _psychosis_label: Label = null
var _items_label: Label = null
var _status_label: Label = null

var _gear_header: Label = null
var _rope_lbl: Label = null
var _rope_slider: HSlider = null
var _rope_value_label: Label = null
var _o2_lbl: Label = null
var _oxygen_slider: HSlider = null
var _oxygen_value_label: Label = null
var _refill_btn: Button = null
var _unlimited_o2_check: CheckButton = null
var _winch_header: Label = null
var _break_motor_btn: Button = null
var _repair_motor_btn: Button = null
var _emergency_pull_btn: Button = null
var _simplified_crank_check: CheckButton = null
var _hub_header: Label = null
var _add_credits_btn: Button = null
var _zero_balance_btn: Button = null
var _goto_dock_btn: Button = null
var _complete_mission_btn: Button = null
var _show_seasonal_check: CheckButton = null
var _nav_header: Label = null
var _regen_wrecks_btn: Button = null
var _goto_mission_area_btn: Button = null
var _reroll_nearest_wreck_btn: Button = null
var _goto_nearest_wreck_btn: Button = null
var _force_10plus_wreck_btn: Button = null
var _radar_static_check: CheckButton = null
var _target_gizmo_check: CheckButton = null
var _amb_header: Label = null
var _flee_schools_btn: Button = null
var _suppress_marine_check: CheckButton = null
var _silence_btn: Button = null
var _seasonal_tag_btn: Button = null
var _finale_start_btn: Button = null
var _finale_all_btn: Button = null
var _finale_partial_btn: Button = null
var _finale_none_btn: Button = null
var _finale_reset_btn: Button = null
var _weather_header: Label = null
var _weather_buttons: Dictionary = {}
var _solar_header: Label = null
var _time_slider_label: Label = null
var _time_slider: HSlider = null
var _time_value_label: Label = null
var _time_preset_buttons: Dictionary = {}
var _solar_clock_check: CheckButton = null
var _time_scale_label: Label = null
var _time_scale_buttons: Dictionary = {}
var _penumbra_lbl: Label = null
var _penumbra_slider: HSlider = null
var _penumbra_value_label: Label = null
var _reset_weather_debug_btn: Button = null
var _rare_events_header: Label = null
var _rare_events_label: Label = null
var _rare_event_buttons: Dictionary = {}
var _clear_rare_event_btn: Button = null
var _day_advance_buttons: Dictionary = {}
var _reset_solar_cd_btn: Button = null
var _reset_blood_cd_btn: Button = null
var _persist_debug_save_check: CheckButton = null
var _orbital_telemetry_label: Label = null
var _dragging_time_slider: bool = false
var _psy_header: Label = null
var _psy_buttons: Dictionary = {}
var _auto_psy_btn: Button = null
var _fear_plus_btn: Button = null
var _prep6_btn: Button = null
var _reset_btn: Button = null
var _items_header: Label = null
var _clear_cd_btn: Button = null
var _restore_items_btn: Button = null
var _syncing: bool = false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	_build_ui()
	LocalizationManager.connect_language_changed(_on_language_changed)
	_apply_localized_texts()


func _exit_tree() -> void:
	LocalizationManager.disconnect_language_changed(_on_language_changed)


func bind_systems(
	target_weather: WeatherSystem,
	target_player: Player = null,
	target_map: MapController = null,
	target_psicose: PsicoseManager = null,
	target_settings: GameSettings = null,
	target_economy: EconomyManager = null,
	target_objectives: ObjectivesManager = null,
	target_hud: HUDController = null
) -> void:
	_weather = target_weather
	_player = target_player
	_map = target_map
	_psicose = target_psicose
	_settings = target_settings
	_economy = target_economy
	_objectives = target_objectives
	_hud = target_hud
	if _weather != null and not _weather.weather_changed.is_connected(_on_weather_changed):
		_weather.weather_changed.connect(_on_weather_changed)
	if _weather != null and not _weather.rare_event_started.is_connected(_on_rare_event_changed):
		_weather.rare_event_started.connect(_on_rare_event_changed)
	if _weather != null and not _weather.rare_event_ended.is_connected(_on_rare_event_changed):
		_weather.rare_event_ended.connect(_on_rare_event_changed)
	sync_controls_from_systems()
	refresh_readout()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	refresh_readout()


func _build_ui() -> void:
	_header_label = Label.new()
	_header_label.text = LocalizationManager.t("debug.header")
	_header_label.add_theme_font_size_override("font_size", 15)
	_header_label.add_theme_color_override("font_color", Color(0.58, 0.90, 0.96, 1.0))
	add_child(_header_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)

	# --- Estatísticas em tempo real ---
	_stats_header = Label.new()
	_stats_header.text = LocalizationManager.t("debug.stats_header")
	_stats_header.add_theme_font_size_override("font_size", 14)
	_stats_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(_stats_header)

	_stats_label = Label.new()
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_label.add_theme_font_size_override("font_size", 12)
	_stats_label.add_theme_color_override("font_color", Color(0.78, 0.85, 0.91, 1.0))
	content.add_child(_stats_label)

	_dredge_label = Label.new()
	_dredge_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dredge_label.add_theme_font_size_override("font_size", 12)
	_dredge_label.add_theme_color_override("font_color", Color(0.66, 0.89, 0.86, 1.0))
	content.add_child(_dredge_label)

	_winch_telemetry_label = Label.new()
	_winch_telemetry_label.name = "WinchTelemetryLabel"
	_winch_telemetry_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_winch_telemetry_label.add_theme_font_size_override("font_size", 12)
	_winch_telemetry_label.add_theme_color_override("font_color", Color(0.76, 0.86, 0.90, 1.0))
	content.add_child(_winch_telemetry_label)

	_hub_telemetry_label = Label.new()
	_hub_telemetry_label.name = "HubTelemetryLabel"
	_hub_telemetry_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hub_telemetry_label.add_theme_font_size_override("font_size", 12)
	_hub_telemetry_label.add_theme_color_override("font_color", Color(0.86, 0.84, 0.66, 1.0))
	content.add_child(_hub_telemetry_label)

	_nav_telemetry_label = Label.new()
	_nav_telemetry_label.name = "NavTelemetryLabel"
	_nav_telemetry_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_nav_telemetry_label.add_theme_font_size_override("font_size", 12)
	_nav_telemetry_label.add_theme_color_override("font_color", Color(0.62, 0.84, 0.74, 1.0))
	content.add_child(_nav_telemetry_label)

	_wreck_diag_label = Label.new()
	_wreck_diag_label.name = "WreckDiagLabel"
	_wreck_diag_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wreck_diag_label.add_theme_font_size_override("font_size", 12)
	_wreck_diag_label.add_theme_color_override("font_color", Color(0.74, 0.90, 0.82, 1.0))
	content.add_child(_wreck_diag_label)

	_ambient_telemetry_label = Label.new()
	_ambient_telemetry_label.name = "AmbientTelemetryLabel"
	_ambient_telemetry_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ambient_telemetry_label.add_theme_font_size_override("font_size", 12)
	_ambient_telemetry_label.add_theme_color_override("font_color", Color(0.64, 0.82, 0.90, 1.0))
	content.add_child(_ambient_telemetry_label)

	_fear_label = Label.new()
	_fear_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fear_label.add_theme_font_size_override("font_size", 12)
	_fear_label.add_theme_color_override("font_color", Color(0.95, 0.80, 0.58, 1.0))
	content.add_child(_fear_label)

	_psychosis_label = Label.new()
	_psychosis_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_psychosis_label.add_theme_font_size_override("font_size", 12)
	_psychosis_label.add_theme_color_override("font_color", Color(0.86, 0.72, 0.92, 1.0))
	content.add_child(_psychosis_label)

	# --- Cabo & Oxigênio ---
	_gear_header = Label.new()
	_gear_header.text = LocalizationManager.t("debug.gear_header")
	_gear_header.add_theme_font_size_override("font_size", 14)
	_gear_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(_gear_header)

	var rope_row := HBoxContainer.new()
	rope_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rope_row.add_theme_constant_override("separation", 10)
	content.add_child(rope_row)

	_rope_lbl = Label.new()
	_rope_lbl.text = LocalizationManager.t("debug.rope_length_label")
	_rope_lbl.custom_minimum_size = Vector2(145, 0)
	_rope_lbl.add_theme_font_size_override("font_size", 13)
	rope_row.add_child(_rope_lbl)

	_rope_slider = HSlider.new()
	_rope_slider.min_value = 10.0
	_rope_slider.max_value = 120.0
	_rope_slider.step = 1.0
	_rope_slider.value = 25.0
	_rope_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rope_slider.focus_mode = Control.FOCUS_NONE
	_rope_slider.value_changed.connect(_on_rope_slider_changed)
	rope_row.add_child(_rope_slider)

	_rope_value_label = Label.new()
	_rope_value_label.text = LocalizationManager.t("debug.rope_value", {"meters": "25"})
	_rope_value_label.custom_minimum_size = Vector2(58, 0)
	_rope_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rope_row.add_child(_rope_value_label)

	var o2_row := HBoxContainer.new()
	o2_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o2_row.add_theme_constant_override("separation", 10)
	content.add_child(o2_row)

	_o2_lbl = Label.new()
	_o2_lbl.text = LocalizationManager.t("debug.oxygen_total_label")
	_o2_lbl.custom_minimum_size = Vector2(145, 0)
	_o2_lbl.add_theme_font_size_override("font_size", 13)
	o2_row.add_child(_o2_lbl)

	_oxygen_slider = HSlider.new()
	_oxygen_slider.min_value = 20.0
	_oxygen_slider.max_value = 300.0
	_oxygen_slider.step = 5.0
	_oxygen_slider.value = 100.0
	_oxygen_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_oxygen_slider.focus_mode = Control.FOCUS_NONE
	_oxygen_slider.value_changed.connect(_on_oxygen_slider_changed)
	o2_row.add_child(_oxygen_slider)

	_oxygen_value_label = Label.new()
	_oxygen_value_label.text = "100"
	_oxygen_value_label.custom_minimum_size = Vector2(58, 0)
	_oxygen_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	o2_row.add_child(_oxygen_value_label)

	var o2_actions := HBoxContainer.new()
	o2_actions.add_theme_constant_override("separation", 10)
	content.add_child(o2_actions)

	_refill_btn = Button.new()
	_refill_btn.text = LocalizationManager.t("debug.refill_o2_btn")
	_refill_btn.focus_mode = Control.FOCUS_NONE
	_refill_btn.pressed.connect(refill_oxygen)
	o2_actions.add_child(_refill_btn)

	_unlimited_o2_check = CheckButton.new()
	_unlimited_o2_check.text = LocalizationManager.t("debug.unlimited_o2_check")
	_unlimited_o2_check.focus_mode = Control.FOCUS_NONE
	_unlimited_o2_check.toggled.connect(_on_unlimited_o2_toggled)
	o2_actions.add_child(_unlimited_o2_check)

	# --- Guincho e Manivela ---
	_winch_header = Label.new()
	_winch_header.text = LocalizationManager.t("debug.winch_header")
	_winch_header.add_theme_font_size_override("font_size", 14)
	_winch_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(_winch_header)

	var winch_row := HFlowContainer.new()
	winch_row.add_theme_constant_override("h_separation", 8)
	winch_row.add_theme_constant_override("v_separation", 6)
	content.add_child(winch_row)

	_break_motor_btn = Button.new()
	_break_motor_btn.name = "BreakWinchMotorButton"
	_break_motor_btn.text = LocalizationManager.t("debug.winch_break_motor_btn")
	_break_motor_btn.focus_mode = Control.FOCUS_NONE
	_break_motor_btn.pressed.connect(break_winch_motor)
	winch_row.add_child(_break_motor_btn)

	_repair_motor_btn = Button.new()
	_repair_motor_btn.name = "RepairWinchMotorButton"
	_repair_motor_btn.text = LocalizationManager.t("debug.winch_repair_motor_btn")
	_repair_motor_btn.focus_mode = Control.FOCUS_NONE
	_repair_motor_btn.pressed.connect(repair_winch_motor)
	winch_row.add_child(_repair_motor_btn)

	_emergency_pull_btn = Button.new()
	_emergency_pull_btn.name = "TriggerEmergencyPullButton"
	_emergency_pull_btn.text = LocalizationManager.t("debug.winch_emergency_pull_btn")
	_emergency_pull_btn.focus_mode = Control.FOCUS_NONE
	_emergency_pull_btn.pressed.connect(trigger_debug_emergency_pull)
	winch_row.add_child(_emergency_pull_btn)

	_simplified_crank_check = CheckButton.new()
	_simplified_crank_check.name = "SimplifiedCrankCheck"
	_simplified_crank_check.text = LocalizationManager.t("debug.winch_simplified_crank_check")
	_simplified_crank_check.focus_mode = Control.FOCUS_NONE
	_simplified_crank_check.toggled.connect(_on_simplified_crank_toggled)
	winch_row.add_child(_simplified_crank_check)

	# --- Cais / Economia / Missões ---
	_hub_header = Label.new()
	_hub_header.text = LocalizationManager.t("debug.hub_header")
	_hub_header.add_theme_font_size_override("font_size", 14)
	_hub_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(_hub_header)

	var hub_row := HFlowContainer.new()
	hub_row.add_theme_constant_override("h_separation", 8)
	hub_row.add_theme_constant_override("v_separation", 6)
	content.add_child(hub_row)

	_add_credits_btn = Button.new()
	_add_credits_btn.name = "HubAddCreditsButton"
	_add_credits_btn.text = LocalizationManager.t("debug.hub_add_credits_btn")
	_add_credits_btn.focus_mode = Control.FOCUS_NONE
	_add_credits_btn.pressed.connect(debug_add_credits.bind(100))
	hub_row.add_child(_add_credits_btn)

	_zero_balance_btn = Button.new()
	_zero_balance_btn.name = "HubZeroBalanceButton"
	_zero_balance_btn.text = LocalizationManager.t("debug.hub_zero_balance_btn")
	_zero_balance_btn.focus_mode = Control.FOCUS_NONE
	_zero_balance_btn.pressed.connect(debug_zero_balance)
	hub_row.add_child(_zero_balance_btn)

	_goto_dock_btn = Button.new()
	_goto_dock_btn.name = "HubGotoDockButton"
	_goto_dock_btn.text = LocalizationManager.t("debug.hub_goto_dock_btn")
	_goto_dock_btn.focus_mode = Control.FOCUS_NONE
	_goto_dock_btn.pressed.connect(debug_teleport_to_dock)
	hub_row.add_child(_goto_dock_btn)

	_complete_mission_btn = Button.new()
	_complete_mission_btn.name = "HubCompleteMissionButton"
	_complete_mission_btn.text = LocalizationManager.t("debug.hub_complete_mission_btn")
	_complete_mission_btn.focus_mode = Control.FOCUS_NONE
	_complete_mission_btn.pressed.connect(debug_complete_active_mission)
	hub_row.add_child(_complete_mission_btn)

	_show_seasonal_check = CheckButton.new()
	_show_seasonal_check.name = "HubShowSeasonalCheck"
	_show_seasonal_check.text = LocalizationManager.t("debug.hub_show_seasonal_check")
	_show_seasonal_check.focus_mode = Control.FOCUS_NONE
	_show_seasonal_check.toggled.connect(_on_show_seasonal_toggled)
	hub_row.add_child(_show_seasonal_check)

	# --- Marcos / Destroços / Radar ---
	_nav_header = Label.new()
	_nav_header.text = LocalizationManager.t("debug.nav_header")
	_nav_header.add_theme_font_size_override("font_size", 14)
	_nav_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(_nav_header)

	var nav_row := HFlowContainer.new()
	nav_row.add_theme_constant_override("h_separation", 8)
	nav_row.add_theme_constant_override("v_separation", 6)
	content.add_child(nav_row)

	_regen_wrecks_btn = Button.new()
	_regen_wrecks_btn.name = "RegenerateWrecksButton"
	_regen_wrecks_btn.text = LocalizationManager.t("debug.nav_regen_wrecks_btn")
	_regen_wrecks_btn.focus_mode = Control.FOCUS_NONE
	_regen_wrecks_btn.pressed.connect(debug_regenerate_wrecks)
	nav_row.add_child(_regen_wrecks_btn)

	_goto_mission_area_btn = Button.new()
	_goto_mission_area_btn.name = "GotoMissionAreaButton"
	_goto_mission_area_btn.text = LocalizationManager.t("debug.nav_goto_mission_area_btn")
	_goto_mission_area_btn.focus_mode = Control.FOCUS_NONE
	_goto_mission_area_btn.pressed.connect(debug_teleport_to_mission_area)
	nav_row.add_child(_goto_mission_area_btn)

	_radar_static_check = CheckButton.new()
	_radar_static_check.name = "RadarStaticCheck"
	_radar_static_check.text = LocalizationManager.t("debug.nav_radar_static_check")
	_radar_static_check.focus_mode = Control.FOCUS_NONE
	_radar_static_check.toggled.connect(_on_radar_static_toggled)
	nav_row.add_child(_radar_static_check)

	_target_gizmo_check = CheckButton.new()
	_target_gizmo_check.name = "TargetGizmoCheck"
	_target_gizmo_check.text = LocalizationManager.t("debug.nav_target_gizmo_check")
	_target_gizmo_check.focus_mode = Control.FOCUS_NONE
	_target_gizmo_check.toggled.connect(_on_target_gizmo_toggled)
	nav_row.add_child(_target_gizmo_check)

	var wreck_debug_row := HFlowContainer.new()
	wreck_debug_row.add_theme_constant_override("h_separation", 8)
	wreck_debug_row.add_theme_constant_override("v_separation", 6)
	content.add_child(wreck_debug_row)

	_reroll_nearest_wreck_btn = Button.new()
	_reroll_nearest_wreck_btn.name = "RerollNearestWreckButton"
	_reroll_nearest_wreck_btn.text = "Re-sortear Destroço Próximo"
	_reroll_nearest_wreck_btn.focus_mode = Control.FOCUS_NONE
	_reroll_nearest_wreck_btn.pressed.connect(debug_reroll_nearest_wreck)
	wreck_debug_row.add_child(_reroll_nearest_wreck_btn)

	_goto_nearest_wreck_btn = Button.new()
	_goto_nearest_wreck_btn.name = "GotoNearestWreckButton"
	_goto_nearest_wreck_btn.text = "Ir para Destroço Mais Próximo"
	_goto_nearest_wreck_btn.focus_mode = Control.FOCUS_NONE
	_goto_nearest_wreck_btn.pressed.connect(debug_teleport_to_nearest_wreck)
	wreck_debug_row.add_child(_goto_nearest_wreck_btn)

	_force_10plus_wreck_btn = Button.new()
	_force_10plus_wreck_btn.name = "Force10PlusWreckButton"
	_force_10plus_wreck_btn.text = "Forçar 10+ Peças no Destroço"
	_force_10plus_wreck_btn.focus_mode = Control.FOCUS_NONE
	_force_10plus_wreck_btn.pressed.connect(debug_force_nearest_wreck_ten_plus)
	wreck_debug_row.add_child(_force_10plus_wreck_btn)

	# --- Ambiência / Terror / Sazonal / Finale ---
	_amb_header = Label.new()
	_amb_header.text = LocalizationManager.t("debug.amb_header")
	_amb_header.add_theme_font_size_override("font_size", 14)
	_amb_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(_amb_header)

	var amb_row := HFlowContainer.new()
	amb_row.add_theme_constant_override("h_separation", 8)
	amb_row.add_theme_constant_override("v_separation", 6)
	content.add_child(amb_row)

	_flee_schools_btn = Button.new()
	_flee_schools_btn.name = "FleeSchoolsButton"
	_flee_schools_btn.text = LocalizationManager.t("debug.amb_flee_schools_btn")
	_flee_schools_btn.focus_mode = Control.FOCUS_NONE
	_flee_schools_btn.pressed.connect(debug_trigger_school_flee)
	amb_row.add_child(_flee_schools_btn)

	_suppress_marine_check = CheckButton.new()
	_suppress_marine_check.name = "SuppressMarineCheck"
	_suppress_marine_check.text = LocalizationManager.t("debug.amb_suppress_marine_check")
	_suppress_marine_check.focus_mode = Control.FOCUS_NONE
	_suppress_marine_check.toggled.connect(_on_suppress_marine_toggled)
	amb_row.add_child(_suppress_marine_check)

	_silence_btn = Button.new()
	_silence_btn.name = "SuddenSilenceButton"
	_silence_btn.text = LocalizationManager.t("debug.amb_silence_btn")
	_silence_btn.focus_mode = Control.FOCUS_NONE
	_silence_btn.pressed.connect(debug_trigger_sudden_silence.bind(5.0))
	amb_row.add_child(_silence_btn)

	_seasonal_tag_btn = Button.new()
	_seasonal_tag_btn.name = "SeasonalTagToggleButton"
	_seasonal_tag_btn.text = LocalizationManager.t("debug.amb_seasonal_tag_btn")
	_seasonal_tag_btn.focus_mode = Control.FOCUS_NONE
	_seasonal_tag_btn.pressed.connect(debug_toggle_seasonal_blood_moon)
	amb_row.add_child(_seasonal_tag_btn)

	var finale_row := HFlowContainer.new()
	finale_row.add_theme_constant_override("h_separation", 8)
	finale_row.add_theme_constant_override("v_separation", 6)
	content.add_child(finale_row)

	_finale_start_btn = Button.new()
	_finale_start_btn.name = "FinaleStartButton"
	_finale_start_btn.text = LocalizationManager.t("debug.amb_finale_start_btn")
	_finale_start_btn.focus_mode = Control.FOCUS_NONE
	_finale_start_btn.pressed.connect(debug_finale_start_phase1)
	finale_row.add_child(_finale_start_btn)

	_finale_all_btn = Button.new()
	_finale_all_btn.name = "FinaleAllSavedButton"
	_finale_all_btn.text = LocalizationManager.t("debug.amb_finale_all_btn")
	_finale_all_btn.focus_mode = Control.FOCUS_NONE
	_finale_all_btn.pressed.connect(debug_finale_simulate_outcome.bind(3))
	finale_row.add_child(_finale_all_btn)

	_finale_partial_btn = Button.new()
	_finale_partial_btn.name = "FinalePartialSavedButton"
	_finale_partial_btn.text = LocalizationManager.t("debug.amb_finale_partial_btn")
	_finale_partial_btn.focus_mode = Control.FOCUS_NONE
	_finale_partial_btn.pressed.connect(debug_finale_simulate_outcome.bind(1))
	finale_row.add_child(_finale_partial_btn)

	_finale_none_btn = Button.new()
	_finale_none_btn.name = "FinaleNoneSavedButton"
	_finale_none_btn.text = LocalizationManager.t("debug.amb_finale_none_btn")
	_finale_none_btn.focus_mode = Control.FOCUS_NONE
	_finale_none_btn.pressed.connect(debug_finale_simulate_outcome.bind(0))
	finale_row.add_child(_finale_none_btn)

	_finale_reset_btn = Button.new()
	_finale_reset_btn.name = "FinaleResetButton"
	_finale_reset_btn.text = LocalizationManager.t("debug.amb_finale_reset_btn")
	_finale_reset_btn.focus_mode = Control.FOCUS_NONE
	_finale_reset_btn.pressed.connect(debug_finale_reset)
	finale_row.add_child(_finale_reset_btn)

	# --- Trocar Clima ---
	_weather_header = Label.new()
	_weather_header.text = LocalizationManager.t("debug.weather_header")
	_weather_header.add_theme_font_size_override("font_size", 14)
	_weather_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(_weather_header)

	var weather_row := HFlowContainer.new()
	weather_row.add_theme_constant_override("h_separation", 8)
	weather_row.add_theme_constant_override("v_separation", 6)
	content.add_child(weather_row)

	var w_defs: Array[Dictionary] = [
		{"id": &"day", "key": "debug.weather.day"},
		{"id": &"night", "key": "debug.weather.night"},
		{"id": &"rain", "key": "debug.weather.rain"},
		{"id": &"rain_night", "key": "debug.weather.rain_night"},
	]
	for w_def: Dictionary in w_defs:
		var w_id: StringName = w_def["id"]
		var btn := Button.new()
		btn.text = LocalizationManager.t(str(w_def["key"]))
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(select_weather_preset.bind(w_id))
		weather_row.add_child(btn)
		_weather_buttons[w_id] = btn

	# --- Ciclo Solar e Penumbra ---
	_solar_header = Label.new()
	_solar_header.text = LocalizationManager.t("debug.solar_header")
	_solar_header.add_theme_font_size_override("font_size", 14)
	_solar_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(_solar_header)

	var time_row := HBoxContainer.new()
	time_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_row.add_theme_constant_override("separation", 10)
	content.add_child(time_row)

	_time_slider_label = Label.new()
	_time_slider_label.text = LocalizationManager.t("debug.solar_time_label")
	_time_slider_label.custom_minimum_size = Vector2(145, 0)
	_time_slider_label.add_theme_font_size_override("font_size", 13)
	time_row.add_child(_time_slider_label)

	_time_slider = HSlider.new()
	_time_slider.name = "SolarTimeSlider"
	_time_slider.min_value = 0.0
	_time_slider.max_value = 0.999
	_time_slider.step = 0.001
	_time_slider.value = 0.25
	_time_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time_slider.focus_mode = Control.FOCUS_NONE
	_time_slider.drag_started.connect(_on_time_slider_drag_started)
	_time_slider.drag_ended.connect(_on_time_slider_drag_ended)
	_time_slider.value_changed.connect(_on_time_slider_changed)
	time_row.add_child(_time_slider)

	_time_value_label = Label.new()
	_time_value_label.name = "SolarTimeValueLabel"
	_time_value_label.text = "06:00"
	_time_value_label.custom_minimum_size = Vector2(58, 0)
	_time_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	time_row.add_child(_time_value_label)

	var time_presets_row := HFlowContainer.new()
	time_presets_row.add_theme_constant_override("h_separation", 8)
	time_presets_row.add_theme_constant_override("v_separation", 6)
	content.add_child(time_presets_row)

	var t_defs: Array[Dictionary] = [
		{"id": &"sunrise", "time": 0.25, "key": "debug.solar_presets.sunrise"},
		{"id": &"midday", "time": 0.50, "key": "debug.solar_presets.midday"},
		{"id": &"sunset", "time": 0.75, "key": "debug.solar_presets.sunset"},
		{"id": &"twilight", "time": 0.79, "key": "debug.solar_presets.twilight"},
		{"id": &"midnight", "time": 0.00, "key": "debug.solar_presets.midnight"},
	]
	for t_def: Dictionary in t_defs:
		var t_id: StringName = t_def["id"]
		var t_val: float = float(t_def["time"])
		var t_btn := Button.new()
		t_btn.name = "TimePreset_%s" % String(t_id)
		t_btn.text = LocalizationManager.t(str(t_def["key"]))
		t_btn.focus_mode = Control.FOCUS_NONE
		t_btn.pressed.connect(set_solar_time.bind(t_val))
		time_presets_row.add_child(t_btn)
		_time_preset_buttons[t_id] = t_btn

	var clock_row := HFlowContainer.new()
	clock_row.add_theme_constant_override("h_separation", 8)
	clock_row.add_theme_constant_override("v_separation", 6)
	content.add_child(clock_row)

	_solar_clock_check = CheckButton.new()
	_solar_clock_check.name = "SolarClockCheck"
	_solar_clock_check.text = LocalizationManager.t("debug.solar_clock_check")
	_solar_clock_check.button_pressed = true
	_solar_clock_check.focus_mode = Control.FOCUS_NONE
	_solar_clock_check.toggled.connect(_on_solar_clock_toggled)
	clock_row.add_child(_solar_clock_check)

	_time_scale_label = Label.new()
	_time_scale_label.text = LocalizationManager.t("debug.time_scale_label")
	_time_scale_label.add_theme_font_size_override("font_size", 12)
	_time_scale_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	clock_row.add_child(_time_scale_label)

	for scale_val: float in [1.0, 10.0, 60.0]:
		var s_btn := Button.new()
		s_btn.name = "TimeScale_%dx" % int(scale_val)
		s_btn.text = "%dx" % int(scale_val)
		s_btn.focus_mode = Control.FOCUS_NONE
		s_btn.pressed.connect(select_debug_time_scale.bind(scale_val))
		clock_row.add_child(s_btn)
		_time_scale_buttons[scale_val] = s_btn

	var penumbra_row := HBoxContainer.new()
	penumbra_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	penumbra_row.add_theme_constant_override("separation", 10)
	content.add_child(penumbra_row)

	_penumbra_lbl = Label.new()
	_penumbra_lbl.text = LocalizationManager.t("debug.penumbra_label")
	_penumbra_lbl.custom_minimum_size = Vector2(145, 0)
	_penumbra_lbl.add_theme_font_size_override("font_size", 13)
	penumbra_row.add_child(_penumbra_lbl)

	_penumbra_slider = HSlider.new()
	_penumbra_slider.name = "PenumbraDarknessSlider"
	_penumbra_slider.min_value = 0.25
	_penumbra_slider.max_value = 2.0
	_penumbra_slider.step = 0.05
	_penumbra_slider.value = 1.0
	_penumbra_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_penumbra_slider.focus_mode = Control.FOCUS_NONE
	_penumbra_slider.value_changed.connect(_on_penumbra_slider_changed)
	penumbra_row.add_child(_penumbra_slider)

	_penumbra_value_label = Label.new()
	_penumbra_value_label.name = "PenumbraDarknessValueLabel"
	_penumbra_value_label.text = "1.00x"
	_penumbra_value_label.custom_minimum_size = Vector2(58, 0)
	_penumbra_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	penumbra_row.add_child(_penumbra_value_label)

	_reset_weather_debug_btn = Button.new()
	_reset_weather_debug_btn.name = "ResetWeatherDebugButton"
	_reset_weather_debug_btn.text = LocalizationManager.t("debug.reset_weather_debug_btn")
	_reset_weather_debug_btn.focus_mode = Control.FOCUS_NONE
	_reset_weather_debug_btn.pressed.connect(reset_weather_debug_overrides)
	penumbra_row.add_child(_reset_weather_debug_btn)

	# --- Eventos Raros ---
	_rare_events_header = Label.new()
	_rare_events_header.text = LocalizationManager.t("debug.rare_events_header")
	_rare_events_header.add_theme_font_size_override("font_size", 14)
	_rare_events_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(_rare_events_header)

	_rare_events_label = Label.new()
	_rare_events_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rare_events_label.add_theme_font_size_override("font_size", 12)
	_rare_events_label.add_theme_color_override("font_color", Color(0.88, 0.78, 0.80, 1.0))
	content.add_child(_rare_events_label)

	var rare_row := HFlowContainer.new()
	rare_row.add_theme_constant_override("h_separation", 8)
	rare_row.add_theme_constant_override("v_separation", 6)
	content.add_child(rare_row)

	var rare_defs: Array[Dictionary] = [
		{"id": &"solar_eclipse", "key": "debug.rare_events.solar_eclipse"},
		{"id": &"blood_moon", "key": "debug.rare_events.blood_moon"},
	]
	for r_def: Dictionary in rare_defs:
		var r_id: StringName = r_def["id"]
		var r_btn := Button.new()
		r_btn.text = LocalizationManager.t(str(r_def["key"]))
		r_btn.focus_mode = Control.FOCUS_NONE
		r_btn.pressed.connect(trigger_rare_event.bind(r_id))
		rare_row.add_child(r_btn)
		_rare_event_buttons[r_id] = r_btn

	_clear_rare_event_btn = Button.new()
	_clear_rare_event_btn.text = LocalizationManager.t("debug.rare_events.clear")
	_clear_rare_event_btn.focus_mode = Control.FOCUS_NONE
	_clear_rare_event_btn.pressed.connect(clear_rare_event)
	rare_row.add_child(_clear_rare_event_btn)

	var days_row := HFlowContainer.new()
	days_row.add_theme_constant_override("h_separation", 8)
	days_row.add_theme_constant_override("v_separation", 6)
	content.add_child(days_row)

	var day_defs: Array[Dictionary] = [
		{"days": 1, "key": "debug.rare_events_advance_1d"},
		{"days": 15, "key": "debug.rare_events_advance_15d"},
		{"days": 45, "key": "debug.rare_events_advance_45d"},
	]
	for d_def: Dictionary in day_defs:
		var d_val: int = int(d_def["days"])
		var d_btn := Button.new()
		d_btn.name = "AdvanceDays_%d" % d_val
		d_btn.text = LocalizationManager.t(str(d_def["key"]))
		d_btn.focus_mode = Control.FOCUS_NONE
		d_btn.pressed.connect(advance_debug_days.bind(d_val))
		days_row.add_child(d_btn)
		_day_advance_buttons[d_val] = d_btn

	_reset_solar_cd_btn = Button.new()
	_reset_solar_cd_btn.name = "ResetSolarCooldownButton"
	_reset_solar_cd_btn.text = LocalizationManager.t("debug.rare_events_reset_solar_cd")
	_reset_solar_cd_btn.focus_mode = Control.FOCUS_NONE
	_reset_solar_cd_btn.pressed.connect(reset_solar_eclipse_cooldown)
	days_row.add_child(_reset_solar_cd_btn)

	_reset_blood_cd_btn = Button.new()
	_reset_blood_cd_btn.name = "ResetBloodCooldownButton"
	_reset_blood_cd_btn.text = LocalizationManager.t("debug.rare_events_reset_blood_cd")
	_reset_blood_cd_btn.focus_mode = Control.FOCUS_NONE
	_reset_blood_cd_btn.pressed.connect(reset_blood_moon_cooldown)
	days_row.add_child(_reset_blood_cd_btn)

	_persist_debug_save_check = CheckButton.new()
	_persist_debug_save_check.name = "PersistDebugSaveCheck"
	_persist_debug_save_check.text = LocalizationManager.t("debug.rare_events_persist_check")
	_persist_debug_save_check.button_pressed = false
	_persist_debug_save_check.focus_mode = Control.FOCUS_NONE
	days_row.add_child(_persist_debug_save_check)

	_orbital_telemetry_label = Label.new()
	_orbital_telemetry_label.name = "OrbitalTelemetryLabel"
	_orbital_telemetry_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_orbital_telemetry_label.add_theme_font_size_override("font_size", 11)
	_orbital_telemetry_label.add_theme_color_override("font_color", Color(0.68, 0.80, 0.86, 0.92))
	content.add_child(_orbital_telemetry_label)

	# --- Ativar Psicose e Medo ---
	_psy_header = Label.new()
	_psy_header.text = LocalizationManager.t("debug.psychosis_header")
	_psy_header.add_theme_font_size_override("font_size", 14)
	_psy_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(_psy_header)

	var psy_grid := HFlowContainer.new()
	psy_grid.add_theme_constant_override("h_separation", 8)
	psy_grid.add_theme_constant_override("v_separation", 6)
	content.add_child(psy_grid)

	var psy_defs: Array[Dictionary] = [
		{"lvl": 1, "key": "debug.psychosis.level_1"},
		{"lvl": 2, "key": "debug.psychosis.level_2"},
		{"lvl": 3, "key": "debug.psychosis.level_3"},
		{"lvl": 4, "key": "debug.psychosis.level_4"},
		{"lvl": 5, "key": "debug.psychosis.level_5"},
		{"lvl": 6, "key": "debug.psychosis.level_6"},
	]
	for p_def: Dictionary in psy_defs:
		var lvl: int = int(p_def["lvl"])
		var btn := Button.new()
		btn.text = LocalizationManager.t(str(p_def["key"]))
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(trigger_psychosis_level.bind(lvl))
		psy_grid.add_child(btn)
		_psy_buttons[lvl] = btn

	var util_row := HFlowContainer.new()
	util_row.add_theme_constant_override("h_separation", 8)
	util_row.add_theme_constant_override("v_separation", 6)
	content.add_child(util_row)

	_auto_psy_btn = Button.new()
	_auto_psy_btn.text = LocalizationManager.t("debug.next_psychosis_btn")
	_auto_psy_btn.focus_mode = Control.FOCUS_NONE
	_auto_psy_btn.pressed.connect(trigger_psychosis_level.bind(0))
	util_row.add_child(_auto_psy_btn)

	_fear_plus_btn = Button.new()
	_fear_plus_btn.text = LocalizationManager.t("debug.add_fear_btn")
	_fear_plus_btn.focus_mode = Control.FOCUS_NONE
	_fear_plus_btn.pressed.connect(_on_add_fear_pressed)
	util_row.add_child(_fear_plus_btn)

	_prep6_btn = Button.new()
	_prep6_btn.text = LocalizationManager.t("debug.prepare_level6_btn")
	_prep6_btn.focus_mode = Control.FOCUS_NONE
	_prep6_btn.pressed.connect(prepare_level6_prerequisites)
	util_row.add_child(_prep6_btn)

	_reset_btn = Button.new()
	_reset_btn.text = LocalizationManager.t("debug.reset_psychosis_btn")
	_reset_btn.focus_mode = Control.FOCUS_NONE
	_reset_btn.pressed.connect(_on_reset_psychosis_pressed)
	util_row.add_child(_reset_btn)

	# --- Hotbar e Itens (Teste) ---
	_items_header = Label.new()
	_items_header.text = LocalizationManager.t("debug.items_header")
	_items_header.add_theme_font_size_override("font_size", 14)
	_items_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(_items_header)

	_items_label = Label.new()
	_items_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_items_label.add_theme_font_size_override("font_size", 12)
	_items_label.add_theme_color_override("font_color", Color(0.76, 0.90, 0.94, 1.0))
	content.add_child(_items_label)

	var items_row := HFlowContainer.new()
	items_row.add_theme_constant_override("h_separation", 8)
	items_row.add_theme_constant_override("v_separation", 6)
	content.add_child(items_row)

	_clear_cd_btn = Button.new()
	_clear_cd_btn.text = LocalizationManager.t("debug.clear_cooldowns_btn")
	_clear_cd_btn.focus_mode = Control.FOCUS_NONE
	_clear_cd_btn.pressed.connect(_on_reset_item_cooldowns_pressed)
	items_row.add_child(_clear_cd_btn)

	_restore_items_btn = Button.new()
	_restore_items_btn.text = LocalizationManager.t("debug.restore_items_btn")
	_restore_items_btn.focus_mode = Control.FOCUS_NONE
	_restore_items_btn.pressed.connect(_on_restore_initial_items_pressed)
	items_row.add_child(_restore_items_btn)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color(0.65, 0.84, 0.90, 0.95))
	add_child(_status_label)


func _on_language_changed(_lang_code: String) -> void:
	_apply_localized_texts()


func _apply_localized_texts() -> void:
	if _header_label != null:
		_header_label.text = LocalizationManager.t("debug.header")
	if _stats_header != null:
		_stats_header.text = LocalizationManager.t("debug.stats_header")
	if _gear_header != null:
		_gear_header.text = LocalizationManager.t("debug.gear_header")
	if _rope_lbl != null:
		_rope_lbl.text = LocalizationManager.t("debug.rope_length_label")
	if _o2_lbl != null:
		_o2_lbl.text = LocalizationManager.t("debug.oxygen_total_label")
	if _refill_btn != null:
		_refill_btn.text = LocalizationManager.t("debug.refill_o2_btn")
	if _unlimited_o2_check != null:
		_unlimited_o2_check.text = LocalizationManager.t("debug.unlimited_o2_check")
	if _winch_header != null:
		_winch_header.text = LocalizationManager.t("debug.winch_header")
	if _break_motor_btn != null:
		_break_motor_btn.text = LocalizationManager.t("debug.winch_break_motor_btn")
	if _repair_motor_btn != null:
		_repair_motor_btn.text = LocalizationManager.t("debug.winch_repair_motor_btn")
	if _emergency_pull_btn != null:
		_emergency_pull_btn.text = LocalizationManager.t("debug.winch_emergency_pull_btn")
	if _simplified_crank_check != null:
		_simplified_crank_check.text = LocalizationManager.t("debug.winch_simplified_crank_check")
	if _hub_header != null:
		_hub_header.text = LocalizationManager.t("debug.hub_header")
	if _add_credits_btn != null:
		_add_credits_btn.text = LocalizationManager.t("debug.hub_add_credits_btn")
	if _zero_balance_btn != null:
		_zero_balance_btn.text = LocalizationManager.t("debug.hub_zero_balance_btn")
	if _goto_dock_btn != null:
		_goto_dock_btn.text = LocalizationManager.t("debug.hub_goto_dock_btn")
	if _complete_mission_btn != null:
		_complete_mission_btn.text = LocalizationManager.t("debug.hub_complete_mission_btn")
	if _show_seasonal_check != null:
		_show_seasonal_check.text = LocalizationManager.t("debug.hub_show_seasonal_check")
	if _nav_header != null:
		_nav_header.text = LocalizationManager.t("debug.nav_header")
	if _regen_wrecks_btn != null:
		_regen_wrecks_btn.text = LocalizationManager.t("debug.nav_regen_wrecks_btn")
	if _goto_mission_area_btn != null:
		_goto_mission_area_btn.text = LocalizationManager.t("debug.nav_goto_mission_area_btn")
	if _radar_static_check != null:
		_radar_static_check.text = LocalizationManager.t("debug.nav_radar_static_check")
	if _target_gizmo_check != null:
		_target_gizmo_check.text = LocalizationManager.t("debug.nav_target_gizmo_check")
	if _amb_header != null:
		_amb_header.text = LocalizationManager.t("debug.amb_header")
	if _flee_schools_btn != null:
		_flee_schools_btn.text = LocalizationManager.t("debug.amb_flee_schools_btn")
	if _suppress_marine_check != null:
		_suppress_marine_check.text = LocalizationManager.t("debug.amb_suppress_marine_check")
	if _silence_btn != null:
		_silence_btn.text = LocalizationManager.t("debug.amb_silence_btn")
	if _seasonal_tag_btn != null:
		_seasonal_tag_btn.text = LocalizationManager.t("debug.amb_seasonal_tag_btn")
	if _finale_start_btn != null:
		_finale_start_btn.text = LocalizationManager.t("debug.amb_finale_start_btn")
	if _finale_all_btn != null:
		_finale_all_btn.text = LocalizationManager.t("debug.amb_finale_all_btn")
	if _finale_partial_btn != null:
		_finale_partial_btn.text = LocalizationManager.t("debug.amb_finale_partial_btn")
	if _finale_none_btn != null:
		_finale_none_btn.text = LocalizationManager.t("debug.amb_finale_none_btn")
	if _finale_reset_btn != null:
		_finale_reset_btn.text = LocalizationManager.t("debug.amb_finale_reset_btn")
	if _weather_header != null:
		_weather_header.text = LocalizationManager.t("debug.weather_header")
	for w_id: StringName in _weather_buttons.keys():
		var w_btn: Button = _weather_buttons[w_id] as Button
		if w_btn != null:
			w_btn.text = LocalizationManager.t("debug.weather.%s" % String(w_id))
	if _solar_header != null:
		_solar_header.text = LocalizationManager.t("debug.solar_header")
	if _time_slider_label != null:
		_time_slider_label.text = LocalizationManager.t("debug.solar_time_label")
	for t_id: StringName in _time_preset_buttons.keys():
		var t_btn: Button = _time_preset_buttons[t_id] as Button
		if t_btn != null:
			t_btn.text = LocalizationManager.t("debug.solar_presets.%s" % String(t_id))
	if _solar_clock_check != null:
		_solar_clock_check.text = LocalizationManager.t("debug.solar_clock_check")
	if _time_scale_label != null:
		_time_scale_label.text = LocalizationManager.t("debug.time_scale_label")
	if _penumbra_lbl != null:
		_penumbra_lbl.text = LocalizationManager.t("debug.penumbra_label")
	if _reset_weather_debug_btn != null:
		_reset_weather_debug_btn.text = LocalizationManager.t("debug.reset_weather_debug_btn")
	if _rare_events_header != null:
		_rare_events_header.text = LocalizationManager.t("debug.rare_events_header")
	for r_id: StringName in _rare_event_buttons.keys():
		var r_btn: Button = _rare_event_buttons[r_id] as Button
		if r_btn != null:
			r_btn.text = LocalizationManager.t("debug.rare_events.%s" % String(r_id))
	if _clear_rare_event_btn != null:
		_clear_rare_event_btn.text = LocalizationManager.t("debug.rare_events.clear")
	for d_val: int in _day_advance_buttons.keys():
		var d_btn: Button = _day_advance_buttons[d_val] as Button
		if d_btn != null:
			d_btn.text = LocalizationManager.t("debug.rare_events_advance_%dd" % d_val)
	if _reset_solar_cd_btn != null:
		_reset_solar_cd_btn.text = LocalizationManager.t("debug.rare_events_reset_solar_cd")
	if _reset_blood_cd_btn != null:
		_reset_blood_cd_btn.text = LocalizationManager.t("debug.rare_events_reset_blood_cd")
	if _persist_debug_save_check != null:
		_persist_debug_save_check.text = LocalizationManager.t("debug.rare_events_persist_check")
	if _psy_header != null:
		_psy_header.text = LocalizationManager.t("debug.psychosis_header")
	for lvl: int in _psy_buttons.keys():
		var p_btn: Button = _psy_buttons[lvl] as Button
		if p_btn != null:
			p_btn.text = LocalizationManager.t("debug.psychosis.level_%d" % lvl)
	if _auto_psy_btn != null:
		_auto_psy_btn.text = LocalizationManager.t("debug.next_psychosis_btn")
	if _fear_plus_btn != null:
		_fear_plus_btn.text = LocalizationManager.t("debug.add_fear_btn")
	if _prep6_btn != null:
		_prep6_btn.text = LocalizationManager.t("debug.prepare_level6_btn")
	if _reset_btn != null:
		_reset_btn.text = LocalizationManager.t("debug.reset_psychosis_btn")
	if _items_header != null:
		_items_header.text = LocalizationManager.t("debug.items_header")
	if _clear_cd_btn != null:
		_clear_cd_btn.text = LocalizationManager.t("debug.clear_cooldowns_btn")
	if _restore_items_btn != null:
		_restore_items_btn.text = LocalizationManager.t("debug.restore_items_btn")
	sync_controls_from_systems()
	refresh_readout()


func sync_controls_from_systems() -> void:
	_syncing = true
	if _player != null and _player.tether_cable != null and _rope_slider != null:
		var r_len: float = _player.tether_cable.get_max_length()
		_rope_slider.value = r_len
		if _rope_value_label != null:
			_rope_value_label.text = LocalizationManager.t("debug.rope_value", {"meters": "%.0f" % r_len})
	if _player != null and _player.oxygen_system != null:
		var max_o2: float = _player.oxygen_system.max_oxygen
		if _oxygen_slider != null:
			_oxygen_slider.value = max_o2
		if _oxygen_value_label != null:
			_oxygen_value_label.text = "%.0f" % max_o2
		if _unlimited_o2_check != null:
			_unlimited_o2_check.button_pressed = _player.oxygen_system.unlimited_oxygen
	var crank: WinchCrankController = _resolve_crank_controller()
	if crank != null and _simplified_crank_check != null:
		_simplified_crank_check.button_pressed = crank.simplified_hold_mode
	if _objectives != null and _show_seasonal_check != null:
		_show_seasonal_check.button_pressed = _objectives.show_seasonal_debug
	var radar_ref: BoatRadarController = _resolve_radar_controller()
	if radar_ref != null and _radar_static_check != null:
		_radar_static_check.button_pressed = radar_ref.is_debug_static_forced()
	if _objectives != null and _target_gizmo_check != null:
		_target_gizmo_check.button_pressed = _objectives.is_debug_target_gizmo_enabled()
	var amb_ref: MarineAmbient = _resolve_marine_ambient()
	if amb_ref != null and _suppress_marine_check != null:
		_suppress_marine_check.button_pressed = amb_ref.is_marine_life_suppressed()
	if _weather != null:
		if _time_slider != null and not _dragging_time_slider:
			_time_slider.value = clampf(_weather.get_time_of_day(), 0.0, 0.999)
		if _time_value_label != null:
			_time_value_label.text = _format_hour_hhmm(_weather.get_hour_24())
		if _solar_clock_check != null:
			_solar_clock_check.button_pressed = _weather.solar_clock_enabled
		if _penumbra_slider != null:
			_penumbra_slider.value = clampf(_weather.get_debug_penumbra_darkness(), 0.25, 2.0)
		if _penumbra_value_label != null:
			_penumbra_value_label.text = "%.2fx" % _weather.get_debug_penumbra_darkness()
	_syncing = false
	_update_weather_button_highlight()
	_update_time_scale_button_highlight()
	_update_rare_event_button_highlight()


func refresh_readout() -> void:
	if _stats_label == null:
		return

	var fps: int = int(Engine.get_frames_per_second())
	var weather_name: String = _weather.get_weather_name() if _weather != null else LocalizationManager.t("weather.day")
	var atmo_text: String = LocalizationManager.t("debug.atmo_surface")
	if _weather != null and _weather.water_atmosphere != null and _weather.water_atmosphere.is_underwater():
		atmo_text = LocalizationManager.t("debug.atmo_submerged", {
			"depth": "%.1f" % _weather.water_atmosphere.get_submersion_depth(),
		})
	var seed_text: String = str(_map.get_world_seed()) if _map != null else "-"

	var state_text: String = "-"
	var biome_text: String = "-"
	var o2_text: String = "-"
	var rope_text: String = "-"

	if _player != null and is_instance_valid(_player):
		if _player.state_machine != null and _player.state_machine.current_state != null:
			var raw_state: String = String(_player.state_machine.current_state.name)
			state_text = LocalizationManager.t("hud.states.%s" % raw_state, {}, raw_state)
		if _player.ocean != null and _player.ocean.has_method(&"get_biome_name_at"):
			biome_text = _player.ocean.get_biome_name_at(_player.global_position.x, _player.global_position.z)
		if _player.oxygen_system != null:
			o2_text = "%.0f/%.0f" % [_player.oxygen_system.current_oxygen, _player.oxygen_system.max_oxygen]
		if _player.tether_cable != null:
			var rope_suffix: String = ""
			if _player.tether_cable.is_winching_heavy_target():
				rope_suffix = LocalizationManager.t("debug.rope_suffix_winching")
			elif _player.tether_cable.is_attached_to_heavy_target():
				rope_suffix = LocalizationManager.t("debug.rope_suffix_target")
			rope_text = LocalizationManager.t("debug.rope_readout", {
				"current": "%.1f" % _player.tether_cable.get_current_length(),
				"max": "%.0f" % _player.tether_cable.get_max_length(),
				"suffix": rope_suffix,
			})

	_stats_label.text = LocalizationManager.t("debug.stats_readout", {
		"fps": fps,
		"weather": weather_name,
		"atmo": atmo_text,
		"seed": seed_text,
		"state": state_text,
		"biome": biome_text,
		"o2": o2_text,
		"rope": rope_text,
	})

	if _rare_events_label != null and _weather != null:
		var active_ev: int = _weather.get_active_rare_event()
		var ev_key: String = "debug.rare_events.none"
		var ev_weight_pct: int = 0
		if active_ev == WeatherSystem.RareEventType.SOLAR_ECLIPSE:
			ev_key = "debug.rare_events.solar_eclipse"
			ev_weight_pct = roundi(clampf(_weather.get_solar_eclipse_weight(), 0.0, 1.0) * 100.0)
		elif active_ev == WeatherSystem.RareEventType.BLOOD_MOON:
			ev_key = "debug.rare_events.blood_moon"
			ev_weight_pct = roundi(clampf(_weather.get_blood_moon_weight(), 0.0, 1.0) * 100.0)
		var hhmm: String = _format_hour_hhmm(_weather.get_hour_24())
		var solar_min: int = _weather.cycle_data.solar_eclipse_min_cooldown_days if _weather.cycle_data != null else 45
		var blood_min: int = _weather.cycle_data.blood_moon_min_cooldown_days if _weather.cycle_data != null else 45
		var solar_status: String = LocalizationManager.t("debug.rare_events_eligible" if _weather.is_solar_eclipse_eligible() else "debug.rare_events_cooldown")
		var blood_status: String = LocalizationManager.t("debug.rare_events_eligible" if _weather.is_blood_moon_eligible() else "debug.rare_events_cooldown")
		_rare_events_label.text = LocalizationManager.t("debug.rare_events_readout", {
			"active": LocalizationManager.t(ev_key),
			"weight": ev_weight_pct,
			"day": _weather.get_day_count(),
			"hour": hhmm,
			"solar_cd": _weather.get_days_since_last_solar_eclipse(),
			"solar_min": solar_min,
			"solar_status": solar_status,
			"blood_cd": _weather.get_days_since_last_blood_moon(),
			"blood_min": blood_min,
			"blood_status": blood_status,
		})
		if _time_value_label != null:
			_time_value_label.text = hhmm
		if _time_slider != null and not _dragging_time_slider and not _syncing:
			_syncing = true
			_time_slider.value = clampf(_weather.get_time_of_day(), 0.0, 0.999)
			_syncing = false
	if _orbital_telemetry_label != null and _weather != null:
		var sun_dir: Vector3 = _weather.get_sun_direction()
		var moon_dir: Vector3 = _weather.get_moon_direction()
		var overlap_str: String = LocalizationManager.t("common.yes" if _weather.are_sun_and_moon_overlapping() else "common.no")
		_orbital_telemetry_label.text = LocalizationManager.t("debug.orbital_telemetry_readout", {
			"sun_y": "%+.3f" % sun_dir.y,
			"moon_y": "%+.3f" % moon_dir.y,
			"sep": "%.1f" % _weather.get_sun_moon_separation_degrees(),
			"overlap": overlap_str,
			"ecl": "%.2f" % _weather.get_solar_eclipse_weight(),
			"blood": "%.2f" % _weather.get_blood_moon_weight(),
			"hor_e": "%.2f" % _weather.get_surface_horizon_energy(),
			"rain": "%.2f" % _weather.get_surface_rain_weight(),
		})

	if _dredge_label != null:
		var d_snap: Dictionary = {}
		if _player != null and _player.tether_cable != null and _player.tether_cable.has_method(&"get_dredge_debug_snapshot"):
			d_snap = _player.tether_cable.get_dredge_debug_snapshot()
		elif _player != null and _player.boat != null and _player.boat.has_method(&"get_tether_reel"):
			var reel: TetherReel = _player.boat.get_tether_reel()
			if reel != null and reel.has_method(&"get_debug_snapshot"):
				d_snap = reel.get_debug_snapshot()
		var raw_d_state: String = str(d_snap.get("dredge_state", "IDLE"))
		var raw_l_state: String = str(d_snap.get("line_state", "SLACK"))
		var d_state_txt: String = LocalizationManager.t("debug.dredge_states.%s" % raw_d_state, {}, raw_d_state)
		var l_state_txt: String = LocalizationManager.t("debug.line_states.%s" % raw_l_state, {}, raw_l_state)
		_dredge_label.text = LocalizationManager.t("debug.dredge_readout", {
			"state": d_state_txt,
			"line": l_state_txt,
			"len": "%.1f" % float(d_snap.get("current_length", 0.0)),
			"max": "%.0f" % float(d_snap.get("max_length", 25.0)),
			"tension": roundi(clampf(float(d_snap.get("tension", 0.0)), 0.0, 1.0) * 100.0),
			"speed": "%+.2f" % float(d_snap.get("line_speed", 0.0)),
			"turns": "%.1f" % float(d_snap.get("remaining_turns", 0.0)),
			"layers": int(d_snap.get("active_layers", 0)),
		})
		if _winch_telemetry_label != null:
			var raw_att: String = str(d_snap.get("attachment_mode", "DETACHED"))
			var att_txt: String = LocalizationManager.t("debug.winch_attachment_modes.%s" % raw_att, {}, raw_att)
			var broken_flag: bool = bool(d_snap.get("motor_broken", false))
			var motor_txt: String = LocalizationManager.t("debug.winch_motor_broken" if broken_flag else "debug.winch_motor_ok")
			var uses_rem: int = int(d_snap.get("electric_uses_remaining", 0))
			var max_uses: int = int(d_snap.get("max_electric_uses", 1))
			var crank_act: bool = bool(d_snap.get("crank_active", false))
			_winch_telemetry_label.text = LocalizationManager.t("debug.winch_telemetry_readout", {
				"dredge": d_state_txt,
				"attach": att_txt,
				"motor": motor_txt,
				"uses": "%d/%d" % [uses_rem, max_uses],
				"rope": "%.1f" % float(d_snap.get("current_length", 0.0)),
				"crank": LocalizationManager.t("common.yes" if crank_act else "common.no"),
			})

	if _hub_telemetry_label != null:
		var bal_val: int = _economy.balance if _economy != null else 0
		var rep_val: float = _economy.reputation if _economy != null else 0.0
		var at_dock: bool = _map != null and _map.is_player_at_dock(_player)
		var active_m: String = _objectives.active_mission.get_title() if (_objectives != null and _objectives.active_mission != null) else LocalizationManager.t("common.none")
		var comp_cnt: int = _objectives.completed_mission_ids.size() if _objectives != null else 0
		var motor_ref: WinchMotorController = _resolve_motor_controller()
		var motor_b: bool = motor_ref != null and motor_ref.motor_broken
		var modal_name: String = _hud.get_active_modal_name() if _hud != null else "none"
		_hub_telemetry_label.text = LocalizationManager.t("debug.hub_telemetry_readout", {
			"balance": bal_val,
			"rep": "%.0f" % rep_val,
			"dock": LocalizationManager.t("common.yes" if at_dock else "common.no"),
			"mission": active_m,
			"done": comp_cnt,
			"motor": LocalizationManager.t("debug.winch_motor_broken" if motor_b else "debug.winch_motor_ok"),
			"modal": modal_name,
		})

	if _nav_telemetry_label != null:
		var lm_cnt: int = 0
		var w_total: int = 0
		var w_loaded: int = 0
		if _map != null and is_instance_valid(_map):
			var lm_reg: MapLandmarkRegistry = _map.get_landmark_registry()
			if lm_reg != null:
				lm_cnt = lm_reg.get_landmark_count()
			var ws: WreckSpawner = _map.get_wreck_spawner()
			if ws != null:
				w_total = ws.get_total_wreck_count()
				w_loaded = ws.get_loaded_wreck_count()
		var sr_txt: String = "-"
		var dist_txt: String = "-"
		var t_depth_txt: String = "-"
		var hint_txt: String = LocalizationManager.t("common.none")
		if _objectives != null and _objectives.active_mission != null:
			sr_txt = "%.0fm" % _objectives.active_search_radius
			var ref_pos: Vector3 = _player.boat.global_position if (_player != null and _player.boat != null) else (_player.global_position if _player != null else Vector3.ZERO)
			var d_val: float = _objectives.get_distance_to_active_target(ref_pos)
			dist_txt = "%.1fm" % d_val if d_val >= 0.0 else "-"
			t_depth_txt = "%.1fm" % _objectives.get_active_target_depth()
			if not _objectives.active_area_hint.is_empty():
				hint_txt = _objectives.active_area_hint
		var radar_ref: BoatRadarController = _resolve_radar_controller()
		var radar_st: String = radar_ref.get_radar_state_name() if radar_ref != null else "-"
		_nav_telemetry_label.text = LocalizationManager.t("debug.nav_telemetry_readout", {
			"landmarks": lm_cnt,
			"loaded": w_loaded,
			"total": w_total,
			"radius": sr_txt,
			"dist": dist_txt,
			"depth": t_depth_txt,
			"radar": radar_st,
			"hint": hint_txt,
		})

	if _wreck_diag_label != null:
		_wreck_diag_label.text = _build_nearest_wreck_diag_text()

	if _ambient_telemetry_label != null:
		var amb_ref: MarineAmbient = _resolve_marine_ambient()
		var sch_act: bool = amb_ref != null and amb_ref.is_any_school_active()
		var sch_sup: bool = amb_ref != null and amb_ref.is_marine_life_suppressed()
		var bio_role_txt: String = amb_ref.get_bioluminescent_role_name() if amb_ref != null else "-"
		var ta_ref: TensionAudioController = _psicose.get_tension_audio_controller() if _psicose != null else null
		var sil_act: bool = ta_ref != null and ta_ref.is_silence_active()
		var eh_ref: EnvironmentalHorror = _psicose.get_environmental_horror() if _psicose != null else null
		var eh_bonus: float = eh_ref.get_last_env_horror_bonus() if eh_ref != null else 0.0
		var seasonal_cnt: int = _objectives.get_matched_seasonal_count() if _objectives != null else 0
		var fc_ref: FinaleController = _objectives.get_finale_controller() if _objectives != null else null
		var fin_state: String = fc_ref.get_state_name() if fc_ref != null else "-"
		var fin_out: String = fc_ref.get_outcome_name() if fc_ref != null else "-"
		_ambient_telemetry_label.text = LocalizationManager.t("debug.amb_telemetry_readout", {
			"active": LocalizationManager.t("common.yes" if sch_act else "common.no"),
			"suppressed": LocalizationManager.t("common.yes" if sch_sup else "common.no"),
			"bio_role": bio_role_txt,
			"silence": LocalizationManager.t("common.yes" if sil_act else "common.no"),
			"env_bonus": "%.2f" % eh_bonus,
			"seasonal": seasonal_cnt,
			"fin_state": fin_state,
			"fin_outcome": fin_out,
		})

	if _psicose != null and _fear_label != null and _psychosis_label != null:
		var snap: Dictionary = _psicose.get_debug_snapshot()
		var f_data: Dictionary = snap.get("fear_data", {}) as Dictionary
		var fear_val: float = float(f_data.get("fear", 0.0))
		var net_rate: float = float(f_data.get("net_rate", 0.0))
		var profile_str: String = str(f_data.get("climate_profile", "cloudy"))
		var depth_val: float = float(f_data.get("submerged_depth", 0.0))
		var reasons: PackedStringArray = f_data.get("relief_reasons", PackedStringArray()) as PackedStringArray
		var localized_reasons := PackedStringArray()
		for reason: String in reasons:
			localized_reasons.append(LocalizationManager.t("debug.relief_reasons.%s" % reason, {}, reason))
		var relief_str: String = ", ".join(localized_reasons) if not localized_reasons.is_empty() else LocalizationManager.t("debug.relief_none")
		_fear_label.text = LocalizationManager.t("debug.fear_readout", {
			"fear": "%.1f" % fear_val,
			"rate": "%+.2f" % net_rate,
			"profile": profile_str,
			"depth": "%.1f" % depth_val,
			"relief": relief_str,
		})
		var active_psy: String = str(snap.get("active_psychosis", LocalizationManager.t("psychosis.levels.none")))
		var cd: float = float(snap.get("cooldown_left", 0.0))
		var prereq_cnt: int = int(snap.get("prereq_count", 0))
		var cut_done: bool = bool(snap.get("cable_cut_done", false))
		_psychosis_label.text = LocalizationManager.t("debug.psychosis_readout", {
			"active": active_psy,
			"prereq": prereq_cnt,
			"cd": "%.1f" % cd,
			"cut": LocalizationManager.t("common.yes" if cut_done else "common.no"),
		})

	if _items_label != null and _player != null and _player.item_controller != null:
		var item_snap: Dictionary = _player.item_controller.get_debug_snapshot()
		var flash_str: String = LocalizationManager.t("common.on" if bool(item_snap.get("flashlight_on", false)) else "common.off")
		var calm_pts: float = float(item_snap.get("calmative_remaining_points", 0.0))
		var calm_t: float = float(item_snap.get("calmative_time_left", 0.0))
		var caf_spd: float = float(item_snap.get("caffeine_speed_left", 0.0))
		var caf_rep: float = float(item_snap.get("caffeine_repeat_elapsed", -1.0))
		var caf_vis: float = float(item_snap.get("caffeine_vision_penalty_left", 0.0))
		var rep_str: String = LocalizationManager.t("common.seconds_short", {"seconds": "%.0f" % caf_rep}) if caf_rep >= 0.0 else "-"
		_items_label.text = LocalizationManager.t("debug.items_readout", {
			"flash": flash_str,
			"calm_pts": "%.1f" % calm_pts,
			"calm_t": "%.0f" % calm_t,
			"caf_spd": "%.0f" % caf_spd,
			"caf_rep": rep_str,
			"caf_vis": "%.0f" % caf_vis,
		})


func set_rope_length(new_len: float) -> void:
	if _rope_slider != null:
		_syncing = true
		_rope_slider.value = clampf(new_len, 10.0, 120.0)
		_syncing = false
	_apply_rope_length(clampf(new_len, 10.0, 120.0))


func set_max_oxygen(new_max: float) -> void:
	if _oxygen_slider != null:
		_syncing = true
		_oxygen_slider.value = clampf(new_max, 20.0, 300.0)
		_syncing = false
	_apply_max_oxygen(clampf(new_max, 20.0, 300.0))


func refill_oxygen() -> void:
	if _player != null and _player.oxygen_system != null:
		_player.oxygen_system.refill_oxygen()
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.status_o2_refilled")
	refresh_readout()


func select_weather_preset(preset_id: StringName) -> void:
	if _weather == null:
		return
	match preset_id:
		&"day":
			_weather.set_night_rain_override(false, false)
			_weather.set_weather(WeatherSystem.WeatherState.DAY, false)
		&"night":
			_weather.set_night_rain_override(false, false)
			_weather.set_weather(WeatherSystem.WeatherState.NIGHT, false)
		&"rain":
			_weather.set_night_rain_override(false, false)
			_weather.set_weather(WeatherSystem.WeatherState.RAIN, false)
		&"rain_night":
			_weather.set_weather(WeatherSystem.WeatherState.RAIN, false)
			_weather.set_night_rain_override(true, false)
	_update_weather_button_highlight()
	_update_rare_event_button_highlight()
	refresh_readout()


func trigger_rare_event(event_id: StringName) -> void:
	if _weather == null:
		return
	if event_id == &"solar_eclipse":
		if _weather.night_rain_override:
			_weather.set_night_rain_override(false, false)
		if _weather.current_weather == WeatherSystem.WeatherState.NIGHT:
			_weather.set_weather(WeatherSystem.WeatherState.DAY, false)
		if _weather.get_sun_direction().y < 0.15:
			var center_t: float = _weather.cycle_data.solar_eclipse_center_time if _weather.cycle_data != null else 0.50
			_weather.set_time_of_day(center_t)
		_weather.force_solar_eclipse(true, false)
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.status_solar_eclipse_started")
	elif event_id == &"blood_moon":
		if _weather.current_weather == WeatherSystem.WeatherState.RAIN:
			if not _weather.night_rain_override:
				_weather.set_night_rain_override(true, false)
		elif _weather.current_weather != WeatherSystem.WeatherState.NIGHT:
			_weather.set_weather(WeatherSystem.WeatherState.NIGHT, false)
		if _weather.get_sun_direction().y > -0.15:
			_weather.set_time_of_day(0.0)
		_weather.force_blood_moon(true, false)
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.status_blood_moon_started")
	_update_weather_button_highlight()
	_update_rare_event_button_highlight()
	refresh_readout()


func clear_rare_event() -> void:
	if _weather == null:
		return
	_weather.clear_rare_event()
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.status_rare_event_cleared")
	_update_rare_event_button_highlight()
	refresh_readout()


func set_solar_time(time_normalized: float) -> void:
	if _weather == null:
		return
	var clamped: float = clampf(time_normalized, 0.0, 0.999)
	_weather.set_time_of_day(clamped)
	if _time_slider != null and not _dragging_time_slider:
		_syncing = true
		_time_slider.value = clamped
		_syncing = false
	if _time_value_label != null:
		_time_value_label.text = _format_hour_hhmm(_weather.get_hour_24())
	_update_rare_event_button_highlight()
	refresh_readout()


func set_solar_clock_enabled(enabled: bool) -> void:
	if _weather != null:
		_weather.solar_clock_enabled = enabled
	if _solar_clock_check != null and _solar_clock_check.button_pressed != enabled:
		_syncing = true
		_solar_clock_check.button_pressed = enabled
		_syncing = false
	refresh_readout()


func select_debug_time_scale(scale_value: float) -> void:
	if _weather == null:
		return
	_weather.set_debug_time_scale(scale_value)
	_update_time_scale_button_highlight()
	refresh_readout()


func set_debug_penumbra_darkness(value: float) -> void:
	var clamped: float = clampf(value, 0.25, 2.0)
	if _weather != null:
		_weather.set_debug_penumbra_darkness(clamped)
	if _penumbra_slider != null:
		_syncing = true
		_penumbra_slider.value = clamped
		_syncing = false
	if _penumbra_value_label != null:
		_penumbra_value_label.text = "%.2fx" % clamped
	refresh_readout()


func reset_weather_debug_overrides() -> void:
	if _weather != null:
		_weather.reset_debug_overrides()
	if _penumbra_slider != null:
		_syncing = true
		_penumbra_slider.value = 1.0
		_syncing = false
	if _penumbra_value_label != null:
		_penumbra_value_label.text = "1.00x"
	_update_time_scale_button_highlight()
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.status_weather_debug_reset")
	refresh_readout()


func is_debug_save_persistence_enabled() -> bool:
	return _persist_debug_save_check != null and _persist_debug_save_check.button_pressed


func advance_debug_days(days: int) -> void:
	if _weather == null:
		return
	var persist: bool = is_debug_save_persistence_enabled()
	_weather.advance_days(days, persist)
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.status_days_advanced", {
			"days": maxi(days, 0),
			"day": _weather.get_day_count(),
			"persisted": LocalizationManager.t("common.on" if persist else "common.off"),
		})
	_update_rare_event_button_highlight()
	refresh_readout()


func reset_solar_eclipse_cooldown() -> void:
	if _weather == null:
		return
	var persist: bool = is_debug_save_persistence_enabled()
	_weather.set_days_since_last_solar_eclipse(0, persist)
	var solar_min: int = _weather.cycle_data.solar_eclipse_min_cooldown_days if _weather.cycle_data != null else 45
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.status_solar_cd_reset", {
			"min": solar_min,
			"persisted": LocalizationManager.t("common.on" if persist else "common.off"),
		})
	refresh_readout()


func reset_blood_moon_cooldown() -> void:
	if _weather == null:
		return
	var persist: bool = is_debug_save_persistence_enabled()
	_weather.set_days_since_last_blood_moon(0, persist)
	var blood_min: int = _weather.cycle_data.blood_moon_min_cooldown_days if _weather.cycle_data != null else 45
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.status_blood_cd_reset", {
			"min": blood_min,
			"persisted": LocalizationManager.t("common.on" if persist else "common.off"),
		})
	refresh_readout()


func get_orbital_telemetry_text() -> String:
	return _orbital_telemetry_label.text if _orbital_telemetry_label != null else ""


func trigger_psychosis_level(level: int) -> int:
	if _psicose == null:
		return 0
	var forced: PsicoseManager.PsychosisType = level as PsicoseManager.PsychosisType
	var triggered: PsicoseManager.PsychosisType = _psicose.force_trigger_psychosis(forced)
	if _status_label != null:
		if triggered == PsicoseManager.PsychosisType.NONE and level == int(PsicoseManager.PsychosisType.CABLE_CUT):
			_status_label.text = LocalizationManager.t("debug.status_level6_blocked")
		else:
			_status_label.text = LocalizationManager.t("debug.status_psychosis_triggered", {"level": int(triggered)})
	refresh_readout()
	return int(triggered)


func prepare_level6_prerequisites() -> void:
	if _psicose == null:
		return
	for lvl: int in [1, 2, 3, 4, 5]:
		_psicose.force_trigger_psychosis(lvl as PsicoseManager.PsychosisType)
	_psicose.set_fear(95.0)
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.status_level6_prepared")
	refresh_readout()


func _apply_rope_length(new_len: float) -> void:
	if _rope_value_label != null:
		_rope_value_label.text = LocalizationManager.t("debug.rope_value", {"meters": "%.0f" % new_len})
	if _player != null and _player.tether_cable != null:
		_player.tether_cable.set_max_length(new_len)
	elif _player != null and _player.boat != null and _player.boat.has_method(&"get_tether_reel"):
		var reel: TetherReel = _player.boat.get_tether_reel()
		if reel != null:
			reel.set_max_length(new_len)
	refresh_readout()


func _apply_max_oxygen(new_max: float) -> void:
	if _oxygen_value_label != null:
		_oxygen_value_label.text = "%.0f" % new_max
	if _player != null and _player.oxygen_system != null:
		_player.oxygen_system.set_max_oxygen(new_max, true)
	refresh_readout()


func _on_rope_slider_changed(value: float) -> void:
	if _syncing:
		return
	_apply_rope_length(value)


func _on_oxygen_slider_changed(value: float) -> void:
	if _syncing:
		return
	_apply_max_oxygen(value)


func _on_unlimited_o2_toggled(enabled: bool) -> void:
	if _player != null and _player.oxygen_system != null:
		_player.oxygen_system.unlimited_oxygen = enabled
	if _settings != null:
		_settings.unlimited_oxygen_enabled = enabled
	refresh_readout()


func _on_time_slider_drag_started() -> void:
	_dragging_time_slider = true


func _on_time_slider_drag_ended(_value_changed: bool) -> void:
	_dragging_time_slider = false
	if _time_slider != null and _weather != null:
		_weather.set_time_of_day(_time_slider.value)
		refresh_readout()


func _on_time_slider_changed(value: float) -> void:
	if _syncing:
		return
	if _weather != null:
		_weather.set_time_of_day(value)
	if _time_value_label != null:
		var h_val: float = _weather.get_hour_24() if _weather != null else value * 24.0
		_time_value_label.text = _format_hour_hhmm(h_val)
	refresh_readout()


func _on_solar_clock_toggled(enabled: bool) -> void:
	if _syncing:
		return
	if _weather != null:
		_weather.solar_clock_enabled = enabled
	refresh_readout()


func _on_penumbra_slider_changed(value: float) -> void:
	if _syncing:
		return
	if _weather != null:
		_weather.set_debug_penumbra_darkness(value)
	if _penumbra_value_label != null:
		_penumbra_value_label.text = "%.2fx" % value
	refresh_readout()


func _format_hour_hhmm(hour_val: float) -> String:
	var h_clamped: float = fposmod(hour_val, 24.0)
	var hh: int = int(floor(h_clamped)) % 24
	var mm: int = int(floor((h_clamped - floor(h_clamped)) * 60.0)) % 60
	return "%02d:%02d" % [hh, mm]


func _on_add_fear_pressed() -> void:
	if _psicose != null:
		_psicose.add_fear(20.0)
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.status_fear_added")
	refresh_readout()


func _on_reset_psychosis_pressed() -> void:
	if _psicose != null:
		_psicose.reset_fear_and_psychosis()
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.status_psychosis_reset")
	refresh_readout()


func _on_reset_item_cooldowns_pressed() -> void:
	if _player != null and _player.item_controller != null:
		_player.item_controller.reset_all_cooldowns()
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.status_cooldowns_cleared")
	refresh_readout()


func _on_restore_initial_items_pressed() -> void:
	if _player != null and _player.item_controller != null:
		_player.item_controller.restore_initial_items()
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.status_items_restored")
	refresh_readout()


func _resolve_motor_controller() -> WinchMotorController:
	if _player != null and _player.tether_cable != null:
		return _player.tether_cable.get_motor_controller()
	if _player != null and _player.boat != null and _player.boat.has_method(&"get_tether_reel"):
		var reel: TetherReel = _player.boat.get_tether_reel()
		if reel != null:
			return reel.get_motor_controller()
	return null


func _resolve_crank_controller() -> WinchCrankController:
	if _player != null and _player.tether_cable != null:
		return _player.tether_cable.get_crank_controller()
	if _player != null and _player.boat != null and _player.boat.has_method(&"get_tether_reel"):
		var reel: TetherReel = _player.boat.get_tether_reel()
		if reel != null:
			return reel.get_crank_controller()
	return null


func break_winch_motor() -> void:
	var motor: WinchMotorController = _resolve_motor_controller()
	if motor != null:
		motor.break_motor(true)
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.winch_status_motor_broken")
	refresh_readout()


func repair_winch_motor() -> void:
	var motor: WinchMotorController = _resolve_motor_controller()
	if motor != null:
		motor.repair_motor()
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.winch_status_motor_repaired")
	refresh_readout()


func trigger_debug_emergency_pull() -> bool:
	var motor: WinchMotorController = _resolve_motor_controller()
	if motor == null or _player == null:
		return false
	var res: Dictionary = motor.trigger_emergency_pull(_player, _psicose)
	var ok: bool = bool(res.get("ok", false))
	if _status_label != null:
		if ok:
			_status_label.text = LocalizationManager.t("debug.winch_status_emergency_pull_ok")
		else:
			_status_label.text = LocalizationManager.t("debug.winch_status_emergency_pull_blocked", {
				"reason": str(res.get("message", "")),
			})
	refresh_readout()
	return ok


func _on_simplified_crank_toggled(enabled: bool) -> void:
	if _syncing:
		return
	var crank: WinchCrankController = _resolve_crank_controller()
	if crank != null:
		crank.set_simplified_hold_mode(enabled)
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.winch_status_simplified_crank", {
				"state": LocalizationManager.t("common.on" if enabled else "common.off"),
			})
	refresh_readout()


func debug_add_credits(amount: int = 100) -> void:
	if _economy != null:
		_economy.earn(amount, "debug_grant")
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.hub_status_credits_added", {"amount": amount})
	refresh_readout()


func debug_zero_balance() -> void:
	if _economy != null:
		_economy.set_balance_debug(0)
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.hub_status_balance_zero")
	refresh_readout()


func debug_teleport_to_dock() -> void:
	if _map == null or _player == null:
		return
	var dock: DockHub = _map.get_dock_hub()
	if dock == null:
		return
	var boat_ref: Boat = _player.boat
	if boat_ref != null:
		boat_ref.stop_autopilot()
		boat_ref.current_forward_speed = 0.0
		var berth_xf: Transform3D = dock.get_berth_global_transform()
		boat_ref.global_position = Vector3(berth_xf.origin.x, boat_ref.global_position.y, berth_xf.origin.z)
		boat_ref.rotation.y = 0.0
		boat_ref.snap_to_ocean_surface()
	_player.global_position = dock.get_disembark_global_position()
	_player.velocity = Vector3.ZERO
	if _player.state_machine != null:
		_player.state_machine.transition_to(&"Walking")
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.hub_status_teleported")
	refresh_readout()


func debug_complete_active_mission() -> int:
	if _objectives == null or _objectives.active_mission == null:
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.hub_status_no_mission")
		refresh_readout()
		return 0
	var payout: int = _objectives.complete_active_mission(&"normal")
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.hub_status_mission_completed", {"payout": payout})
	refresh_readout()
	return payout


func _on_show_seasonal_toggled(enabled: bool) -> void:
	if _syncing:
		return
	if _objectives != null:
		_objectives.set_show_seasonal_debug(enabled)
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.hub_status_seasonal_toggled", {
				"state": LocalizationManager.t("common.on" if enabled else "common.off"),
			})
	refresh_readout()


func _resolve_radar_controller() -> BoatRadarController:
	if _player != null and _player.boat != null and _player.boat.has_method(&"get_radar_controller"):
		return _player.boat.get_radar_controller()
	return null


func debug_regenerate_wrecks() -> int:
	if _map == null:
		return 0
	var count: int = _map.regenerate_wrecks()
	if _objectives != null:
		_objectives.on_world_regenerated()
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.nav_status_wrecks_regen", {"count": count})
	refresh_readout()
	return count


func _get_debug_ref_position() -> Vector3:
	if _player != null and _player.boat != null:
		return _player.boat.global_position
	if _player != null:
		return _player.global_position
	return Vector3.ZERO


func _build_nearest_wreck_diag_text() -> String:
	if _map == null or not is_instance_valid(_map):
		return "Destroço próximo: -"
	var ws: WreckSpawner = _map.get_wreck_spawner()
	if ws == null or ws.get_total_wreck_count() == 0:
		return "Destroço próximo: nenhum"
	var ref_pos: Vector3 = _get_debug_ref_position()
	var w: WreckData = ws.get_nearest_wreck_data(ref_pos)
	if w == null:
		return "Destroço próximo: nenhum"
	var dist_m: float = Vector2(ref_pos.x, ref_pos.z).distance_to(Vector2(w.position.x, w.position.z))
	var site: WreckSite = ws.get_wreck_site_node(w.wreck_id)
	if site == null or not is_instance_valid(site):
		return "Destroço %s (%.1fm) | seed=%d | [descarregado]" % [String(w.wreck_id), dist_m, w.props_seed]
	var snap: Dictionary = site.get_debug_summary()
	var first_m_cat: int = int(snap.get("first_metal_category", -1))
	var cat_counts: Dictionary = snap.get("category_counts", {}) as Dictionary
	var cat_parts := PackedStringArray()
	for cat_id: int in WreckPieceData.get_all_categories():
		var cnt: int = int(cat_counts.get(cat_id, 0))
		if cnt > 0:
			cat_parts.append("%s:%d" % [WreckPieceData.get_category_short_name(cat_id), cnt])
	var cats_str: String = " ".join(cat_parts) if not cat_parts.is_empty() else "-"
	return "Destroço %s (%.1fm) | seed=%d | peças=%d | distintos=%d | rep=%d (antes8=%d) | 1ºMetal=%s | flut=%d subm=%d | [%s]" % [
		String(w.wreck_id),
		dist_m,
		int(snap.get("seed", w.props_seed)),
		int(snap.get("total_count", 0)),
		int(snap.get("distinct_model_count", 0)),
		int(snap.get("repeat_count", 0)),
		int(snap.get("repeats_before_threshold", 0)),
		WreckPieceData.get_category_name(first_m_cat) if first_m_cat != -1 else "NENHUM",
		int(snap.get("floating_count", 0)),
		int(snap.get("submerged_count", 0)),
		cats_str,
	]


func debug_reroll_nearest_wreck() -> bool:
	if _map == null or not is_instance_valid(_map):
		return false
	var ws: WreckSpawner = _map.get_wreck_spawner()
	if ws == null:
		return false
	var w: WreckData = ws.get_nearest_wreck_data(_get_debug_ref_position())
	if w == null:
		return false
	ws.reroll_wreck_site(w.wreck_id, true, -1)
	if _status_label != null:
		_status_label.text = "Destroço %s re-sorteado (seed=%d)." % [String(w.wreck_id), w.props_seed]
	refresh_readout()
	return true


func debug_force_nearest_wreck_ten_plus() -> bool:
	if _map == null or not is_instance_valid(_map):
		return false
	var ws: WreckSpawner = _map.get_wreck_spawner()
	if ws == null:
		return false
	var w: WreckData = ws.get_nearest_wreck_data(_get_debug_ref_position())
	if w == null:
		return false
	ws.reroll_wreck_site(w.wreck_id, true, 12)
	if _status_label != null:
		_status_label.text = "Destroço %s forçado para 12 peças (seed=%d)." % [String(w.wreck_id), w.props_seed]
	refresh_readout()
	return true


func debug_teleport_to_nearest_wreck() -> bool:
	if _map == null or not is_instance_valid(_map) or _player == null or _player.boat == null:
		return false
	var ws: WreckSpawner = _map.get_wreck_spawner()
	if ws == null:
		return false
	var ref_pos: Vector3 = _get_debug_ref_position()
	var w: WreckData = ws.get_nearest_wreck_data(ref_pos)
	if w == null:
		return false
	var away_dir := Vector2(ref_pos.x - w.position.x, ref_pos.z - w.position.z)
	away_dir = away_dir.normalized() if away_dir.length_squared() > 0.0001 else Vector2(1.0, 0.0)
	var chosen_xz := Vector2(w.position.x + away_dir.x * 10.0, w.position.z + away_dir.y * 10.0)
	var boat_ref: Boat = _player.boat
	boat_ref.stop_autopilot()
	boat_ref.current_forward_speed = 0.0
	boat_ref.global_position = Vector3(chosen_xz.x, boat_ref.global_position.y, chosen_xz.y)
	boat_ref.snap_to_ocean_surface()
	_player.global_position = boat_ref.get_deck_spawn_global_position()
	_player.velocity = Vector3.ZERO
	if _player.state_machine != null:
		_player.state_machine.transition_to(&"Walking")
	ws.force_update_streaming()
	if _status_label != null:
		_status_label.text = "Teleportado para perto de %s." % String(w.wreck_id)
	refresh_readout()
	return true


func debug_teleport_to_mission_area() -> bool:
	if _objectives == null or _objectives.active_mission == null or _player == null or _player.boat == null:
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.nav_status_no_mission")
		refresh_readout()
		return false
	var boat_ref: Boat = _player.boat
	var center: Vector3 = _objectives.active_search_center
	var radius: float = maxf(_objectives.active_search_radius, 12.0)
	var target_pos: Vector3 = _objectives.active_target_position
	var away_dir := Vector2(center.x - target_pos.x, center.z - target_pos.z)
	if away_dir.length_squared() <= 0.0001:
		away_dir = Vector2(1.0, 0.0)
	else:
		away_dir = away_dir.normalized()

	var chosen_xz := Vector2(center.x + away_dir.x * radius * 0.72, center.z + away_dir.y * radius * 0.72)
	if _map != null and _map.ocean != null:
		var ocean_ref: Ocean = _map.ocean
		for attempt_deg: float in [0.0, 28.0, -28.0, 56.0, -56.0, 90.0, -90.0]:
			var dir_rot: Vector2 = away_dir.rotated(deg_to_rad(attempt_deg))
			var cand := Vector2(center.x + dir_rot.x * radius * 0.72, center.z + dir_rot.y * radius * 0.72)
			if ocean_ref.get_depth_at(cand.x, cand.y) >= 2.5:
				chosen_xz = cand
				break

	boat_ref.stop_autopilot()
	boat_ref.current_forward_speed = 0.0
	boat_ref.global_position = Vector3(chosen_xz.x, boat_ref.global_position.y, chosen_xz.y)
	boat_ref.snap_to_ocean_surface()
	_player.global_position = boat_ref.get_deck_spawn_global_position()
	_player.velocity = Vector3.ZERO
	if _player.state_machine != null:
		_player.state_machine.transition_to(&"Walking")
	if _map != null:
		var ws: WreckSpawner = _map.get_wreck_spawner()
		if ws != null:
			ws.force_update_streaming()
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.nav_status_teleported_area")
	refresh_readout()
	return true


func _on_radar_static_toggled(enabled: bool) -> void:
	if _syncing:
		return
	var radar_ref: BoatRadarController = _resolve_radar_controller()
	if radar_ref != null:
		radar_ref.set_debug_static_forced(enabled)
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.nav_status_radar_static", {
				"state": LocalizationManager.t("common.on" if enabled else "common.off"),
			})
	refresh_readout()


func _on_target_gizmo_toggled(enabled: bool) -> void:
	if _syncing:
		return
	if _objectives != null:
		_objectives.set_debug_target_gizmo_enabled(enabled)
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.nav_status_gizmo", {
				"state": LocalizationManager.t("common.on" if enabled else "common.off"),
			})
	refresh_readout()


func _resolve_marine_ambient() -> MarineAmbient:
	if _map != null and _map.ocean != null:
		return _map.ocean.get_node_or_null(NodePath("Ambient")) as MarineAmbient
	if _psicose != null:
		return _psicose.get_marine_ambient()
	return null


func debug_trigger_school_flee() -> void:
	var amb_ref: MarineAmbient = _resolve_marine_ambient()
	if amb_ref == null:
		return
	var origin: Vector3 = _player.global_position if _player != null else Vector3.ZERO
	amb_ref.trigger_school_flee(origin, true)
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.amb_status_flee_triggered")
	refresh_readout()


func _on_suppress_marine_toggled(enabled: bool) -> void:
	if _syncing:
		return
	var amb_ref: MarineAmbient = _resolve_marine_ambient()
	if amb_ref != null:
		amb_ref.set_marine_life_suppressed(enabled, 0.0)
		if _status_label != null:
			_status_label.text = LocalizationManager.t("debug.amb_status_suppressed", {
				"state": LocalizationManager.t("common.on" if enabled else "common.off"),
			})
	refresh_readout()


func debug_trigger_sudden_silence(duration_sec: float = 5.0) -> void:
	if _psicose == null or _psicose.get_tension_audio_controller() == null:
		return
	_psicose.get_tension_audio_controller().trigger_sudden_silence(duration_sec, true)
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.amb_status_silence", {"sec": "%.0f" % duration_sec})
	refresh_readout()


func debug_toggle_seasonal_blood_moon() -> void:
	if _objectives == null:
		return
	var cur: String = _objectives.debug_seasonal_tag_override
	var next_tag: String = "" if cur == "blood_moon" else "blood_moon"
	_objectives.set_debug_seasonal_tag_override(next_tag)
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.amb_status_seasonal_tag", {
			"tag": next_tag if not next_tag.is_empty() else LocalizationManager.t("common.none"),
		})
	refresh_readout()


func debug_finale_start_phase1() -> void:
	if _objectives == null or _objectives.get_finale_controller() == null:
		return
	_objectives.get_finale_controller().start_finale_phase1()
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.amb_status_finale_phase1")
	refresh_readout()


func debug_finale_simulate_outcome(saved_target: int) -> void:
	if _objectives == null or _objectives.get_finale_controller() == null:
		return
	var fc: FinaleController = _objectives.get_finale_controller()
	fc.simulate_phase1_resolution(saved_target)
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.amb_status_finale_resolved", {
			"outcome": fc.get_outcome_name(),
			"state": fc.get_state_name(),
		})
	refresh_readout()


func debug_finale_reset() -> void:
	if _objectives == null or _objectives.get_finale_controller() == null:
		return
	_objectives.get_finale_controller().reset_finale()
	if _status_label != null:
		_status_label.text = LocalizationManager.t("debug.amb_status_finale_reset")
	refresh_readout()


func _on_weather_changed(_new_state: WeatherSystem.WeatherState, _state_name: String) -> void:
	_update_weather_button_highlight()
	_update_rare_event_button_highlight()
	refresh_readout()


func _on_rare_event_changed(_event_type: int, _day_count: int) -> void:
	_update_rare_event_button_highlight()
	refresh_readout()


func _update_weather_button_highlight() -> void:
	if _weather == null:
		return
	var active_id: StringName = &"day"
	if _weather.night_rain_override and (_weather.current_weather == WeatherSystem.WeatherState.RAIN or _weather.current_weather == WeatherSystem.WeatherState.NIGHT):
		active_id = &"rain_night"
	elif _weather.current_weather == WeatherSystem.WeatherState.NIGHT:
		active_id = &"night"
	elif _weather.current_weather == WeatherSystem.WeatherState.RAIN:
		active_id = &"rain"

	for w_id: StringName in _weather_buttons.keys():
		var btn: Button = _weather_buttons[w_id] as Button
		if btn != null:
			btn.modulate = Color(0.55, 0.90, 0.98, 1.0) if w_id == active_id else Color(1.0, 1.0, 1.0, 0.85)


func _update_rare_event_button_highlight() -> void:
	if _weather == null:
		return
	var active_ev: int = _weather.get_active_rare_event()
	var active_id: StringName = &""
	if active_ev == WeatherSystem.RareEventType.SOLAR_ECLIPSE:
		active_id = &"solar_eclipse"
	elif active_ev == WeatherSystem.RareEventType.BLOOD_MOON:
		active_id = &"blood_moon"

	for r_id: StringName in _rare_event_buttons.keys():
		var btn: Button = _rare_event_buttons[r_id] as Button
		if btn != null:
			btn.modulate = Color(0.55, 0.90, 0.98, 1.0) if r_id == active_id else Color(1.0, 1.0, 1.0, 0.85)


func _update_time_scale_button_highlight() -> void:
	if _weather == null:
		return
	var current_scale: float = _weather.get_debug_time_scale()
	for scale_val: float in _time_scale_buttons.keys():
		var btn: Button = _time_scale_buttons[scale_val] as Button
		if btn != null:
			var is_active: bool = is_equal_approx(current_scale, scale_val)
			btn.modulate = Color(0.55, 0.90, 0.98, 1.0) if is_active else Color(1.0, 1.0, 1.0, 0.85)
