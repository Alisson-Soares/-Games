class_name DredgeMinigameUI
extends Control
## Overlay 2D compacto em _draw() para o minigame de manivela estilo Dredge (compatível com AgX).

const PANEL_WIDTH: float = 220.0
const PANEL_HEIGHT: float = 240.0
const INNER_RADIUS: float = 44.0
const OUTER_RADIUS: float = 66.0
const TRACK_WIDTH: float = 11.0

# Paleta náutica dessaturada compatível com AgX.
const COL_BACKDROP: Color = Color(0.04, 0.055, 0.072, 0.78)
const COL_RING_FRAME: Color = Color(0.28, 0.34, 0.39, 0.85)
const COL_TRACK_IDLE: Color = Color(0.16, 0.21, 0.25, 0.80)
const COL_TRACK_ACTIVE: Color = Color(0.32, 0.50, 0.56, 0.90)
const COL_BLOCK_RUST: Color = Color(0.68, 0.33, 0.22, 0.92)
const COL_POINTER: Color = Color(0.84, 0.78, 0.62, 0.96)
const COL_JAM_FLASH: Color = Color(0.78, 0.24, 0.20, 0.95)
const COL_PROGRESS: Color = Color(0.46, 0.68, 0.62, 0.90)
const COL_TEXT: Color = Color(0.78, 0.83, 0.87, 0.92)

var _crank: WinchCrankController = null
var _display_radius: float = OUTER_RADIUS
var _cached_state: Dictionary = {}
var _title_label: Label = null
var _dist_label: Label = null
var _hint_label: Label = null
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(PANEL_WIDTH, PANEL_HEIGHT)
	size = Vector2(PANEL_WIDTH, PANEL_HEIGHT)
	anchor_left = 1.0
	anchor_top = 1.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = -(PANEL_WIDTH + 22.0)
	offset_top = -(PANEL_HEIGHT + 22.0)
	offset_right = -22.0
	offset_bottom = -22.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	visible = false

	_title_label = Label.new()
	_title_label.name = "MinigameTitle"
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.position = Vector2(0.0, 6.0)
	_title_label.size = Vector2(PANEL_WIDTH, 20.0)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override(&"font_size", 12)
	_title_label.add_theme_color_override(&"font_color", COL_TEXT)
	add_child(_title_label)

	_dist_label = Label.new()
	_dist_label.name = "MinigameDistance"
	_dist_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dist_label.position = Vector2(0.0, PANEL_HEIGHT - 44.0)
	_dist_label.size = Vector2(PANEL_WIDTH, 18.0)
	_dist_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dist_label.add_theme_font_size_override(&"font_size", 12)
	_dist_label.add_theme_color_override(&"font_color", COL_TEXT)
	add_child(_dist_label)

	_hint_label = Label.new()
	_hint_label.name = "MinigameHint"
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.position = Vector2(0.0, PANEL_HEIGHT - 24.0)
	_hint_label.size = Vector2(PANEL_WIDTH, 18.0)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override(&"font_size", 10)
	_hint_label.add_theme_color_override(&"font_color", Color(0.68, 0.74, 0.79, 0.85))
	add_child(_hint_label)


func bind_crank_controller(crank: WinchCrankController) -> void:
	_crank = crank
	if _crank == null:
		visible = false


func _process(delta: float) -> void:
	if _crank == null or not is_instance_valid(_crank):
		visible = false
		return

	_cached_state = _crank.get_minigame_state()
	var is_active: bool = bool(_cached_state.get("active", false))
	visible = is_active
	if not is_active:
		return

	var active_track: int = int(_cached_state.get("active_track", 1))
	var target_r: float = INNER_RADIUS if active_track == 0 else OUTER_RADIUS
	_display_radius = lerpf(_display_radius, target_r, minf(delta * 20.0, 1.0))

	var is_jammed: bool = float(_cached_state.get("jam_timer", 0.0)) > 0.0
	var rem_dist: float = float(_cached_state.get("remaining_distance", 0.0))
	var simplified: bool = bool(_cached_state.get("simplified_hold", false))

	if _title_label != null:
		if is_jammed:
			_title_label.text = LocalizationManager.t("hud.minigame.jammed")
			_title_label.add_theme_color_override(&"font_color", COL_JAM_FLASH)
		else:
			_title_label.text = LocalizationManager.t("hud.minigame.title")
			_title_label.add_theme_color_override(&"font_color", COL_TEXT)
	if _dist_label != null:
		_dist_label.text = LocalizationManager.t("hud.minigame.distance", {"distance": "%.1f" % rem_dist})
	if _hint_label != null:
		_hint_label.text = LocalizationManager.t("hud.minigame.hint_simplified" if simplified else "hud.minigame.hint")

	queue_redraw()


func _draw() -> void:
	if not visible or _cached_state.is_empty():
		return

	var sway: Vector2 = _cached_state.get("sway_offset", Vector2.ZERO) as Vector2
	var jam_t: float = float(_cached_state.get("jam_timer", 0.0))
	var jam_dur: float = maxf(float(_cached_state.get("jam_duration", 0.72)), 0.1)
	var jam_ratio: float = clampf(jam_t / jam_dur, 0.0, 1.0)
	var shake := Vector2.ZERO
	if jam_ratio > 0.0:
		shake = Vector2(_rng.randf_range(-4.0, 4.0), _rng.randf_range(-4.0, 4.0)) * jam_ratio

	var center := Vector2(PANEL_WIDTH * 0.5, 110.0) + sway + shake

	draw_circle(center, OUTER_RADIUS + 18.0, COL_BACKDROP)
	draw_arc(center, OUTER_RADIUS + 18.0, 0.0, TAU, 48, COL_JAM_FLASH if jam_ratio > 0.0 else COL_RING_FRAME, 2.0, true)

	var active_track: int = int(_cached_state.get("active_track", 1))
	var simplified: bool = bool(_cached_state.get("simplified_hold", false))
	var inner_col: Color = COL_TRACK_ACTIVE if (active_track == 0 and not simplified) else COL_TRACK_IDLE
	var outer_col: Color = COL_TRACK_ACTIVE if (active_track == 1 and not simplified) else COL_TRACK_IDLE

	draw_arc(center, OUTER_RADIUS, 0.0, TAU, 48, outer_col, TRACK_WIDTH, true)
	draw_arc(center, INNER_RADIUS, 0.0, TAU, 40, inner_col, TRACK_WIDTH, true)

	if not simplified:
		var outer_blocks: Array = _cached_state.get("outer_blocks", []) as Array
		for blk_var: Variant in outer_blocks:
			var blk: Vector2 = blk_var as Vector2
			draw_arc(center, OUTER_RADIUS, blk.x - PI * 0.5, blk.y - PI * 0.5, 20, COL_BLOCK_RUST, TRACK_WIDTH + 2.0, true)

		var inner_blocks: Array = _cached_state.get("inner_blocks", []) as Array
		for blk_var: Variant in inner_blocks:
			var blk: Vector2 = blk_var as Vector2
			draw_arc(center, INNER_RADIUS, blk.x - PI * 0.5, blk.y - PI * 0.5, 18, COL_BLOCK_RUST, TRACK_WIDTH + 2.0, true)

	# Arco central de progresso do resgate.
	var progress: float = clampf(float(_cached_state.get("haul_progress", 0.0)), 0.0, 1.0)
	draw_arc(center, 24.0, 0.0, TAU, 32, Color(0.18, 0.24, 0.28, 0.72), 4.0, true)
	if progress > 0.005:
		draw_arc(center, 24.0, -PI * 0.5, -PI * 0.5 + TAU * progress, 32, COL_PROGRESS, 4.0, true)

	if not simplified:
		var angle: float = float(_cached_state.get("pointer_angle", 0.0)) - PI * 0.5
		var tip := center + Vector2(cos(angle), sin(angle)) * _display_radius
		var p_col: Color = COL_JAM_FLASH if jam_ratio > 0.0 else COL_POINTER
		draw_circle(tip, 7.5, Color(0.05, 0.06, 0.08, 0.90))
		draw_circle(tip, 5.2, p_col)
		draw_line(center + Vector2(cos(angle), sin(angle)) * 27.0, tip, Color(p_col.r, p_col.g, p_col.b, 0.55), 2.0, true)
