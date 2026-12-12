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
	DEBUG = 3,
}

const KONAMI_CODE: String = "wwssadadzx"

const SETTINGS_SCRIPT := preload("res://core/game_settings.gd")
const CONTROLS_MENU_SCRIPT := preload("res://hud/menus/controls_menu.gd")
const VIDEO_MENU_SCRIPT := preload("res://hud/menus/video_menu.gd")
const AUDIO_MENU_SCRIPT := preload("res://hud/menus/audio_menu.gd")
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
var _debug_panel: VBoxContainer = null


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_update_responsive_layout):
		vp.size_changed.connect(_update_responsive_layout)
	_update_responsive_layout()


func bind_systems(
	target_settings: Node,
	target_player: Player,
	target_weather: WeatherSystem,
	target_map: MapController,
	target_psicose: PsicoseManager,
	target_hud: HUDController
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
	if _debug_panel != null:
		_debug_panel.call(&"bind_systems", _weather, _player, _map, _psicose, _settings)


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

	var title := Label.new()
	title.text = "OCORRÊNCIA 47"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color(0.88, 0.94, 0.98, 1.0))
	_main_view.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Águas profundas aguardam em silêncio."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", Color(0.62, 0.74, 0.84, 0.92))
	_main_view.add_child(subtitle)

	var btn_col := VBoxContainer.new()
	btn_col.custom_minimum_size = Vector2(280, 0)
	btn_col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_col.add_theme_constant_override("separation", 10)
	_main_view.add_child(btn_col)

	var play_btn := _make_menu_button("Iniciar / Jogar")
	play_btn.name = "BtnPlay"
	play_btn.pressed.connect(start_game)
	btn_col.add_child(play_btn)

	var choices_btn := _make_menu_button("Escolhas / Configurações")
	choices_btn.name = "BtnMainChoices"
	choices_btn.pressed.connect(open_choices_menu.bind(Screen.MAIN_MENU))
	btn_col.add_child(choices_btn)

	var quit_btn := _make_menu_button("Sair")
	quit_btn.name = "BtnMainQuit"
	quit_btn.pressed.connect(_quit_game)
	btn_col.add_child(quit_btn)


func _build_pause_menu_view(parent: Control) -> void:
	_pause_view = VBoxContainer.new()
	_pause_view.name = "PauseMenuView"
	_pause_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pause_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pause_view.alignment = BoxContainer.ALIGNMENT_CENTER
	_pause_view.add_theme_constant_override("separation", 14)
	parent.add_child(_pause_view)

	var title := Label.new()
	title.text = "PAUSA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.88, 0.94, 0.98, 1.0))
	_pause_view.add_child(title)

	var btn_col := VBoxContainer.new()
	btn_col.custom_minimum_size = Vector2(280, 0)
	btn_col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_col.add_theme_constant_override("separation", 10)
	_pause_view.add_child(btn_col)

	var resume_btn := _make_menu_button("Continuar")
	resume_btn.name = "BtnResume"
	resume_btn.pressed.connect(resume_game)
	btn_col.add_child(resume_btn)

	var choices_btn := _make_menu_button("Escolhas / Configurações")
	choices_btn.name = "BtnPauseChoices"
	choices_btn.pressed.connect(open_choices_menu.bind(Screen.PAUSE_MENU))
	btn_col.add_child(choices_btn)

	var main_btn := _make_menu_button("Voltar ao Menu Inicial")
	main_btn.name = "BtnBackToMain"
	main_btn.pressed.connect(open_main_menu)
	btn_col.add_child(main_btn)

	var quit_btn := _make_menu_button("Sair")
	quit_btn.name = "BtnPauseQuit"
	quit_btn.pressed.connect(_quit_game)
	btn_col.add_child(quit_btn)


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

	var title := Label.new()
	title.text = "ESCOLHAS / CONFIGURAÇÕES"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.88, 0.94, 0.98, 1.0))
	top_bar.add_child(title)

	var back_btn := Button.new()
	back_btn.name = "BtnChoicesBack"
	back_btn.text = "Voltar"
	back_btn.custom_minimum_size = Vector2(105, 34)
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.pressed.connect(back_from_choices)
	top_bar.add_child(back_btn)

	var tab_bar := HFlowContainer.new()
	tab_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_bar.add_theme_constant_override("h_separation", 8)
	tab_bar.add_theme_constant_override("v_separation", 6)
	_choices_view.add_child(tab_bar)

	_add_choice_tab_button(tab_bar, ChoicesTab.CONTROLS, "1. Controles", true)
	_add_choice_tab_button(tab_bar, ChoicesTab.VIDEO, "2. Vídeo / Tela", true)
	_add_choice_tab_button(tab_bar, ChoicesTab.AUDIO, "3. Som", true)
	_add_choice_tab_button(tab_bar, ChoicesTab.DEBUG, "Debug", false)

	var divider := HSeparator.new()
	_choices_view.add_child(divider)

	var tab_content := MarginContainer.new()
	tab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_choices_view.add_child(tab_content)

	_controls_menu = CONTROLS_MENU_SCRIPT.new() as VBoxContainer
	_video_menu = VIDEO_MENU_SCRIPT.new() as VBoxContainer
	_audio_menu = AUDIO_MENU_SCRIPT.new() as VBoxContainer
	_debug_panel = DEBUG_PANEL_SCRIPT.new() as VBoxContainer

	tab_content.add_child(_controls_menu)
	tab_content.add_child(_video_menu)
	tab_content.add_child(_audio_menu)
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
	_set_screen(Screen.MAIN_MENU)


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
	if _hud != null and _hud.visible != (not in_menu):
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


func get_debug_panel() -> VBoxContainer:
	return _debug_panel


func get_konami_buffer() -> String:
	return _konami_buffer


func _quit_game() -> void:
	if not DisplayServer.get_name().to_lower().contains("headless"):
		get_tree().quit()
