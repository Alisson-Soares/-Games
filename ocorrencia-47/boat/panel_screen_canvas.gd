class_name PanelScreenCanvas
extends Control
## Renderizador 2D pixel-art (256x256) para os painéis de velocidade e profundidade do barco.

enum ScreenMode {
	SPEED = 0,
	DEPTH = 1,
}

const CANVAS_SIZE: Vector2 = Vector2(256.0, 256.0)

# Cores extraídas das texturas originais barco_resgate_tex_screen_speed/depth.png.
const SPEED_OFF_BG: Color = Color(0.028, 0.036, 0.048, 1.0)
const DEPTH_OFF_BG: Color = Color(0.024, 0.042, 0.068, 1.0)
const OFF_BORDER: Color = Color(0.07, 0.09, 0.12, 1.0)

const SPEED_BG: Color = Color(0.071, 0.078, 0.090, 1.0)       # #121417
const SPEED_HEADER: Color = Color(0.820, 0.859, 0.902, 1.0)   # #d1dbe6
const SPEED_ARC: Color = Color(0.651, 0.702, 0.741, 1.0)      # #a6b3bd
const SPEED_TICK: Color = Color(0.859, 0.890, 0.922, 1.0)     # #dbe3eb
const SPEED_RED: Color = Color(0.902, 0.239, 0.149, 1.0)      # #e63d26
const SPEED_NEEDLE: Color = Color(0.980, 0.302, 0.141, 1.0)   # #fa4d24
const SPEED_HUB_OUTER: Color = Color(0.278, 0.302, 0.322, 1.0) # #474d52
const SPEED_HUB_INNER: Color = Color(0.851, 0.251, 0.149, 1.0) # #d94026
const SPEED_TEXT: Color = Color(0.949, 0.969, 0.988, 1.0)     # #f2f7fc

const DEPTH_BG: Color = Color(0.051, 0.090, 0.141, 1.0)       # #0d1724
const DEPTH_HEADER: Color = Color(0.761, 0.839, 0.902, 1.0)   # #c2d6e6
const DEPTH_GRID: Color = Color(0.110, 0.188, 0.271, 1.0)     # #1c3045
const DEPTH_FILL: Color = Color(0.122, 0.278, 0.439, 1.0)     # #1f4770
const DEPTH_LINE: Color = Color(0.278, 0.561, 0.780, 1.0)     # #478fc7
const DEPTH_TEXT: Color = Color(0.941, 0.969, 1.000, 1.0)     # #f0f7ff

const SONAR_GRID_RECT: Rect2 = Rect2(12.0, 48.0, 232.0, 148.0)

# Fonte bitmap 5x7 fiel ao estilo quadrado dos displays originais.
const PIXEL_FONT: Dictionary = {
	"0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
	"1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
	"2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
	"3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
	"4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
	"5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
	"6": ["01110", "10000", "10000", "11110", "10001", "10001", "01110"],
	"7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
	"8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
	"9": ["01110", "10001", "10001", "01111", "00001", "00001", "01110"],
	".": ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
	"-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
	"/": ["00001", "00010", "00010", "00100", "01000", "01000", "10000"],
	" ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
	"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
	"B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
	"C": ["01111", "10000", "10000", "10000", "10000", "10000", "01111"],
	"D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
	"E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
	"F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
	"G": ["01111", "10000", "10000", "10111", "10001", "10001", "01110"],
	"H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
	"I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
	"J": ["00111", "00010", "00010", "00010", "10010", "10010", "01100"],
	"K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
	"L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
	"M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
	"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
	"Q": ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
	"R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
	"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
	"U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
	"V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
	"W": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
	"X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
	"Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
	"Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
	"k": ["10000", "10000", "10010", "10100", "11000", "10100", "10010"],
	"m": ["00000", "00000", "11010", "10101", "10101", "10001", "10001"],
	"h": ["10000", "10000", "11110", "10001", "10001", "10001", "10001"],
	"n": ["00000", "00000", "11110", "10001", "10001", "10001", "10001"],
	"p": ["00000", "00000", "11110", "10001", "11110", "10000", "10000"],
	"s": ["00000", "00000", "01111", "10000", "01110", "00001", "11110"],
	"f": ["00110", "01001", "01000", "11110", "01000", "01000", "01000"],
	"t": ["00100", "00100", "11110", "00100", "00100", "00101", "00010"],
	"y": ["00000", "00000", "10001", "10001", "01111", "00001", "01110"],
	"d": ["00001", "00001", "01111", "10001", "10001", "10001", "01111"],
}

var screen_mode: ScreenMode = ScreenMode.SPEED
var is_powered: bool = false
var speed_ratio: float = 0.0
var is_reversing: bool = false
var readout_text: String = ""
var depth_samples: PackedFloat32Array = PackedFloat32Array()
var sonar_max_depth: float = 25.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	custom_minimum_size = CANVAS_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size if size.x >= 16.0 and size.y >= 16.0 else CANVAS_SIZE)
	if not is_powered:
		_draw_unpowered(rect)
		return
	if screen_mode == ScreenMode.SPEED:
		_draw_speed_screen(rect)
	else:
		_draw_depth_screen(rect)


func _draw_unpowered(rect: Rect2) -> void:
	var bg: Color = SPEED_OFF_BG if screen_mode == ScreenMode.SPEED else DEPTH_OFF_BG
	draw_rect(rect, bg, true)
	draw_rect(rect.grow(-2.0), OFF_BORDER, false, 2.0)


func _draw_speed_screen(rect: Rect2) -> void:
	draw_rect(rect, SPEED_BG, true)
	_draw_pixel_text_centered("SPEED", rect.size.x * 0.5, 14.0, SPEED_HEADER, 3, 232.0)

	var center := Vector2(128.0, 128.0)
	var radius: float = 84.0
	var start_angle: float = deg_to_rad(155.0)
	var end_angle: float = deg_to_rad(385.0)
	var total_sweep: float = end_angle - start_angle
	var red_split_angle: float = start_angle + total_sweep * 0.75

	# Arco principal e zona vermelha.
	draw_arc(center, radius, start_angle, red_split_angle, 40, SPEED_ARC, 3.0, false)
	draw_arc(center, radius, red_split_angle, end_angle, 18, SPEED_RED, 3.5, false)

	# Marcações radiais (15 divisões).
	var tick_count: int = 14
	for i: int in range(tick_count + 1):
		var frac: float = float(i) / float(tick_count)
		var angle: float = lerpf(start_angle, end_angle, frac)
		var dir := Vector2(cos(angle), sin(angle))
		var is_major: bool = (i == 0 or i == tick_count or i % 2 == 0)
		var inner_r: float = radius - (16.0 if is_major else 10.0)
		var tick_col: Color = SPEED_RED if frac >= 0.74 else SPEED_TICK
		var tick_w: float = 3.0 if is_major else 2.0
		draw_line(center + dir * inner_r, center + dir * radius, tick_col, tick_w, false)

	# Ponteiro proporcional à velocidade atual.
	var clamped_ratio: float = clampf(speed_ratio, 0.0, 1.0)
	var needle_angle: float = lerpf(start_angle, end_angle, clamped_ratio)
	var needle_dir := Vector2(cos(needle_angle), sin(needle_angle))
	draw_line(center - needle_dir * 4.0, center + needle_dir * (radius - 10.0), SPEED_NEEDLE, 5.0, false)

	# Miolo central do ponteiro.
	draw_circle(center, 10.0, SPEED_HUB_OUTER)
	draw_circle(center, 5.0, SPEED_HUB_INNER)

	# Leitura digital na base (escala automática para não cortar nenhuma unidade).
	_draw_pixel_text_centered(readout_text, rect.size.x * 0.5, 208.0, SPEED_TEXT, 5, 236.0)


func _draw_depth_screen(rect: Rect2) -> void:
	draw_rect(rect, DEPTH_BG, true)
	_draw_pixel_text_centered("DEPTH", rect.size.x * 0.5, 14.0, DEPTH_HEADER, 3, 232.0)

	# Grade do sonar (6 linhas verticais, 5 horizontais).
	var grid_x0: float = SONAR_GRID_RECT.position.x
	var grid_y0: float = SONAR_GRID_RECT.position.y
	var grid_w: float = SONAR_GRID_RECT.size.x
	var grid_h: float = SONAR_GRID_RECT.size.y
	var grid_x1: float = grid_x0 + grid_w
	var grid_y1: float = grid_y0 + grid_h

	for c: int in range(6):
		var gx: float = roundf(grid_x0 + grid_w * (float(c) / 5.0))
		draw_line(Vector2(gx, grid_y0), Vector2(gx, grid_y1), DEPTH_GRID, 2.0, false)
	for r: int in range(5):
		var gy: float = roundf(grid_y0 + grid_h * (float(r) / 4.0))
		draw_line(Vector2(grid_x0, gy), Vector2(grid_x1, gy), DEPTH_GRID, 2.0, false)

	# Contorno dinâmico do fundo do mar.
	var max_d: float = maxf(sonar_max_depth, 5.0)
	var usable_top: float = grid_y0 + 18.0
	var usable_bottom: float = grid_y1 - 12.0
	var curve_pts := PackedVector2Array()

	if depth_samples.size() >= 2:
		var count: int = depth_samples.size()
		for i: int in range(count):
			var frac_x: float = float(i) / float(count - 1)
			var sample_d: float = maxf(depth_samples[i], 0.0)
			var norm_d: float = clampf(sample_d / max_d, 0.0, 1.0)
			var px: float = grid_x0 + grid_w * frac_x
			var py: float = lerpf(usable_top, usable_bottom, norm_d)
			curve_pts.append(Vector2(px, py))
	else:
		var fallback_d: float = depth_samples[0] if depth_samples.size() == 1 else max_d * 0.5
		var norm_d: float = clampf(fallback_d / max_d, 0.0, 1.0)
		var py: float = lerpf(usable_top, usable_bottom, norm_d)
		curve_pts.append(Vector2(grid_x0, py))
		curve_pts.append(Vector2(grid_x1, py))

	var fill_poly := PackedVector2Array()
	fill_poly.append(Vector2(grid_x0, grid_y1))
	for pt: Vector2 in curve_pts:
		fill_poly.append(pt)
	fill_poly.append(Vector2(grid_x1, grid_y1))

	if fill_poly.size() >= 3:
		draw_colored_polygon(fill_poly, DEPTH_FILL)
	if curve_pts.size() >= 2:
		draw_polyline(curve_pts, DEPTH_LINE, 3.5, false)

	# Leitura digital na base (escala automática para não cortar nenhuma unidade).
	_draw_pixel_text_centered(readout_text, rect.size.x * 0.5, 208.0, DEPTH_TEXT, 5, 236.0)


func _draw_pixel_text_centered(
	text: String,
	center_x: float,
	top_y: float,
	color: Color,
	preferred_scale: int,
	max_width: float
) -> void:
	if text.is_empty():
		return

	var scale: int = clampi(preferred_scale, 2, 6)
	var total_w: int = _measure_pixel_text(text, scale)
	while scale > 2 and float(total_w) > max_width:
		scale -= 1
		total_w = _measure_pixel_text(text, scale)

	# Ajusta verticalmente quando a escala diminui para manter alinhamento visual.
	var height_diff: float = float((preferred_scale - scale) * 7) * 0.5
	var cursor_x: float = floorf(center_x - float(total_w) * 0.5)
	var draw_y: float = floorf(top_y + height_diff)
	var char_spacing: int = scale

	for i: int in range(text.length()):
		var ch: String = text.substr(i, 1)
		var glyph: Array = _get_glyph(ch)
		var glyph_cols: int = 5
		if ch == "." or ch == " ":
			glyph_cols = 3 if ch == " " else 4
		for row_idx: int in range(glyph.size()):
			var row_bits: String = str(glyph[row_idx])
			for col_idx: int in range(row_bits.length()):
				if row_bits.substr(col_idx, 1) == "1":
					draw_rect(
						Rect2(
							cursor_x + float(col_idx * scale),
							draw_y + float(row_idx * scale),
							float(scale),
							float(scale)
						),
						color,
						true
					)
		cursor_x += float(glyph_cols * scale + char_spacing)


func _measure_pixel_text(text: String, scale: int) -> int:
	if text.is_empty():
		return 0
	var width: int = 0
	for i: int in range(text.length()):
		var ch: String = text.substr(i, 1)
		var glyph_cols: int = 5
		if ch == "." or ch == " ":
			glyph_cols = 3 if ch == " " else 4
		width += glyph_cols * scale
		if i < text.length() - 1:
			width += scale
	return width


func _get_glyph(ch: String) -> Array:
	if PIXEL_FONT.has(ch):
		return PIXEL_FONT[ch] as Array
	var upper: String = ch.to_upper()
	if PIXEL_FONT.has(upper):
		return PIXEL_FONT[upper] as Array
	return PIXEL_FONT[" "] as Array
