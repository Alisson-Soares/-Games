class_name RadarScreenCanvas
extends Control
## Renderizador 2D diegético (256x256) do radar da cabine, calibrado para AgX.
## Nunca recebe nem desenha a posição exata do alvo/destroço — apenas o círculo de incerteza.

enum RadarState {
	OFF = 0,
	ACTIVE = 1,
	PSYCHOSIS_NOISE = 2,
	CABLE_CUT_STATIC = 3,
	DEBUG_STATIC = 4,
}

const CANVAS_SIZE: Vector2 = Vector2(256.0, 256.0)
const CENTER: Vector2 = Vector2(128.0, 130.0)
const PIXEL_RADIUS: float = 100.0

# Paleta náutica dessaturada compatível com tone mapping AgX (sem bloom estourado).
const BG_OFF: Color = Color(0.022, 0.032, 0.028, 1.0)
const BG_ACTIVE: Color = Color(0.032, 0.056, 0.048, 1.0)
const BORDER_COLOR: Color = Color(0.11, 0.17, 0.15, 1.0)
const RING_COLOR: Color = Color(0.16, 0.30, 0.25, 0.72)
const AXIS_COLOR: Color = Color(0.14, 0.26, 0.22, 0.55)
const SWEEP_HEAD_COLOR: Color = Color(0.46, 0.76, 0.60, 0.85)
const SWEEP_TRAIL_COLOR: Color = Color(0.28, 0.54, 0.42, 0.16)
const HEADER_COLOR: Color = Color(0.62, 0.76, 0.68, 0.90)
const LAND_COLOR: Color = Color(0.26, 0.46, 0.37, 0.78)
const LIGHTHOUSE_COLOR: Color = Color(0.76, 0.62, 0.34, 0.92)
const BUOY_COLOR: Color = Color(0.56, 0.72, 0.60, 0.85)
const DOCK_COLOR: Color = Color(0.82, 0.66, 0.36, 0.95)
const SEARCH_FILL_COLOR: Color = Color(0.72, 0.56, 0.28, 0.14)
const SEARCH_EDGE_COLOR: Color = Color(0.80, 0.62, 0.32, 0.82)
const BOAT_COLOR: Color = Color(0.82, 0.90, 0.84, 0.96)
const STATIC_BRIGHT: Color = Color(0.58, 0.66, 0.62, 0.42)
const STATIC_DARK: Color = Color(0.12, 0.18, 0.16, 0.55)
const LOST_TEXT_COLOR: Color = Color(0.84, 0.42, 0.32, 0.95)
const NOISE_ECHO_COLOR: Color = Color(0.62, 0.80, 0.66, 0.68)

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
	" ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
	"-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
	"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
	"D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
	"E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
	"G": ["01111", "10000", "10000", "10111", "10001", "10001", "01110"],
	"I": ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
	"L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
	"N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
	"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
	"R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
	"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
}

var radar_state: RadarState = RadarState.OFF
var heading_up: bool = true
var radar_range_meters: float = 260.0
var boat_pos_xz: Vector2 = Vector2.ZERO
var boat_forward_xz: Vector2 = Vector2(-1.0, 0.0)
var sweep_angle_rad: float = 0.0
var landmark_entries: Array[Dictionary] = []
var has_search_area: bool = false
var search_center_xz: Vector2 = Vector2.ZERO
var search_radius_m: float = 0.0
var noise_intensity: float = 0.0
var false_echoes: Array[Dictionary] = []
var static_seed: int = 1


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	custom_minimum_size = CANVAS_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size if size.x >= 16.0 and size.y >= 16.0 else CANVAS_SIZE)
	if radar_state == RadarState.OFF:
		draw_rect(rect, BG_OFF, true)
		draw_rect(rect.grow(-2.0), BORDER_COLOR, false, 2.0)
		return

	draw_rect(rect, BG_ACTIVE, true)
	draw_rect(rect.grow(-2.0), BORDER_COLOR, false, 2.0)
	_draw_pixel_text_centered("RADAR", rect.size.x * 0.5, 10.0, HEADER_COLOR, 2, 120.0)

	# Grade circular e eixos.
	for ring_frac: float in [0.33, 0.66, 1.0]:
		draw_arc(CENTER, PIXEL_RADIUS * ring_frac, 0.0, TAU, 48, RING_COLOR, 1.5, false)
	draw_line(Vector2(CENTER.x - PIXEL_RADIUS, CENTER.y), Vector2(CENTER.x + PIXEL_RADIUS, CENTER.y), AXIS_COLOR, 1.0, false)
	draw_line(Vector2(CENTER.x, CENTER.y - PIXEL_RADIUS), Vector2(CENTER.x, CENTER.y + PIXEL_RADIUS), AXIS_COLOR, 1.0, false)

	if radar_state == RadarState.CABLE_CUT_STATIC or radar_state == RadarState.DEBUG_STATIC:
		_draw_static_interference(1.0)
		_draw_pixel_text_centered("SINAL PERDIDO", rect.size.x * 0.5, CENTER.y - 7.0, LOST_TEXT_COLOR, 2, 210.0)
		return

	# Feixe giratório de varredura.
	_draw_sweep()

	# Indicador de Norte (N).
	_draw_north_indicator()

	# Marcos e ilhas grosseiras dentro do alcance.
	_draw_landmarks()

	# Área aproximada de busca (nunca o ponto exato!).
	if has_search_area and search_radius_m > 0.0:
		_draw_search_uncertainty_circle()

	# Ruído leve e ecos falsos transitórios em medo/psicose.
	if radar_state == RadarState.PSYCHOSIS_NOISE or noise_intensity > 0.02:
		_draw_static_interference(clampf(noise_intensity * 0.35, 0.05, 0.35))
		_draw_false_echoes()

	# Barco no centro.
	_draw_boat_chevron()


func _draw_sweep() -> void:
	var trail_span: float = 0.55
	var segments: int = 8
	var poly := PackedVector2Array()
	poly.append(CENTER)
	for i: int in range(segments + 1):
		var frac: float = float(i) / float(segments)
		var ang: float = sweep_angle_rad - trail_span * (1.0 - frac)
		poly.append(CENTER + Vector2(sin(ang), -cos(ang)) * PIXEL_RADIUS)
	if poly.size() >= 3:
		draw_colored_polygon(poly, SWEEP_TRAIL_COLOR)
	var head_pt: Vector2 = CENTER + Vector2(sin(sweep_angle_rad), -cos(sweep_angle_rad)) * PIXEL_RADIUS
	draw_line(CENTER, head_pt, SWEEP_HEAD_COLOR, 1.5, false)


func _draw_north_indicator() -> void:
	var n_dir: Vector2 = Vector2(0.0, -1.0)
	if heading_up:
		var fwd: Vector2 = _safe_forward()
		var right := Vector2(-fwd.y, fwd.x)
		var world_n := Vector2(0.0, -1.0)
		var u_fwd: float = world_n.dot(fwd)
		var u_right: float = world_n.dot(right)
		n_dir = Vector2(u_right, -u_fwd).normalized()
	var n_pos: Vector2 = CENTER + n_dir * (PIXEL_RADIUS + 11.0)
	_draw_pixel_text_centered("N", n_pos.x, n_pos.y - 7.0, HEADER_COLOR, 2, 20.0)


func _draw_landmarks() -> void:
	var meters_to_px: float = PIXEL_RADIUS / maxf(radar_range_meters, 1.0)
	for entry: Dictionary in landmark_entries:
		var kind_val: int = int(entry.get("kind", 2))
		var pos_xz: Vector2 = entry.get("pos_xz", Vector2.ZERO) as Vector2
		var world_r: float = float(entry.get("radius", 8.0))
		var screen_pt: Vector2 = _project_world_xz(pos_xz)
		var rel: Vector2 = screen_pt - CENTER
		if rel.length() > PIXEL_RADIUS + 4.0:
			continue
		if kind_val == int(LandmarkMarker.LandmarkKind.DOCK):
			# Cais sempre visível como referência "casa" (âmbar).
			var r_box := Rect2(screen_pt - Vector2(4.0, 4.0), Vector2(8.0, 8.0))
			draw_rect(r_box, DOCK_COLOR, false, 2.0)
			draw_line(screen_pt + Vector2(-2.0, 0.0), screen_pt + Vector2(2.0, 0.0), DOCK_COLOR, 1.0, false)
			draw_line(screen_pt + Vector2(0.0, -2.0), screen_pt + Vector2(0.0, 2.0), DOCK_COLOR, 1.0, false)
		elif kind_val == int(LandmarkMarker.LandmarkKind.LIGHTHOUSE):
			var px_r: float = clampf(world_r * meters_to_px, 4.0, 14.0)
			draw_circle(screen_pt, px_r, LAND_COLOR)
			var pts := PackedVector2Array([
				screen_pt + Vector2(0.0, -5.0),
				screen_pt + Vector2(5.0, 0.0),
				screen_pt + Vector2(0.0, 5.0),
				screen_pt + Vector2(-5.0, 0.0),
			])
			draw_colored_polygon(pts, LIGHTHOUSE_COLOR)
		elif kind_val == int(LandmarkMarker.LandmarkKind.SECTOR_BUOY):
			draw_circle(screen_pt, 2.6, BUOY_COLOR)
		else:
			var px_r: float = clampf(world_r * meters_to_px, 3.5, 13.0)
			draw_circle(screen_pt, px_r, LAND_COLOR)


func _draw_search_uncertainty_circle() -> void:
	var meters_to_px: float = PIXEL_RADIUS / maxf(radar_range_meters, 1.0)
	var center_pt: Vector2 = _project_world_xz(search_center_xz)
	var rel: Vector2 = center_pt - CENTER
	var dist_m: float = (search_center_xz - boat_pos_xz).length()
	var px_radius: float = clampf(search_radius_m * meters_to_px, 10.0, PIXEL_RADIUS * 0.65)

	if dist_m > radar_range_meters:
		# Fora do alcance: seta discreta na borda apontando APENAS para o centro da área de incerteza.
		var edge_dir: Vector2 = rel.normalized() if rel.length_squared() > 0.0001 else Vector2(0.0, -1.0)
		var base_ang: float = atan2(edge_dir.y, edge_dir.x)
		draw_arc(CENTER, PIXEL_RADIUS - 3.0, base_ang - 0.16, base_ang + 0.16, 10, SEARCH_EDGE_COLOR, 2.5, false)
		var tip: Vector2 = CENTER + edge_dir * (PIXEL_RADIUS - 1.0)
		var side := Vector2(-edge_dir.y, edge_dir.x)
		var back: Vector2 = CENTER + edge_dir * (PIXEL_RADIUS - 10.0)
		var arrow_pts := PackedVector2Array([tip, back + side * 4.5, back - side * 4.5])
		draw_colored_polygon(arrow_pts, SEARCH_EDGE_COLOR)
		return

	# Dentro do alcance: preenche suavemente e traça segmentos tracejados sem marcar o centro.
	var fill_pts := PackedVector2Array()
	var fill_steps: int = 24
	for i: int in range(fill_steps):
		var a: float = TAU * (float(i) / float(fill_steps))
		var pt: Vector2 = center_pt + Vector2(cos(a), sin(a)) * px_radius
		var v: Vector2 = pt - CENTER
		if v.length() > PIXEL_RADIUS:
			pt = CENTER + v.normalized() * PIXEL_RADIUS
		fill_pts.append(pt)
	if fill_pts.size() >= 3:
		draw_colored_polygon(fill_pts, SEARCH_FILL_COLOR)

	var dash_count: int = 16
	var step_ang: float = TAU / float(dash_count)
	for i: int in range(dash_count):
		var a0: float = float(i) * step_ang
		var a1: float = a0 + step_ang * 0.56
		var p0: Vector2 = center_pt + Vector2(cos(a0), sin(a0)) * px_radius
		var p1: Vector2 = center_pt + Vector2(cos(a1), sin(a1)) * px_radius
		if (p0 - CENTER).length() <= PIXEL_RADIUS and (p1 - CENTER).length() <= PIXEL_RADIUS:
			draw_line(p0, p1, SEARCH_EDGE_COLOR, 2.0, false)


func _draw_false_echoes() -> void:
	for echo: Dictionary in false_echoes:
		var pos_norm: Vector2 = echo.get("pos_norm", Vector2.ZERO) as Vector2
		var alpha_val: float = clampf(float(echo.get("alpha", 0.5)), 0.0, 1.0)
		var pt: Vector2 = CENTER + pos_norm * (PIXEL_RADIUS * 0.88)
		var col := Color(NOISE_ECHO_COLOR.r, NOISE_ECHO_COLOR.g, NOISE_ECHO_COLOR.b, NOISE_ECHO_COLOR.a * alpha_val)
		draw_circle(pt, 3.2, col)


func _draw_static_interference(strength: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int((absi(static_seed) * 747796405 + 2891336453) & 0x7FFFFFFF)
	var line_count: int = int(round(strength * 28.0))
	for _i: int in range(line_count):
		var y: float = CENTER.y + rng.randf_range(-PIXEL_RADIUS, PIXEL_RADIUS)
		var dy: float = absf(y - CENTER.y)
		var half_w: float = sqrt(maxf(PIXEL_RADIUS * PIXEL_RADIUS - dy * dy, 0.0))
		if half_w < 6.0:
			continue
		var x0: float = CENTER.x + rng.randf_range(-half_w, half_w * 0.4)
		var x1: float = minf(x0 + rng.randf_range(12.0, 74.0), CENTER.x + half_w)
		var col: Color = STATIC_BRIGHT if rng.randf() > 0.35 else STATIC_DARK
		col.a *= strength
		draw_line(Vector2(x0, y), Vector2(x1, y), col, 2.0, false)

	var dot_count: int = int(round(strength * 95.0))
	for _j: int in range(dot_count):
		var ang: float = rng.randf_range(0.0, TAU)
		var r: float = sqrt(rng.randf()) * PIXEL_RADIUS
		var pt: Vector2 = CENTER + Vector2(cos(ang), sin(ang)) * r
		var col: Color = STATIC_BRIGHT if rng.randf() > 0.4 else STATIC_DARK
		col.a *= strength
		draw_rect(Rect2(pt, Vector2(3.0, 3.0)), col, true)


func _draw_boat_chevron() -> void:
	var rot_rad: float = 0.0
	if not heading_up:
		var fwd: Vector2 = _safe_forward()
		rot_rad = atan2(fwd.x, -fwd.y)
	var fwd_screen := Vector2(sin(rot_rad), -cos(rot_rad))
	var right_screen := Vector2(cos(rot_rad), sin(rot_rad))
	var pts := PackedVector2Array([
		CENTER + fwd_screen * 7.0,
		CENTER - fwd_screen * 5.0 + right_screen * 4.5,
		CENTER - fwd_screen * 2.5,
		CENTER - fwd_screen * 5.0 - right_screen * 4.5,
	])
	draw_colored_polygon(pts, BOAT_COLOR)


func _project_world_xz(world_xz: Vector2) -> Vector2:
	var rel: Vector2 = world_xz - boat_pos_xz
	var meters_to_px: float = PIXEL_RADIUS / maxf(radar_range_meters, 1.0)
	if heading_up:
		var fwd: Vector2 = _safe_forward()
		var right := Vector2(-fwd.y, fwd.x)
		var u_fwd: float = rel.dot(fwd)
		var u_right: float = rel.dot(right)
		return CENTER + Vector2(u_right, -u_fwd) * meters_to_px
	return CENTER + Vector2(rel.x, rel.y) * meters_to_px


func _safe_forward() -> Vector2:
	if boat_forward_xz.length_squared() <= 0.0001:
		return Vector2(-1.0, 0.0)
	return boat_forward_xz.normalized()


func _draw_pixel_text_centered(
	text: String,
	center_x: float,
	top_y: float,
	color: Color,
	preferred_px: int,
	max_width: float
) -> void:
	if text.is_empty():
		return
	var px_size: int = clampi(preferred_px, 1, 4)
	var total_w: int = _measure_pixel_text(text, px_size)
	while px_size > 1 and float(total_w) > max_width:
		px_size -= 1
		total_w = _measure_pixel_text(text, px_size)
	var cursor_x: float = floorf(center_x - float(total_w) * 0.5)
	var draw_y: float = floorf(top_y)
	for i: int in range(text.length()):
		var ch: String = text.substr(i, 1).to_upper()
		var glyph: Array = PIXEL_FONT.get(ch, PIXEL_FONT[" "]) as Array
		var cols: int = 3 if ch == " " else 5
		for row_idx: int in range(glyph.size()):
			var row_bits: String = str(glyph[row_idx])
			for col_idx: int in range(row_bits.length()):
				if row_bits.substr(col_idx, 1) == "1":
					draw_rect(
						Rect2(
							cursor_x + float(col_idx * px_size),
							draw_y + float(row_idx * px_size),
							float(px_size),
							float(px_size)
						),
						color,
						true
					)
		cursor_x += float(cols * px_size + px_size)


func _measure_pixel_text(text: String, px_size: int) -> int:
	var width: int = 0
	for i: int in range(text.length()):
		var ch: String = text.substr(i, 1)
		var cols: int = 3 if ch == " " else 5
		width += cols * px_size
		if i < text.length() - 1:
			width += px_size
	return width
