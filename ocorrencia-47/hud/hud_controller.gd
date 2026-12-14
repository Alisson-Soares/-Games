class_name HUDController
extends CanvasLayer
## Atualização de status de movimentação, oxigênio, agonia, game over e prompts [E].

const OXYGEN_COLOR_NORMAL: Color = Color(0.42, 0.80, 0.96, 1.0)
const OXYGEN_COLOR_AGONY: Color = Color(0.92, 0.28, 0.22, 1.0)
const DEFAULT_AGONY_THRESHOLD: float = 0.10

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
var _oxygen_system: OxygenSystem = null
var _oxygen_fill_style: StyleBoxFlat = null


func _ready() -> void:
	_setup_oxygen_bar_style()
	if overlay_root != null:
		_enforce_mouse_filter_ignore(overlay_root)
	if game_over_overlay != null:
		game_over_overlay.visible = false
	_sync_oxygen_ui()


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


func bind_systems(target_player: Player, target_boat: Boat) -> void:
	_disconnect_oxygen_signals()
	_player = target_player
	_boat = target_boat
	_oxygen_system = _player.oxygen_system if _player != null else null

	if _oxygen_system != null:
		if not _oxygen_system.oxygen_changed.is_connected(_on_oxygen_changed):
			_oxygen_system.oxygen_changed.connect(_on_oxygen_changed)
		if not _oxygen_system.agony_changed.is_connected(_on_agony_changed):
			_oxygen_system.agony_changed.connect(_on_agony_changed)
		if not _oxygen_system.drowned.is_connected(_on_drowned):
			_oxygen_system.drowned.connect(_on_drowned)
		if not _oxygen_system.respawn_completed.is_connected(_on_respawn_completed):
			_oxygen_system.respawn_completed.connect(_on_respawn_completed)

	_sync_oxygen_ui()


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
		status_label.text = "Estado: %s%s | Cabo: %s | Piloto Auto: %s%s" % [
			state_name,
			speed_text,
			tether_text,
			autopilot_text,
			depth_text,
		]

	if prompt_label != null:
		prompt_label.text = "" if (_oxygen_system != null and _oxygen_system.is_dead) else _resolve_prompt(sm)


func _format_tether_status(sm: PlayerStateMachine) -> String:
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
	if agony_vignette == null:
		return
	var mat: ShaderMaterial = agony_vignette.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter(&"intensity", clampf(intensity, 0.0, 1.0))


func _on_drowned() -> void:
	if game_over_overlay != null:
		game_over_overlay.visible = true
	if game_over_countdown != null and _oxygen_system != null:
		game_over_countdown.text = "Retornando ao barco em %.1fs..." % maxf(_oxygen_system.get_respawn_time_left(), 0.0)


func _on_respawn_completed() -> void:
	if game_over_overlay != null:
		game_over_overlay.visible = false


func _resolve_prompt(sm: PlayerStateMachine) -> String:
	var main_state: PlayerStateMachine.MainState = sm.get_main_state()
	if main_state == PlayerStateMachine.MainState.PILOTING:
		return "[E] Sair do Leme | [Tab] Câmera | [Clique] Piloto Automático"

	var nearby: StringName = _player.get_nearby_interaction_group()
	match nearby:
		&"boat_control_panel":
			return "[E] Pilotar Barco"
		&"boat_tether_winch":
			return "[E] Soltar Cabo" if sm.has_tether_attached else "[E] Amarrar Cabo"
		&"boat_ladder":
			if main_state == PlayerStateMachine.MainState.SWIMMING:
				return "[E] Subir Escada"
	return ""
