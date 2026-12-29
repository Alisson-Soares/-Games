class_name MenuManager
extends CanvasLayer
## Gerenciador central dos menus responsivos (Inicial, Pausa, Escolhas) e Debug via Konami Code (wwssadadzx).

enum Screen {
	IN_GAME = 0,
	MAIN_MENU = 1,
	PAUSE_MENU = 2,
	CHOICES_MENU = 3,
}

enum ChoicesTab {
	CONTROLS = 0,
	VIDEO = 1,
	AUDIO = 2,
	METRICS = 3,
	DEBUG = 4,
}

const KONAMI_CODE: String = "wwssadadzx"

const SETTINGS_SCRIPT := preload("res://core/game_settings.gd")
const CONTROLS_MENU_SCRIPT := preload("res://hud/menus/controls_menu.gd")
const VIDEO_MENU_SCRIPT := preload("res://hud/menus/video_menu.gd")
const AUDIO_MENU_SCRIPT := preload("res://hud/menus/audio_menu.gd")
const METRICS_MENU_SCRIPT := preload("res://hud/menus/metrics_menu.gd")
const DEBUG_PANEL_SCRIPT := preload("res://core/debug_panel.gd")

signal screen_changed(new_screen: Screen)
signal debug_tab_revealed()

var active_screen: Screen = Screen.MAIN_MENU
var active_tab: ChoicesTab = ChoicesTab.CONTROLS
var _return_screen: Screen = Screen.MAIN_MENU

var _settings: Node = null
var _player: Player = null
var _weather: WeatherSystem = null
var _map: MapController = null
var _psicose: PsicoseManager = null
var _hud: HUDController = null

var _konami_buffer: String = ""
var _debug_unlocked: bool = false

var _root_control: Control = null
var _backdrop: ColorRect = null
var _center_shell: CenterContainer = null
var _panel_box: PanelContainer = null

var _main_view: VBoxContainer = null
var _pause_view: VBoxContainer = null
var _choices_view: VBoxContainer = null

var _tab_buttons: Dictionary = {}
var _controls_menu: VBoxContainer = null
var _video_menu: VBoxContainer = null
var _audio_menu: VBoxContainer = null
var _metrics_menu: VBoxContainer = null
var _debug_panel: VBoxContainer = null

var _main_title: Label = null
var _main_subtitle: Label = null
var _btn_play: Button = null
var _btn_main_choices: Button = null
var _btn_main_quit: Button = null
var _language_label: Label = null
var _language_option: OptionButton = null

var _pause_title: Label = null
var _btn_resume: Button = null
var _btn_pause_choices: Button = null
var _btn_back_to_main: Button = null
var _btn_pause_quit: Button = null

var _choices_title: Label = null
var _btn_choices_back: Button = null


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	LocalizationManager.connect_language_changed(_on_language_changed)
	_apply_localized_texts()
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_update_responsive_layout):
		vp.size_changed.connect(_update_responsive_layout)
	_update_responsive_layout()


func _exit_tree() -> void:
	LocalizationManager.disconnect_language_changed(_on_language_changed)


func bind_systems(
	target_settings: Node,
	target_player: Player,
	target_weather: WeatherSystem,
	target_map: MapController,
	target_psicose: PsicoseManager,
	target_hud: HUDController,
	target_economy: EconomyManager = null,
	target_objectives: ObjectivesManager = null
) -> void:
	_settings = target_settings
	_player = target_player
	_weather = target_weather
	_map = target_map
	_psicose = target_psicose
	_hud = target_hud

	if _controls_menu != null:
		_controls_menu.call(&"bind_settings", _settings)
	if _video_menu != null:
		_video_menu.call(&"bind_settings", _settings)
	if _audio_menu != null:
		_audio_menu.call(&"bind_settings", _settings)
	if _metrics_menu != null:
		_metrics_menu.call(&"bind_settings", _settings)
	if _debug_panel != null:
		_debug_panel.call(&"bind_systems", _weather, _player, _map, _psicose, _settings, target_economy, target_objectives, _hud)
	_refresh_language_selector()
	_apply_localized_texts()


func _build_ui() -> void:
	_root_control = Control.new()
	_root_control.name = "MenuRoot"
	_root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_control.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root_control)

	_backdrop = ColorRect.new()
	_backdrop.name = "MenuBackdrop"
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.015, 0.03, 0.055, 0.56)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_root_control.add_child(_backdrop)

	_center_shell = CenterContainer.new()
	_center_shell.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center_shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_control.add_child(_center_shell)

	_panel_box = PanelContainer.new()
	_panel_box.name = "MenuPanel"
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.058, 0.088, 0.90)
	panel_style.border_width_left = 1
	panel_style.border_width_top = 1
	panel_style.border_width_right = 1
	panel_style.border_width_bottom = 1
	panel_style.border_color = Color(0.26, 0.40, 0.50, 0.78)
	panel_style.corner_radius_top_left = 6
	panel_style.corner_radius_top_right = 6
	panel_style.corner_radius_bottom_right = 6
	panel_style.corner_radius_bottom_left = 6
	_panel_box.add_theme_stylebox_override(&"panel", panel_style)
	_center_shell.add_child(_panel_box)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override(&"margin_left", 24)
	margin.add_theme_constant_override(&"margin_right", 24)
	margin.add_theme_constant_override(&"margin_top", 22)
	margin.add_theme_constant_override(&"margin_bottom", 22)
	_panel_box.add_child(margin)

	var views_holder := VBoxContainer.new()
	views_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	views_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(views_holder)

	_build_main_menu_view(views_holder)
	_build_pause_menu_view(views_holder)
	_build_choices_menu_view(views_holder)


func _build_main_menu_view(parent: Control) -> void:
	_main_view = VBoxContainer.new()
	_main_view.name = "MainMenuView"
	_main_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main_view.alignment = BoxContainer.ALIGNMENT_CENTER
	_main_view.add_theme_constant_override("separation", 14)
	parent.add_child(_main_view)

	_main_title = Label.new()
	_main_title.text = LocalizationManager.t("menu.main.title")
	_main_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_main_title.add_theme_font_size_override("font_size", 32)
	_main_title.add_theme_color_override("font_color", Color(0.88, 0.94, 0.98, 1.0))
	_main_view.add_child(_main_title)

	_main_subtitle = Label.new()
	_main_subtitle.text = LocalizationManager.t("menu.main.subtitle")
	_main_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_main_subtitle.add_theme_font_size_override("font_size", 14)
	_main_subtitle.add_theme_color_override("font_color", Color(0.62, 0.74, 0.84, 0.92))
	_main_view.add_child(_main_subtitle)

	var btn_col := VBoxContainer.new()
	btn_col.custom_minimum_size = Vector2(280, 0)
	btn_col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_col.add_theme_constant_override("separation", 10)
	_main_view.add_child(btn_col)

	_btn_play = _make_menu_button(LocalizationManager.t("menu.main.play"))
	_btn_play.name = "BtnPlay"
	_btn_play.pressed.connect(start_game)
	btn_col.add_child(_btn_play)

	_btn_main_choices = _make_menu_button(LocalizationManager.t("menu.main.choices"))
	_btn_main_choices.name = "BtnMainChoices"
	_btn_main_choices.pressed.connect(open_choices_menu.bind(Screen.MAIN_MENU))
	btn_col.add_child(_btn_main_choices)

	_btn_main_quit = _make_menu_button(LocalizationManager.t("menu.main.quit"))
	_btn_main_quit.name = "BtnMainQuit"
	_btn_main_quit.pressed.connect(_quit_game)
	btn_col.add_child(_btn_main_quit)

	# Seletor de idioma restrito exclusivamente à tela inicial.
	var lang_row := HBoxContainer.new()
	lang_row.name = "LanguageSelectorRow"
	lang_row.custom_minimum_size = Vector2(280, 0)
	lang_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lang_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lang_row.add_theme_constant_override("separation", 10)
	_main_view.add_child(lang_row)

	_language_label = Label.new()
	_language_label.name = "LanguageLabel"
	_language_label.text = LocalizationManager.t("menu.main.language_label")
	_language_label.add_theme_font_size_override("font_size", 13)
	_language_label.add_theme_color_override("font_color", Color(0.76, 0.85, 0.93, 0.95))
	lang_row.add_child(_language_label)

	_language_option = OptionButton.new()
	_language_option.name = "LanguageOptionButton"
	_language_option.custom_minimum_size = Vector2(180, 32)
	_language_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_language_option.focus_mode = Control.FOCUS_NONE
	_language_option.item_selected.connect(_on_language_selected)
	lang_row.add_child(_language_option)
	_refresh_language_selector()


func _build_pause_menu_view(parent: Control) -> void:
	_pause_view = VBoxContainer.new()
	_pause_view.name = "PauseMenuView"
	_pause_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pause_view.alignment = BoxContainer.ALIGNMENT_CENTER
	_pause_view.add_theme_constant_override("separation", 14)
	parent.add_child(_pause_view)

	_pause_title = Label.new()
	_pause_title.text = LocalizationManager.t("menu.pause.title")
	_pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_title.add_theme_font_size_override("font_size", 26)
	_pause_title.add_theme_color_override("font_color", Color(0.88, 0.94, 0.98, 1.0))
	_pause_view.add_child(_pause_title)

	var btn_col := VBoxContainer.new()
	btn_col.custom_minimum_size = Vector2(280, 0)
	btn_col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_col.add_theme_constant_override("separation", 10)
	_pause_view.add_child(btn_col)

	_btn_resume = _make_menu_button(LocalizationManager.t("menu.pause.resume"))
	_btn_resume.name = "BtnResume"
	_btn_resume.pressed.connect(resume_game)
	btn_col.add_child(_btn_resume)

	_btn_pause_choices = _make_menu_button(LocalizationManager.t("menu.pause.choices"))
	_btn_pause_choices.name = "BtnPauseChoices"
	_btn_pause_choices.pressed.connect(open_choices_menu.bind(Screen.PAUSE_MENU))
	btn_col.add_child(_btn_pause_choices)

	_btn_back_to_main = _make_menu_button(LocalizationManager.t("menu.pause.back_to_main"))
	_btn_back_to_main.name = "BtnBackToMain"
	_btn_back_to_main.pressed.connect(open_main_menu)
	btn_col.add_child(_btn_back_to_main)

	_btn_pause_quit = _make_menu_button(LocalizationManager.t("menu.pause.quit"))
	_btn_pause_quit.name = "BtnPauseQuit"
	_btn_pause_quit.pressed.connect(_quit_game)
	btn_col.add_child(_btn_pause_quit)


func _build_choices_menu_view(parent: Control) -> void:
	_choices_view = VBoxContainer.new()
	_choices_view.name = "ChoicesMenuView"
	_choices_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choices_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_choices_view.add_theme_constant_override("separation", 12)
	parent.add_child(_choices_view)

	var top_bar := HBoxContainer.new()
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_theme_constant_override("separation", 10)
	_choices_view.add_child(top_bar)

	_choices_title = Label.new()
	_choices_title.text = LocalizationManager.t("menu.choices.title")
	_choices_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choices_title.add_theme_font_size_override("font_size", 20)
	_choices_title.add_theme_color_override("font_color", Color(0.88, 0.94, 0.98, 1.0))
	top_bar.add_child(_choices_title)

	_btn_choices_back = Button.new()
	_btn_choices_back.name = "BtnChoicesBack"
	_btn_choices_back.text = LocalizationManager.t("menu.choices.back")
	_btn_choices_back.custom_minimum_size = Vector2(105, 34)
	_btn_choices_back.focus_mode = Control.FOCUS_NONE
	_btn_choices_back.pressed.connect(back_from_choices)
	top_bar.add_child(_btn_choices_back)

	var tab_bar := HFlowContainer.new()
	tab_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_bar.add_theme_constant_override("h_separation", 8)
	tab_bar.add_theme_constant_override("v_separation", 6)
	_choices_view.add_child(tab_bar)

	_add_choice_tab_button(tab_bar, ChoicesTab.CONTROLS, LocalizationManager.t("menu.choices.tabs.controls"), true)
	_add_choice_tab_button(tab_bar, ChoicesTab.VIDEO, LocalizationManager.t("menu.choices.tabs.video"), true)
	_add_choice_tab_button(tab_bar, ChoicesTab.AUDIO, LocalizationManager.t("menu.choices.tabs.audio"), true)
	_add_choice_tab_button(tab_bar, ChoicesTab.METRICS, LocalizationManager.t("menu.choices.tabs.metrics"), true)
	_add_choice_tab_button(tab_bar, ChoicesTab.DEBUG, LocalizationManager.t("menu.choices.tabs.debug"), false)

	var divider := HSeparator.new()
	_choices_view.add_child(divider)

	var tab_content := MarginContainer.new()
	tab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_choices_view.add_child(tab_content)

	_controls_menu = CONTROLS_MENU_SCRIPT.new() as VBoxContainer
	_video_menu = VIDEO_MENU_SCRIPT.new() as VBoxContainer
	_audio_menu = AUDIO_MENU_SCRIPT.new() as VBoxContainer
	_metrics_menu = METRICS_MENU_SCRIPT.new() as VBoxContainer
	_debug_panel = DEBUG_PANEL_SCRIPT.new() as VBoxContainer

	tab_content.add_child(_controls_menu)
	tab_content.add_child(_video_menu)
	tab_content.add_child(_audio_menu)
	tab_content.add_child(_metrics_menu)
	tab_content.add_child(_debug_panel)


func _add_choice_tab_button(parent: Control, tab_id: ChoicesTab, text: String, initially_visible: bool) -> void:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(130, 34)
	btn.focus_mode = Control.FOCUS_NONE
	btn.visible = initially_visible
	btn.pressed.connect(select_choices_tab.bind(tab_id))
	parent.add_child(btn)
	_tab_buttons[tab_id] = btn


func _make_menu_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(260, 40)
	btn.focus_mode = Control.FOCUS_NONE
	return btn


func _update_responsive_layout() -> void:
	if _panel_box == null:
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var vp_size: Vector2 = vp.get_visible_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return

	if active_screen == Screen.CHOICES_MENU:
		var w: float = clampf(vp_size.x * 0.78, 340.0, 860.0)
		var h: float = clampf(vp_size.y * 0.84, 340.0, 680.0)
		_panel_box.custom_minimum_size = Vector2(w, h)
	else:
		var w: float = clampf(vp_size.x * 0.44, 320.0, 480.0)
		var h: float = clampf(vp_size.y * 0.54, 280.0, 420.0)
		_panel_box.custom_minimum_size = Vector2(w, h)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event as InputEventKey
	if not key_ev.pressed or key_ev.echo:
		return

	# 1) Captura de remapeamento tem prioridade absoluta dentro de Controles.
	if active_screen == Screen.CHOICES_MENU and _controls_menu != null and _controls_menu.call(&"is_capturing_key"):
		_controls_menu.call(&"consume_capture_event", key_ev)
		get_viewport().set_input_as_handled()
		return

	# 2) Fluxo de Esc (Pausa / Voltar).
	if key_ev.physical_keycode == KEY_ESCAPE or key_ev.keycode == KEY_ESCAPE:
		match active_screen:
			Screen.CHOICES_MENU:
				back_from_choices()
				get_viewport().set_input_as_handled()
			Screen.PAUSE_MENU:
				resume_game()
				get_viewport().set_input_as_handled()
			Screen.IN_GAME:
				if _hud != null and _hud.has_method(&"consume_escape_if_active") and bool(_hud.call(&"consume_escape_if_active")):
					get_viewport().set_input_as_handled()
					return
				open_pause_menu()
				get_viewport().set_input_as_handled()
		return

	# 3) Konami Code (wwssadadzx) ativo em qualquer aba do Menu de Escolhas.
	if active_screen == Screen.CHOICES_MENU:
		var ch: String = _extract_alpha_char(key_ev)
		if ch != "":
			_push_konami_char(ch)


func _push_konami_char(ch: String) -> void:
	var expected: String = KONAMI_CODE.substr(_konami_buffer.length(), 1)
	if ch == expected:
		_konami_buffer += ch
		if _konami_buffer == KONAMI_CODE:
			_konami_buffer = ""
			reveal_debug_tab(true)
	else:
		_konami_buffer = ""


func _extract_alpha_char(key_ev: InputEventKey) -> String:
	var code: int = key_ev.unicode
	if code >= 65 and code <= 90:
		code += 32
	if code >= 97 and code <= 122:
		return char(code)
	var pk: int = key_ev.physical_keycode
	if pk == KEY_NONE:
		pk = key_ev.keycode
	if pk >= KEY_A and pk <= KEY_Z:
		return char(97 + (pk - KEY_A))
	return ""


func reveal_debug_tab(switch_to_tab: bool = true) -> void:
	_debug_unlocked = true
	var debug_btn: Button = _tab_buttons.get(ChoicesTab.DEBUG, null) as Button
	if debug_btn != null:
		debug_btn.visible = true
	if _debug_panel != null:
		_debug_panel.call(&"sync_controls_from_systems")
		_debug_panel.call(&"refresh_readout")
	if _settings != null:
		_settings.set(&"debug_mode_enabled", true)
	if switch_to_tab:
		select_choices_tab(ChoicesTab.DEBUG)
	debug_tab_revealed.emit()


func is_debug_unlocked() -> bool:
	return _debug_unlocked


func open_main_menu() -> void:
	_return_screen = Screen.MAIN_MENU
	_refresh_language_selector()
	_apply_localized_texts()
	_set_screen(Screen.MAIN_MENU)


func _refresh_language_selector() -> void:
	if _language_option == null:
		return
	_language_option.clear()
	var langs: Array[Dictionary] = LocalizationManager.get_available_languages()
	var active_code: String = LocalizationManager.get_language()
	var selected_idx: int = 0
	for i: int in range(langs.size()):
		var entry: Dictionary = langs[i]
		var code: String = str(entry.get("code", ""))
		var display: String = str(entry.get("name", code))
		_language_option.add_item(display, i)
		_language_option.set_item_metadata(i, code)
		if code == active_code:
			selected_idx = i
	if _language_option.item_count > 0:
		_language_option.select(selected_idx)


func _on_language_selected(index: int) -> void:
	if _language_option == null or index < 0 or index >= _language_option.item_count:
		return
	var code: String = str(_language_option.get_item_metadata(index))
	if _settings != null and _settings.has_method(&"set_language"):
		_settings.call(&"set_language", code, true)
	else:
		LocalizationManager.set_language(code)


func _on_language_changed(_lang_code: String) -> void:
	_refresh_language_selector()
	_apply_localized_texts()


func _apply_localized_texts() -> void:
	if _main_title != null:
		_main_title.text = LocalizationManager.t("menu.main.title")
	if _main_subtitle != null:
		_main_subtitle.text = LocalizationManager.t("menu.main.subtitle")
	if _btn_play != null:
		_btn_play.text = LocalizationManager.t("menu.main.play")
	if _btn_main_choices != null:
		_btn_main_choices.text = LocalizationManager.t("menu.main.choices")
	if _btn_main_quit != null:
		_btn_main_quit.text = LocalizationManager.t("menu.main.quit")
	if _language_label != null:
		_language_label.text = LocalizationManager.t("menu.main.language_label")

	if _pause_title != null:
		_pause_title.text = LocalizationManager.t("menu.pause.title")
	if _btn_resume != null:
		_btn_resume.text = LocalizationManager.t("menu.pause.resume")
	if _btn_pause_choices != null:
		_btn_pause_choices.text = LocalizationManager.t("menu.pause.choices")
	if _btn_back_to_main != null:
		_btn_back_to_main.text = LocalizationManager.t("menu.pause.back_to_main")
	if _btn_pause_quit != null:
		_btn_pause_quit.text = LocalizationManager.t("menu.pause.quit")

	if _choices_title != null:
		_choices_title.text = LocalizationManager.t("menu.choices.title")
	if _btn_choices_back != null:
		_btn_choices_back.text = LocalizationManager.t("menu.choices.back")

	var tab_keys: Dictionary = {
		ChoicesTab.CONTROLS: "menu.choices.tabs.controls",
		ChoicesTab.VIDEO: "menu.choices.tabs.video",
		ChoicesTab.AUDIO: "menu.choices.tabs.audio",
		ChoicesTab.METRICS: "menu.choices.tabs.metrics",
		ChoicesTab.DEBUG: "menu.choices.tabs.debug",
	}
	for tab_id: int in tab_keys.keys():
		var btn: Button = _tab_buttons.get(tab_id, null) as Button
		if btn != null:
			btn.text = LocalizationManager.t(str(tab_keys[tab_id]))


func get_language_selector() -> OptionButton:
	return _language_option


func open_pause_menu() -> void:
	_return_screen = Screen.PAUSE_MENU
	_set_screen(Screen.PAUSE_MENU)


func open_choices_menu(return_to: Screen = Screen.MAIN_MENU) -> void:
	_return_screen = return_to
	_konami_buffer = ""
	if _controls_menu != null:
		_controls_menu.call(&"cancel_capture")
		_controls_menu.call(&"refresh_bindings")
	if _video_menu != null:
		_video_menu.call(&"sync_from_settings")
	if _audio_menu != null:
		_audio_menu.call(&"sync_from_settings")
	if _metrics_menu != null:
		_metrics_menu.call(&"sync_from_settings")
	if _debug_panel != null:
		_debug_panel.call(&"sync_controls_from_systems")
	_set_screen(Screen.CHOICES_MENU)
	select_choices_tab(active_tab)


func back_from_choices() -> void:
	_konami_buffer = ""
	if _controls_menu != null:
		_controls_menu.call(&"cancel_capture")
	if _return_screen == Screen.PAUSE_MENU:
		open_pause_menu()
	else:
		open_main_menu()


func start_game() -> void:
	resume_game()


func resume_game() -> void:
	_konami_buffer = ""
	if _controls_menu != null:
		_controls_menu.call(&"cancel_capture")
	_set_screen(Screen.IN_GAME)


func select_choices_tab(tab_id: ChoicesTab) -> void:
	if tab_id == ChoicesTab.DEBUG and not _debug_unlocked:
		return
	active_tab = tab_id
	if _controls_menu != null:
		_controls_menu.visible = tab_id == ChoicesTab.CONTROLS
	if _video_menu != null:
		_video_menu.visible = tab_id == ChoicesTab.VIDEO
	if _audio_menu != null:
		_audio_menu.visible = tab_id == ChoicesTab.AUDIO
	if _metrics_menu != null:
		_metrics_menu.visible = tab_id == ChoicesTab.METRICS
	if _debug_panel != null:
		_debug_panel.visible = tab_id == ChoicesTab.DEBUG
		if tab_id == ChoicesTab.DEBUG:
			_debug_panel.call(&"sync_controls_from_systems")
			_debug_panel.call(&"refresh_readout")

	for key: int in _tab_buttons.keys():
		var btn: Button = _tab_buttons[key] as Button
		if btn != null:
			btn.modulate = Color(0.55, 0.90, 0.98, 1.0) if key == int(tab_id) else Color(1.0, 1.0, 1.0, 0.82)


func _set_screen(new_screen: Screen) -> void:
	active_screen = new_screen
	var in_menu: bool = new_screen != Screen.IN_GAME

	if _root_control != null:
		_root_control.visible = in_menu
		_root_control.mouse_filter = Control.MOUSE_FILTER_STOP if in_menu else Control.MOUSE_FILTER_IGNORE
	if _backdrop != null:
		_backdrop.color = Color(0.015, 0.03, 0.055, 0.48) if new_screen == Screen.MAIN_MENU else Color(0.015, 0.03, 0.055, 0.72)

	if _main_view != null:
		_main_view.visible = new_screen == Screen.MAIN_MENU
	if _pause_view != null:
		_pause_view.visible = new_screen == Screen.PAUSE_MENU
	if _choices_view != null:
		_choices_view.visible = new_screen == Screen.CHOICES_MENU

	if _player != null:
		_player.set_input_blocked(in_menu)
	if _psicose != null and _psicose.has_method(&"set_simulation_paused"):
		_psicose.set_simulation_paused(in_menu)
	if _weather != null and _weather.has_method(&"set_simulation_paused"):
		_weather.set_simulation_paused(in_menu)
	if _hud != null:
		if in_menu and _hud.has_method(&"close_active_modals"):
			_hud.call(&"close_active_modals", &"menu", false)
		if in_menu and _hud.has_method(&"cancel_active_minigame"):
			_hud.call(&"cancel_active_minigame", &"menu")
		if _hud.visible != (not in_menu):
			_hud.visible = not in_menu

	if not DisplayServer.get_name().to_lower().contains("headless"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if in_menu else Input.MOUSE_MODE_CAPTURED

	_update_responsive_layout()
	screen_changed.emit(new_screen)


func get_controls_menu() -> VBoxContainer:
	return _controls_menu


func get_video_menu() -> VBoxContainer:
	return _video_menu


func get_audio_menu() -> VBoxContainer:
	return _audio_menu


func get_metrics_menu() -> VBoxContainer:
	return _metrics_menu


func get_debug_panel() -> VBoxContainer:
	return _debug_panel


func get_konami_buffer() -> String:
	return _konami_buffer


func _quit_game() -> void:
	if not DisplayServer.get_name().to_lower().contains("headless"):
		get_tree().quit()
