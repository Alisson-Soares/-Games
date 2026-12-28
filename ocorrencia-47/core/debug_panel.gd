class_name DebugPanel
extends VBoxContainer
## Painel de Debug migrado para dentro do Menu de Escolhas (revelado via wwssadadzx).

var _weather: WeatherSystem = null
var _player: Player = null
var _map: MapController = null
var _psicose: PsicoseManager = null
var _settings: GameSettings = null

var _header_label: Label = null
var _stats_header: Label = null
var _stats_label: Label = null
var _dredge_label: Label = null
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
var _weather_header: Label = null
var _weather_buttons: Dictionary = {}
var _rare_events_header: Label = null
var _rare_events_label: Label = null
var _rare_event_buttons: Dictionary = {}
var _clear_rare_event_btn: Button = null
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
	target_settings: GameSettings = null
) -> void:
	_weather = target_weather
	_player = target_player
	_map = target_map
	_psicose = target_psicose
	_settings = target_settings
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
	if _weather_header != null:
		_weather_header.text = LocalizationManager.t("debug.weather_header")
	for w_id: StringName in _weather_buttons.keys():
		var w_btn: Button = _weather_buttons[w_id] as Button
		if w_btn != null:
			w_btn.text = LocalizationManager.t("debug.weather.%s" % String(w_id))
	if _rare_events_header != null:
		_rare_events_header.text = LocalizationManager.t("debug.rare_events_header")
	for r_id: StringName in _rare_event_buttons.keys():
		var r_btn: Button = _rare_event_buttons[r_id] as Button
		if r_btn != null:
			r_btn.text = LocalizationManager.t("debug.rare_events.%s" % String(r_id))
	if _clear_rare_event_btn != null:
		_clear_rare_event_btn.text = LocalizationManager.t("debug.rare_events.clear")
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
	_syncing = false
	_update_weather_button_highlight()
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
		var hour_val: float = _weather.get_hour_24()
		var hh: int = int(floor(hour_val)) % 24
		var mm: int = int(floor((hour_val - floor(hour_val)) * 60.0)) % 60
		var solar_min: int = _weather.cycle_data.solar_eclipse_min_cooldown_days if _weather.cycle_data != null else 45
		var blood_min: int = _weather.cycle_data.blood_moon_min_cooldown_days if _weather.cycle_data != null else 45
		_rare_events_label.text = LocalizationManager.t("debug.rare_events_readout", {
			"active": LocalizationManager.t(ev_key),
			"weight": ev_weight_pct,
			"day": _weather.get_day_count(),
			"hour": "%02d:%02d" % [hh, mm],
			"solar_cd": _weather.get_days_since_last_solar_eclipse(),
			"solar_min": solar_min,
			"blood_cd": _weather.get_days_since_last_blood_moon(),
			"blood_min": blood_min,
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
