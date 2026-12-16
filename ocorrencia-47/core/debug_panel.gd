class_name DebugPanel
extends VBoxContainer
## Painel de Debug migrado para dentro do Menu de Escolhas (revelado via wwssadadzx).

var _weather: WeatherSystem = null
var _player: Player = null
var _map: MapController = null
var _psicose: PsicoseManager = null
var _settings: GameSettings = null

var _stats_label: Label = null
var _fear_label: Label = null
var _psychosis_label: Label = null
var _items_label: Label = null
var _status_label: Label = null

var _rope_slider: HSlider = null
var _rope_value_label: Label = null
var _oxygen_slider: HSlider = null
var _oxygen_value_label: Label = null
var _unlimited_o2_check: CheckButton = null
var _weather_buttons: Dictionary = {}
var _syncing: bool = false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	_build_ui()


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
	sync_controls_from_systems()
	refresh_readout()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	refresh_readout()


func _build_ui() -> void:
	var header := Label.new()
	header.text = "DEBUG — FERRAMENTAS DE INSPEÇÃO E TESTE (wwssadadzx)"
	header.add_theme_font_size_override("font_size", 15)
	header.add_theme_color_override("font_color", Color(0.58, 0.90, 0.96, 1.0))
	add_child(header)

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
	var stats_header := Label.new()
	stats_header.text = "Estatísticas em Tempo Real"
	stats_header.add_theme_font_size_override("font_size", 14)
	stats_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(stats_header)

	_stats_label = Label.new()
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_label.add_theme_font_size_override("font_size", 12)
	_stats_label.add_theme_color_override("font_color", Color(0.78, 0.85, 0.91, 1.0))
	content.add_child(_stats_label)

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
	var gear_header := Label.new()
	gear_header.text = "Corda e Oxigênio"
	gear_header.add_theme_font_size_override("font_size", 14)
	gear_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(gear_header)

	var rope_row := HBoxContainer.new()
	rope_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rope_row.add_theme_constant_override("separation", 10)
	content.add_child(rope_row)

	var rope_lbl := Label.new()
	rope_lbl.text = "Tamanho da Corda"
	rope_lbl.custom_minimum_size = Vector2(145, 0)
	rope_lbl.add_theme_font_size_override("font_size", 13)
	rope_row.add_child(rope_lbl)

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
	_rope_value_label.text = "25 m"
	_rope_value_label.custom_minimum_size = Vector2(58, 0)
	_rope_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rope_row.add_child(_rope_value_label)

	var o2_row := HBoxContainer.new()
	o2_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o2_row.add_theme_constant_override("separation", 10)
	content.add_child(o2_row)

	var o2_lbl := Label.new()
	o2_lbl.text = "Total de Oxigênio"
	o2_lbl.custom_minimum_size = Vector2(145, 0)
	o2_lbl.add_theme_font_size_override("font_size", 13)
	o2_row.add_child(o2_lbl)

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

	var refill_btn := Button.new()
	refill_btn.text = "Recarregar O2 (100%)"
	refill_btn.focus_mode = Control.FOCUS_NONE
	refill_btn.pressed.connect(refill_oxygen)
	o2_actions.add_child(refill_btn)

	_unlimited_o2_check = CheckButton.new()
	_unlimited_o2_check.text = "Oxigênio Infinito"
	_unlimited_o2_check.focus_mode = Control.FOCUS_NONE
	_unlimited_o2_check.toggled.connect(_on_unlimited_o2_toggled)
	o2_actions.add_child(_unlimited_o2_check)

	# --- Trocar Clima ---
	var weather_header := Label.new()
	weather_header.text = "Trocar de Clima"
	weather_header.add_theme_font_size_override("font_size", 14)
	weather_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(weather_header)

	var weather_row := HFlowContainer.new()
	weather_row.add_theme_constant_override("h_separation", 8)
	weather_row.add_theme_constant_override("v_separation", 6)
	content.add_child(weather_row)

	var w_defs: Array[Dictionary] = [
		{"id": &"day", "label": "Dia"},
		{"id": &"night", "label": "Noite"},
		{"id": &"rain", "label": "Chuva"},
		{"id": &"rain_night", "label": "Chuva + Noite"},
	]
	for w_def: Dictionary in w_defs:
		var w_id: StringName = w_def["id"]
		var btn := Button.new()
		btn.text = String(w_def["label"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(select_weather_preset.bind(w_id))
		weather_row.add_child(btn)
		_weather_buttons[w_id] = btn

	# --- Ativar Psicose e Medo ---
	var psy_header := Label.new()
	psy_header.text = "Medo e Opções de Psicose (Níveis 1–6)"
	psy_header.add_theme_font_size_override("font_size", 14)
	psy_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(psy_header)

	var psy_grid := HFlowContainer.new()
	psy_grid.add_theme_constant_override("h_separation", 8)
	psy_grid.add_theme_constant_override("v_separation", 6)
	content.add_child(psy_grid)

	var psy_defs: Array[Dictionary] = [
		{"lvl": 1, "label": "1: Vida Marinha"},
		{"lvl": 2, "label": "2: Visibilidade"},
		{"lvl": 3, "label": "3: Sons"},
		{"lvl": 4, "label": "4: Vultos"},
		{"lvl": 5, "label": "5: Oxigênio+"},
		{"lvl": 6, "label": "6: Corte Cabo"},
	]
	for p_def: Dictionary in psy_defs:
		var lvl: int = int(p_def["lvl"])
		var btn := Button.new()
		btn.text = String(p_def["label"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(trigger_psychosis_level.bind(lvl))
		psy_grid.add_child(btn)

	var util_row := HFlowContainer.new()
	util_row.add_theme_constant_override("h_separation", 8)
	util_row.add_theme_constant_override("v_separation", 6)
	content.add_child(util_row)

	var auto_psy_btn := Button.new()
	auto_psy_btn.text = "Disparar Próxima Psicose"
	auto_psy_btn.focus_mode = Control.FOCUS_NONE
	auto_psy_btn.pressed.connect(trigger_psychosis_level.bind(0))
	util_row.add_child(auto_psy_btn)

	var fear_plus_btn := Button.new()
	fear_plus_btn.text = "+20% Medo"
	fear_plus_btn.focus_mode = Control.FOCUS_NONE
	fear_plus_btn.pressed.connect(_on_add_fear_pressed)
	util_row.add_child(fear_plus_btn)

	var prep6_btn := Button.new()
	prep6_btn.text = "Preparar Nível 6 (5/5 + 95%)"
	prep6_btn.focus_mode = Control.FOCUS_NONE
	prep6_btn.pressed.connect(prepare_level6_prerequisites)
	util_row.add_child(prep6_btn)

	var reset_btn := Button.new()
	reset_btn.text = "Reset Medo / Psicose"
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.pressed.connect(_on_reset_psychosis_pressed)
	util_row.add_child(reset_btn)

	# --- Hotbar e Itens (Teste) ---
	var items_header := Label.new()
	items_header.text = "Hotbar e Itens (Teste)"
	items_header.add_theme_font_size_override("font_size", 14)
	items_header.add_theme_color_override("font_color", Color(0.84, 0.91, 0.96, 1.0))
	content.add_child(items_header)

	_items_label = Label.new()
	_items_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_items_label.add_theme_font_size_override("font_size", 12)
	_items_label.add_theme_color_override("font_color", Color(0.76, 0.90, 0.94, 1.0))
	content.add_child(_items_label)

	var items_row := HFlowContainer.new()
	items_row.add_theme_constant_override("h_separation", 8)
	items_row.add_theme_constant_override("v_separation", 6)
	content.add_child(items_row)

	var clear_cd_btn := Button.new()
	clear_cd_btn.text = "Zerar Cooldowns (Itens)"
	clear_cd_btn.focus_mode = Control.FOCUS_NONE
	clear_cd_btn.pressed.connect(_on_reset_item_cooldowns_pressed)
	items_row.add_child(clear_cd_btn)

	var restore_items_btn := Button.new()
	restore_items_btn.text = "Restaurar Itens Iniciais"
	restore_items_btn.focus_mode = Control.FOCUS_NONE
	restore_items_btn.pressed.connect(_on_restore_initial_items_pressed)
	items_row.add_child(restore_items_btn)

	_status_label = Label.new()
	_status_label.text = ""
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", Color(0.65, 0.84, 0.90, 0.95))
	add_child(_status_label)


func sync_controls_from_systems() -> void:
	_syncing = true
	if _player != null and _player.tether_cable != null and _rope_slider != null:
		var r_len: float = _player.tether_cable.get_max_length()
		_rope_slider.value = r_len
		if _rope_value_label != null:
			_rope_value_label.text = "%.0f m" % r_len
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


func refresh_readout() -> void:
	if _stats_label == null:
		return

	var fps: int = int(Engine.get_frames_per_second())
	var weather_name: String = _weather.get_weather_name() if _weather != null else "Dia"
	var atmo_text: String = "Superfície"
	if _weather != null and _weather.water_atmosphere != null and _weather.water_atmosphere.is_underwater():
		atmo_text = "Submerso (%.1fm)" % _weather.water_atmosphere.get_submersion_depth()
	var seed_text: String = str(_map.get_world_seed()) if _map != null else "-"

	var state_text: String = "-"
	var biome_text: String = "-"
	var o2_text: String = "-"
	var rope_text: String = "-"

	if _player != null and is_instance_valid(_player):
		if _player.state_machine != null and _player.state_machine.current_state != null:
			state_text = String(_player.state_machine.current_state.name)
		if _player.ocean != null and _player.ocean.has_method(&"get_biome_name_at"):
			biome_text = _player.ocean.get_biome_name_at(_player.global_position.x, _player.global_position.z)
		if _player.oxygen_system != null:
			o2_text = "%.0f/%.0f" % [_player.oxygen_system.current_oxygen, _player.oxygen_system.max_oxygen]
		if _player.tether_cable != null:
			var rope_suffix: String = ""
			if _player.tether_cable.is_winching_heavy_target():
				rope_suffix = " (Içando)"
			elif _player.tether_cable.is_attached_to_heavy_target():
				rope_suffix = " (Alvo)"
			rope_text = "%.1f/%.0fm%s" % [
				_player.tether_cable.get_current_length(),
				_player.tether_cable.get_max_length(),
				rope_suffix,
			]

	_stats_label.text = "FPS: %d | Clima: %s | %s | Seed: %s\nEstado: %s | Bioma: %s | O2: %s | Corda: %s" % [
		fps,
		weather_name,
		atmo_text,
		seed_text,
		state_text,
		biome_text,
		o2_text,
		rope_text,
	]

	if _psicose != null and _fear_label != null and _psychosis_label != null:
		var snap: Dictionary = _psicose.get_debug_snapshot()
		var f_data: Dictionary = snap.get("fear_data", {}) as Dictionary
		var fear_val: float = float(f_data.get("fear", 0.0))
		var net_rate: float = float(f_data.get("net_rate", 0.0))
		var profile_str: String = str(f_data.get("climate_profile", "cloudy"))
		var depth_val: float = float(f_data.get("submerged_depth", 0.0))
		var reasons: PackedStringArray = f_data.get("relief_reasons", PackedStringArray()) as PackedStringArray
		var relief_str: String = ", ".join(reasons) if not reasons.is_empty() else "nenhum"
		_fear_label.text = "Medo (invisível): %.1f%% (%+.2f%%/s | %s | %.1fm | Alívio: %s)" % [
			fear_val,
			net_rate,
			profile_str,
			depth_val,
			relief_str,
		]
		var active_psy: String = str(snap.get("active_psychosis", "Nenhuma"))
		var cd: float = float(snap.get("cooldown_left", 0.0))
		var prereq_cnt: int = int(snap.get("prereq_count", 0))
		var cut_done: bool = bool(snap.get("cable_cut_done", false))
		_psychosis_label.text = "Psicose: %s | Prereq: %d/5 | CD: %.1fs | Corte: %s" % [
			active_psy,
			prereq_cnt,
			cd,
			"Sim" if cut_done else "Não",
		]

	if _items_label != null and _player != null and _player.item_controller != null:
		var item_snap: Dictionary = _player.item_controller.get_debug_snapshot()
		var flash_str: String = "ON" if bool(item_snap.get("flashlight_on", false)) else "OFF"
		var calm_pts: float = float(item_snap.get("calmative_remaining_points", 0.0))
		var calm_t: float = float(item_snap.get("calmative_time_left", 0.0))
		var caf_spd: float = float(item_snap.get("caffeine_speed_left", 0.0))
		var caf_rep: float = float(item_snap.get("caffeine_repeat_elapsed", -1.0))
		var caf_vis: float = float(item_snap.get("caffeine_vision_penalty_left", 0.0))
		var rep_str: String = ("%.0fs" % caf_rep) if caf_rep >= 0.0 else "-"
		_items_label.text = "Lanterna: %s | Calmante: -%.1f pts (%.0fs) | Cafeína Vel+: %.0fs | Janela 5m: %s | Visão-: %.0fs" % [
			flash_str,
			calm_pts,
			calm_t,
			caf_spd,
			rep_str,
			caf_vis,
		]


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
			_status_label.text = "Oxigênio recarregado para 100%."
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
	refresh_readout()


func trigger_psychosis_level(level: int) -> int:
	if _psicose == null:
		return 0
	var forced: PsicoseManager.PsychosisType = level as PsicoseManager.PsychosisType
	var triggered: PsicoseManager.PsychosisType = _psicose.force_trigger_psychosis(forced)
	if _status_label != null:
		if triggered == PsicoseManager.PsychosisType.NONE and level == int(PsicoseManager.PsychosisType.CABLE_CUT):
			_status_label.text = "Nível 6 exige 1–5 ocorridos, medo >90% (ou >30% missão) e estar conectado ao cabo."
		else:
			_status_label.text = "Psicose ativada: nível %d." % int(triggered)
	refresh_readout()
	return int(triggered)


func prepare_level6_prerequisites() -> void:
	if _psicose == null:
		return
	for lvl: int in [1, 2, 3, 4, 5]:
		_psicose.force_trigger_psychosis(lvl as PsicoseManager.PsychosisType)
	_psicose.set_fear(95.0)
	if _status_label != null:
		_status_label.text = "Pré-requisitos 1–5 marcados e medo em 95%. Pronto para testar Nível 6."
	refresh_readout()


func _apply_rope_length(new_len: float) -> void:
	if _rope_value_label != null:
		_rope_value_label.text = "%.0f m" % new_len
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
			_status_label.text = "Medo aumentado em +20%."
	refresh_readout()


func _on_reset_psychosis_pressed() -> void:
	if _psicose != null:
		_psicose.reset_fear_and_psychosis()
		if _status_label != null:
			_status_label.text = "Medo e estados de psicose reiniciados."
	refresh_readout()


func _on_reset_item_cooldowns_pressed() -> void:
	if _player != null and _player.item_controller != null:
		_player.item_controller.reset_all_cooldowns()
		if _status_label != null:
			_status_label.text = "Cooldowns dos itens zerados."
	refresh_readout()


func _on_restore_initial_items_pressed() -> void:
	if _player != null and _player.item_controller != null:
		_player.item_controller.restore_initial_items()
		if _status_label != null:
			_status_label.text = "Itens iniciais da hotbar restaurados."
	refresh_readout()


func _on_weather_changed(_new_state: WeatherSystem.WeatherState, _state_name: String) -> void:
	_update_weather_button_highlight()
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
