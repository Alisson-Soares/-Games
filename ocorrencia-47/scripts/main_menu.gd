extends Control

const KONAMI_SEQUENCE: Array[Key] = [
	KEY_W, KEY_W, KEY_S, KEY_S,
	KEY_A, KEY_D, KEY_A, KEY_D,
	KEY_Z, KEY_X,
]

@onready var _main_panel: Control = $CenterContainer/MainPanel
@onready var _start_button: Button = $CenterContainer/MainPanel/MainMargin/MainVBox/StartButton
@onready var _settings_button: Button = $CenterContainer/MainPanel/MainMargin/MainVBox/SettingsButton

@onready var _settings_panel: Control = $CenterContainer/SettingsPanel
@onready var _back_button: Button = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SettingsHeader/BackButton
@onready var _section_tabs: HBoxContainer = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionTabs

@onready var _controls_section: Control = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/ControlsSection
@onready var _remap_hint_label: Label = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/ControlsSection/RemapHintLabel
@onready var _controls_list: VBoxContainer = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/ControlsSection/ControlsScroll/ControlsList
@onready var _reset_controls_button: Button = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/ControlsSection/ControlsFooter/ResetControlsButton

@onready var _debug_section: Control = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection
@onready var _debug_status_label: Label = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugStatusLabel
@onready var _rope_length_label: Label = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/RopeLengthLabel
@onready var _rope_length_slider: HSlider = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/RopeLengthRow/RopeLengthSlider
@onready var _rope_length_spinbox: SpinBox = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/RopeLengthRow/RopeLengthSpinBox
@onready var _oxygen_debug_label: Label = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/OxygenDebugLabel
@onready var _oxygen_slider: HSlider = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/OxygenDebugRow/OxygenSlider
@onready var _oxygen_spinbox: SpinBox = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/OxygenDebugRow/OxygenSpinBox
@onready var _add_oxygen_button: Button = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/OxygenDebugRow/AddOxygenButton
@onready var _force_cut_check: CheckButton = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/ForceCutCheck
@onready var _mission_spinbox: SpinBox = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/MissionRow/MissionSpinBox
@onready var _predator_debug_check: CheckButton = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/PredatorDebugCheck
@onready var _weather_option: OptionButton = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/WeatherRow/WeatherOption
@onready var _cycle_weather_button: Button = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/WeatherRow/CycleWeatherButton
@onready var _fog_label: Label = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/FogLabel
@onready var _fog_slider: HSlider = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/FogRow/FogSlider
@onready var _fog_spinbox: SpinBox = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/FogRow/FogSpinBox
@onready var _seed_spinbox: SpinBox = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/SeedRow/SeedSpinBox
@onready var _random_seed_button: Button = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/SeedRow/RandomSeedButton
@onready var _regenerate_terrain_button: Button = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/SeedRow/RegenerateTerrainButton
@onready var _biome_preview_label: Label = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugScroll/DebugContent/BiomePreviewLabel
@onready var _reset_debug_button: Button = $CenterContainer/SettingsPanel/SettingsMargin/SettingsVBox/SectionContainer/DebugSection/DebugFooter/ResetDebugButton

var _settings: Node
var _sections: Dictionary = {}
var _active_section: StringName = &"controls"
var _keybind_buttons: Dictionary = {}
var _remapping_action: StringName = &""
var _konami_index: int = 0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_settings = get_node_or_null("/root/GameSettings")

	_main_panel.visible = true
	_settings_panel.visible = false

	_start_button.pressed.connect(_on_start_pressed)
	_settings_button.pressed.connect(_on_settings_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_reset_controls_button.pressed.connect(_on_reset_controls_pressed)
	_reset_debug_button.pressed.connect(_on_reset_debug_pressed)

	_register_settings_section(&"controls", "Controles", _controls_section, true)
	var debug_unlocked: bool = _settings != null and _settings.get("debug_unlocked") == true
	_register_settings_section(&"debug", "Debug", _debug_section, debug_unlocked)

	_build_controls_rows()
	_setup_debug_controls()
	_select_section(&"controls")


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	if _remapping_action != &"":
		_handle_remap_key(key_event)
		get_viewport().set_input_as_handled()
		return

	_process_konami_key(key_event)


func _register_settings_section(section_id: StringName, title: String, panel: Control, initially_visible: bool = true) -> void:
	var tab_button := Button.new()
	tab_button.text = title
	tab_button.toggle_mode = true
	tab_button.visible = initially_visible
	tab_button.pressed.connect(_select_section.bind(section_id))
	_section_tabs.add_child(tab_button)
	panel.visible = false
	_sections[section_id] = {
		"button": tab_button,
		"panel": panel,
	}


func _select_section(section_id: StringName) -> void:
	if not _sections.has(section_id):
		return
	_cancel_remap()
	_active_section = section_id
	for id_key in _sections.keys():
		var entry: Dictionary = _sections[id_key]
		var is_selected: bool = id_key == section_id
		var btn: Button = entry["button"]
		var pnl: Control = entry["panel"]
		btn.set_pressed_no_signal(is_selected)
		pnl.visible = is_selected


func _build_controls_rows() -> void:
	for child in _controls_list.get_children():
		child.queue_free()
	_keybind_buttons.clear()

	if _settings == null or not _settings.has_method("get_remappable_actions"):
		return

	var actions: Array[Dictionary] = _settings.get_remappable_actions()
	for entry in actions:
		var action: StringName = entry["action"]
		var display_name: String = entry["label"]

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 12)

		var lbl := Label.new()
		lbl.text = display_name
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(160, 34)
		btn.pressed.connect(_begin_remap.bind(action))
		row.add_child(btn)

		_controls_list.add_child(row)
		_keybind_buttons[action] = btn

	_refresh_keybind_labels()


func _refresh_keybind_labels() -> void:
	if _settings == null or not _settings.has_method("get_action_key_label"):
		return
	for action in _keybind_buttons.keys():
		var btn: Button = _keybind_buttons[action]
		btn.text = _settings.get_action_key_label(action)


func _begin_remap(action: StringName) -> void:
	_cancel_remap()
	_konami_index = 0
	_remapping_action = action
	if _keybind_buttons.has(action):
		var btn: Button = _keybind_buttons[action]
		btn.text = "Pressione uma tecla..."
		btn.release_focus()
	_remap_hint_label.text = "Pressione a nova tecla desejada (ESC cancela)."


func _cancel_remap() -> void:
	if _remapping_action == &"":
		return
	_remapping_action = &""
	_refresh_keybind_labels()
	_remap_hint_label.text = "Clique em uma tecla para remapear."


func _handle_remap_key(key_event: InputEventKey) -> void:
	var code: Key = key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
	if code == KEY_ESCAPE:
		_cancel_remap()
		return
	if code in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK]:
		return

	if _settings != null and _settings.has_method("remap_action_key"):
		_settings.remap_action_key(_remapping_action, key_event)

	_remapping_action = &""
	_refresh_keybind_labels()
	_remap_hint_label.text = "Controle atualizado! Clique em outro para alterar."


func _process_konami_key(key_event: InputEventKey) -> void:
	var code: Key = key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
	if code == KEY_NONE:
		return

	if code == KONAMI_SEQUENCE[_konami_index]:
		_konami_index += 1
		if _konami_index >= KONAMI_SEQUENCE.size():
			_konami_index = 0
			_activate_debug_mode()
	else:
		_konami_index = 1 if code == KONAMI_SEQUENCE[0] else 0


func _activate_debug_mode() -> void:
	if _settings != null and _settings.has_method("unlock_debug_mode"):
		_settings.unlock_debug_mode()

	if _sections.has(&"debug"):
		var debug_btn: Button = _sections[&"debug"]["button"]
		debug_btn.visible = true

	_main_panel.visible = false
	_settings_panel.visible = true
	_select_section(&"debug")
	_debug_status_label.text = "MODO DEBUG DESBLOQUEADO (wwssadadzx)"


func _setup_debug_controls() -> void:
	var min_len: float = 8.0
	var max_len: float = 80.0
	var current_len: float = 24.0
	if _settings != null:
		min_len = float(_settings.MIN_ROPE_LENGTH)
		max_len = float(_settings.MAX_ROPE_LENGTH)
		current_len = float(_settings.get_max_rope_length())

	_rope_length_slider.min_value = min_len
	_rope_length_slider.max_value = max_len
	_rope_length_slider.step = 1.0
	_rope_length_spinbox.min_value = min_len
	_rope_length_spinbox.max_value = max_len
	_rope_length_spinbox.step = 1.0

	_rope_length_slider.value_changed.connect(_on_rope_length_changed)
	_rope_length_spinbox.value_changed.connect(_on_rope_length_changed)
	_sync_rope_length_ui(current_len)

	var ox_min: float = 50.0
	var ox_max: float = 500.0
	var current_ox: float = 100.0
	if _settings != null:
		ox_min = float(_settings.MIN_MAX_OXYGEN)
		ox_max = float(_settings.MAX_MAX_OXYGEN)
		if _settings.has_method("get_max_oxygen"):
			current_ox = float(_settings.get_max_oxygen())

	_oxygen_slider.min_value = ox_min
	_oxygen_slider.max_value = ox_max
	_oxygen_slider.step = 10.0
	_oxygen_spinbox.min_value = ox_min
	_oxygen_spinbox.max_value = ox_max
	_oxygen_spinbox.step = 10.0

	_oxygen_slider.value_changed.connect(_on_oxygen_changed)
	_oxygen_spinbox.value_changed.connect(_on_oxygen_changed)
	_add_oxygen_button.pressed.connect(_on_add_oxygen_pressed)
	_sync_oxygen_ui(current_ox)

	var force_cut: bool = _settings != null and _settings.has_method("get_force_cut_on_dive") and _settings.get_force_cut_on_dive() == true
	_force_cut_check.set_pressed_no_signal(force_cut)
	_force_cut_check.toggled.connect(_on_force_cut_toggled)

	var mission_min: int = 1
	var mission_max: int = 10
	var current_mission: int = 1
	if _settings != null:
		mission_min = int(_settings.MIN_MISSION_NUMBER)
		mission_max = int(_settings.MAX_MISSION_NUMBER)
		if _settings.has_method("get_mission_number"):
			current_mission = int(_settings.get_mission_number())
	_mission_spinbox.min_value = mission_min
	_mission_spinbox.max_value = mission_max
	_mission_spinbox.step = 1.0
	_mission_spinbox.set_value_no_signal(float(current_mission))
	_mission_spinbox.value_changed.connect(_on_mission_changed)

	var predator_dbg: bool = _settings != null and _settings.has_method("get_predator_debug_enabled") and _settings.get_predator_debug_enabled() == true
	_predator_debug_check.set_pressed_no_signal(predator_dbg)
	_predator_debug_check.toggled.connect(_on_predator_debug_toggled)

	_weather_option.clear()
	_weather_option.add_item("Dia", 0)
	_weather_option.add_item("Noite", 1)
	_weather_option.add_item("Chuva", 2)
	var current_weather: int = 0
	if _settings != null and _settings.has_method("get_weather_mode"):
		current_weather = int(_settings.get_weather_mode())
	_weather_option.select(clampi(current_weather, 0, 2))
	_weather_option.item_selected.connect(_on_weather_selected)
	_cycle_weather_button.pressed.connect(_on_cycle_weather_pressed)

	var fog_min: float = 50.0
	var fog_max: float = 240.0
	var current_fog: float = 115.0
	if _settings != null:
		fog_min = float(_settings.MIN_FOG_DISTANCE)
		fog_max = float(_settings.MAX_FOG_DISTANCE)
		if _settings.has_method("get_fog_distance"):
			current_fog = float(_settings.get_fog_distance())
	_fog_slider.min_value = fog_min
	_fog_slider.max_value = fog_max
	_fog_slider.step = 5.0
	_fog_spinbox.min_value = fog_min
	_fog_spinbox.max_value = fog_max
	_fog_spinbox.step = 5.0
	_fog_slider.value_changed.connect(_on_fog_distance_changed)
	_fog_spinbox.value_changed.connect(_on_fog_distance_changed)
	_sync_fog_ui(current_fog)

	var seed_min: int = 0
	var seed_max: int = 999999
	var current_seed: int = 4701
	if _settings != null:
		seed_min = int(_settings.MIN_TERRAIN_SEED)
		seed_max = int(_settings.MAX_TERRAIN_SEED)
		if _settings.has_method("get_terrain_seed"):
			current_seed = int(_settings.get_terrain_seed())

	_seed_spinbox.min_value = seed_min
	_seed_spinbox.max_value = seed_max
	_seed_spinbox.step = 1.0
	_seed_spinbox.value_changed.connect(_on_seed_changed)
	_random_seed_button.pressed.connect(_on_random_seed_pressed)
	_regenerate_terrain_button.pressed.connect(_on_regenerate_terrain_pressed)
	_sync_seed_ui(current_seed)


func _on_rope_length_changed(new_value: float) -> void:
	if _settings != null and _settings.has_method("set_max_rope_length"):
		_settings.set_max_rope_length(new_value)
		_sync_rope_length_ui(_settings.get_max_rope_length())
	else:
		_sync_rope_length_ui(new_value)


func _sync_rope_length_ui(length_val: float) -> void:
	_rope_length_slider.set_value_no_signal(length_val)
	_rope_length_spinbox.set_value_no_signal(length_val)
	var rest_est: float = length_val * (16.0 / 24.0)
	var stretch_est: float = length_val - rest_est
	_rope_length_label.text = "Tamanho máximo da corda: %.1f m (folga: %.1f m | elástico: +%.1f m)" % [
		length_val, rest_est, stretch_est
	]


func _on_start_pressed() -> void:
	_cancel_remap()
	var scene_path: String = "res://main.tscn"
	if _settings != null:
		scene_path = str(_settings.GAME_SCENE_PATH)
	get_tree().change_scene_to_file(scene_path)


func _on_settings_pressed() -> void:
	_main_panel.visible = false
	_settings_panel.visible = true
	_select_section(&"controls")


func _on_back_pressed() -> void:
	_cancel_remap()
	_settings_panel.visible = false
	_main_panel.visible = true


func _on_reset_controls_pressed() -> void:
	_cancel_remap()
	if _settings != null and _settings.has_method("reset_default_bindings"):
		_settings.reset_default_bindings()
	_refresh_keybind_labels()
	_remap_hint_label.text = "Controles restaurados para o padrão."


func _on_reset_debug_pressed() -> void:
	if _settings != null and _settings.has_method("reset_debug_settings"):
		_settings.reset_debug_settings()
		_sync_rope_length_ui(_settings.get_max_rope_length())
		if _settings.has_method("get_max_oxygen"):
			_sync_oxygen_ui(float(_settings.get_max_oxygen()))
		if _settings.has_method("get_force_cut_on_dive"):
			_force_cut_check.set_pressed_no_signal(_settings.get_force_cut_on_dive() == true)
		if _settings.has_method("get_mission_number"):
			_mission_spinbox.set_value_no_signal(float(_settings.get_mission_number()))
		if _settings.has_method("get_predator_debug_enabled"):
			_predator_debug_check.set_pressed_no_signal(_settings.get_predator_debug_enabled() == true)
		if _settings.has_method("get_weather_mode"):
			_weather_option.select(clampi(int(_settings.get_weather_mode()), 0, 2))
		if _settings.has_method("get_fog_distance"):
			_sync_fog_ui(float(_settings.get_fog_distance()))
		if _settings.has_method("get_terrain_seed"):
			_sync_seed_ui(int(_settings.get_terrain_seed()))
		_debug_status_label.text = "MODO DEBUG ATIVO — Padrões restaurados."


func _on_force_cut_toggled(toggled_on: bool) -> void:
	if _settings != null and _settings.has_method("set_force_cut_on_dive"):
		_settings.set_force_cut_on_dive(toggled_on)
	_debug_status_label.text = "Corte forçado ao mergulhar: %s" % ("LIGADO" if toggled_on else "DESLIGADO")


func _on_mission_changed(new_value: float) -> void:
	var mission_num: int = int(roundf(new_value))
	if _settings != null and _settings.has_method("set_mission_number"):
		_settings.set_mission_number(mission_num)
	var predator_on: bool = mission_num >= 3 or (_settings != null and _settings.has_method("get_predator_debug_enabled") and _settings.get_predator_debug_enabled() == true)
	_debug_status_label.text = "Missão %d selecionada (%s)." % [
		mission_num,
		"Rastros do predador ativos" if predator_on else "Sem rastros automáticos (< Missão 3)",
	]


func _on_predator_debug_toggled(toggled_on: bool) -> void:
	if _settings != null and _settings.has_method("set_predator_debug_enabled"):
		_settings.set_predator_debug_enabled(toggled_on)
	_debug_status_label.text = "Simulação de rastros do predador: %s (F8: rastro | F9: cardume)" % ("LIGADA" if toggled_on else "DESLIGADA")


func _on_weather_selected(index: int) -> void:
	if _settings != null and _settings.has_method("set_weather_mode"):
		_settings.set_weather_mode(index)
	var label: String = _weather_option.get_item_text(index)
	_debug_status_label.text = "Clima inicial: %s (F3: painel | F6: trocar em jogo)." % label


func _on_cycle_weather_pressed() -> void:
	var next_mode: int = 0
	if _settings != null and _settings.has_method("cycle_weather_mode"):
		next_mode = int(_settings.cycle_weather_mode())
	_weather_option.select(clampi(next_mode, 0, 2))
	var label: String = _weather_option.get_item_text(clampi(next_mode, 0, 2))
	_debug_status_label.text = "Clima alternado para: %s (F3: painel | F6: trocar em jogo)." % label


func _on_fog_distance_changed(new_value: float) -> void:
	if _settings != null and _settings.has_method("set_fog_distance"):
		_settings.set_fog_distance(new_value)
		_sync_fog_ui(float(_settings.get_fog_distance()))
	else:
		_sync_fog_ui(new_value)


func _sync_fog_ui(dist_val: float) -> void:
	_fog_slider.set_value_no_signal(dist_val)
	_fog_spinbox.set_value_no_signal(dist_val)
	_fog_label.text = "Névoa / Distância de visão: %d m (-/+ em jogo)" % int(roundf(dist_val))


func _on_oxygen_changed(new_value: float) -> void:
	if _settings != null and _settings.has_method("set_max_oxygen"):
		_settings.set_max_oxygen(new_value)
		_sync_oxygen_ui(float(_settings.get_max_oxygen()))
	else:
		_sync_oxygen_ui(new_value)


func _on_add_oxygen_pressed() -> void:
	var new_ox: float = 150.0
	if _settings != null:
		var step: float = float(_settings.DEBUG_OXYGEN_STEP)
		if _settings.has_method("add_max_oxygen"):
			new_ox = float(_settings.add_max_oxygen(step))
		if _settings.has_method("request_add_oxygen"):
			_settings.request_add_oxygen(step)
	_sync_oxygen_ui(new_ox)
	_debug_status_label.text = "Oxigênio máximo aumentado para %d O2." % int(roundf(new_ox))


func _sync_oxygen_ui(ox_val: float) -> void:
	_oxygen_slider.set_value_no_signal(ox_val)
	_oxygen_spinbox.set_value_no_signal(ox_val)
	_oxygen_debug_label.text = "Oxigênio máximo (O2): %d" % int(roundf(ox_val))


func _on_seed_changed(new_value: float) -> void:
	var new_seed: int = int(roundf(new_value))
	if _settings != null and _settings.has_method("set_terrain_seed"):
		_settings.set_terrain_seed(new_seed)
		new_seed = int(_settings.get_terrain_seed())
	_sync_seed_ui(new_seed)


func _on_random_seed_pressed() -> void:
	var new_seed: int = 4701
	if _settings != null and _settings.has_method("randomize_terrain_seed"):
		new_seed = int(_settings.randomize_terrain_seed())
	_sync_seed_ui(new_seed)
	_debug_status_label.text = "Nova seed sorteada (%d). Clique Iniciar para testar." % new_seed


func _on_regenerate_terrain_pressed() -> void:
	var seed_val: int = int(roundf(_seed_spinbox.value))
	if _settings != null and _settings.has_method("request_terrain_regenerate"):
		_settings.request_terrain_regenerate(seed_val)
	_sync_seed_ui(seed_val)
	_debug_status_label.text = "Terreno pronto para regenerar com Seed %d." % seed_val


func _sync_seed_ui(seed_val: int) -> void:
	_seed_spinbox.set_value_no_signal(float(seed_val))
	var ratios: Dictionary = ProceduralSeabed.compute_biome_ratios_for_seed(seed_val)
	_biome_preview_label.text = "Biomas (100%%): Rasas %.1f%% | Oceânicas %.1f%% | Abissais %.1f%%" % [
		float(ratios["shallow"]) * 100.0,
		float(ratios["oceanic"]) * 100.0,
		float(ratios["abyssal"]) * 100.0,
	]
