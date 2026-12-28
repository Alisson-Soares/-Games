class_name WeatherCycleData
extends Resource
## Resource de dados do ciclo solar e curvas/gradientes para atmosfera e clima.
## Os 5 gradientes de cor e sunset_weight_curve alimentam sky_procedural.gdshader (Etapa 2).
## As curvas de energia ambiente, névoa, luz direcional e sky_contribution alimentam a Etapa 3.

@export_group("Cycle Timing")
## Duração completa de um dia in-game (0.0 -> 1.0), em segundos reais.
@export_range(10.0, 86400.0, 1.0, "or_greater") var cycle_duration_seconds: float = 1200.0
## Quando true, sorteia o horário inicial da sessão usando allowed_start_windows.
@export var randomize_start_time: bool = true
## Horário inicial normalizado [0.0, 1.0) usado quando randomize_start_time == false.
@export_range(0.0, 0.9999, 0.001) var default_start_time: float = 0.25
## Faixas [min, max] em tempo normalizado [0.0, 1.0] para sortear o início da sessão.
## Suporta wrap por meia-noite quando x > y. Se vazio, usa a faixa padrão.
@export var allowed_start_windows: Array[Vector2] = []

@export_group("Solar Orbit")
## Inclinação do plano orbital (graus) para manter incidência oblíqua/rasante.
@export_range(-89.0, 89.0, 0.5) var sun_orbit_tilt_degrees: float = 28.0
## Deslocamento azimutal da órbita solar ao redor do eixo Y (graus).
@export_range(-180.0, 180.0, 0.5) var sun_orbit_azimuth_offset_degrees: float = 0.0

@export_group("Lunar Orbit")
## Rotação do plano orbital da Lua em torno do ponto de cruzamento com o Sol (graus).
@export_range(-180.0, 180.0, 0.5) var moon_orbit_plane_angle_degrees: float = 55.0
## Razão de cadência orbital da Lua em relação ao ciclo solar.
@export_range(0.5, 1.5, 0.005) var moon_orbit_speed_ratio: float = 0.965
## Horário normalizado do cruzamento entre as órbitas Solar e Lunar (< 0.0 reutiliza solar_eclipse_center_time).
@export_range(-1.0, 0.9999, 0.005) var moon_crossing_time_of_day: float = -1.0
## Separação angular mínima obrigatória entre Sol e Lua em dias normais sem eclipse (graus).
@export_range(10.0, 120.0, 0.5) var moon_min_normal_separation_degrees: float = 38.0
## Separação angular na qual os discos começam a se sobrepor e iniciar o Eclipse Solar (graus).
@export_range(1.0, 20.0, 0.1) var moon_eclipse_overlap_start_degrees: float = 6.5
## Separação angular de totalidade máxima do Eclipse Solar (graus).
@export_range(0.1, 10.0, 0.1) var moon_eclipse_totality_degrees: float = 1.6

@export_group("Atmosphere Curves & Gradients")
## Peso de nascer/pôr do sol em função de clampf(sun_dir.y, 0.0, 1.0): 1.0 no horizonte, 0.0 no sol alto.
@export var sunset_weight_curve: Curve = null
## Gradiente de cor principal em função de time_of_day [0.0, 1.0].
@export var core_color_gradient: Gradient = null
## Gradiente de cor do horizonte em função de time_of_day [0.0, 1.0].
@export var horizon_tint_gradient: Gradient = null
## Gradiente de cor do clarificador (arco acima do sol) em função de time_of_day [0.0, 1.0].
@export var upper_lift_color_gradient: Gradient = null
## Gradiente de tom mínimo (sombra) das nuvens em função de time_of_day [0.0, 1.0].
@export var cloud_tint_min_gradient: Gradient = null
## Gradiente de tom máximo (iluminado) das nuvens em função de time_of_day [0.0, 1.0].
@export var cloud_tint_max_gradient: Gradient = null
## Curva de energia ambiente (domínio time_of_day [0.0, 1.0]).
@export var ambient_energy_curve: Curve = null
## Curva de energia/escala da névoa (domínio time_of_day [0.0, 1.0]).
@export var fog_energy_curve: Curve = null
## Curva de fator da energia direcional de superfície (domínio time_of_day [0.0, 1.0]).
@export var sun_energy_curve: Curve = null
## Curva de ambient_light_sky_contribution (domínio time_of_day [0.0, 1.0]).
@export var sky_contribution_curve: Curve = null

@export_group("Rare Events Rules")
## Cooldown mínimo independente em dias in-game para o Eclipse Solar Total.
@export var solar_eclipse_min_cooldown_days: int = 45
## Cooldown mínimo independente em dias in-game para a Lua de Sangue.
@export var blood_moon_min_cooldown_days: int = 45
## Probabilidade diária de Eclipse Solar após cumprir o cooldown mínimo.
@export_range(0.0, 1.0, 0.005) var solar_eclipse_daily_chance: float = 0.08
## Probabilidade por noite de Lua de Sangue após cumprir o cooldown mínimo.
@export_range(0.0, 1.0, 0.005) var blood_moon_daily_chance: float = 0.08
## Contagem inicial de dias desde o último Eclipse Solar (0 = início limpo).
@export var initial_days_since_solar_eclipse: int = 0
## Contagem inicial de dias desde a última Lua de Sangue (0 = início limpo).
@export var initial_days_since_blood_moon: int = 0
## Horário normalizado do ápice da totalidade do Eclipse Solar.
@export_range(0.30, 0.70, 0.005) var solar_eclipse_center_time: float = 0.50
## Meia-largura normalizada do envelope do Eclipse Solar (~1.8 min em ciclo de 20 min).
@export_range(0.015, 0.12, 0.005) var solar_eclipse_half_width: float = 0.045

@export_group("Solar Eclipse Visuals")
@export var solar_eclipse_corona_color: Color = Color(0.76, 0.84, 0.94, 1.0)
@export var solar_eclipse_sky_top_color: Color = Color(0.010, 0.013, 0.022, 1.0)
@export var solar_eclipse_horizon_color: Color = Color(0.045, 0.058, 0.080, 1.0)
@export var solar_eclipse_fog_color: Color = Color(0.032, 0.042, 0.058, 1.0)
@export_range(0.0, 1.0, 0.01) var solar_eclipse_sun_energy_scale: float = 0.04
@export_range(0.0, 1.0, 0.01) var solar_eclipse_ambient_scale: float = 0.22
@export_range(0.0, 1.0, 0.01) var solar_eclipse_sky_contribution_scale: float = 0.10
@export_range(0.0, 0.5, 0.01) var solar_eclipse_fog_height_density_boost: float = 0.08

@export_group("Blood Moon Visuals")
@export var blood_moon_color: Color = Color(0.58, 0.26, 0.22, 1.0)
@export var blood_moon_halo_color: Color = Color(0.30, 0.13, 0.12, 1.0)
@export var blood_moon_sky_top_color: Color = Color(0.026, 0.014, 0.018, 1.0)
@export var blood_moon_horizon_color: Color = Color(0.11, 0.055, 0.058, 1.0)
@export var blood_moon_fog_color: Color = Color(0.068, 0.036, 0.040, 1.0)
@export_range(0.1, 1.5, 0.01) var blood_moon_light_energy_scale: float = 0.90
@export var blood_moon_ambient_color: Color = Color(0.16, 0.095, 0.10, 1.0)


static func create_default() -> WeatherCycleData:
	var data := WeatherCycleData.new()
	data.ensure_defaults()
	return data


static func normalize_time(value: float) -> float:
	var t: float = fposmod(value, 1.0)
	if t >= 1.0 or t < 0.0 or is_nan(t) or is_inf(t):
		return 0.0
	return t


func ensure_defaults() -> void:
	if sunset_weight_curve == null:
		sunset_weight_curve = _build_curve([
			Vector2(0.00, 1.00),
			Vector2(0.12, 0.85),
			Vector2(0.28, 0.25),
			Vector2(0.45, 0.00),
			Vector2(1.00, 0.00),
		])
	var color_offsets: Array[float] = [
		0.00, 0.18, 0.25, 0.36, 0.50, 0.64, 0.75, 0.82, 1.00,
	]
	if core_color_gradient == null:
		core_color_gradient = _build_gradient(color_offsets, [
			Color(0.55, 0.68, 0.88, 1.0),
			Color(0.55, 0.68, 0.88, 1.0),
			Color(0.92, 0.82, 0.86, 1.0),
			Color(0.89, 0.93, 0.98, 1.0),
			Color(0.89, 0.93, 0.98, 1.0),
			Color(0.89, 0.93, 0.98, 1.0),
			Color(0.92, 0.79, 0.82, 1.0),
			Color(0.55, 0.68, 0.88, 1.0),
			Color(0.55, 0.68, 0.88, 1.0),
		])
	if horizon_tint_gradient == null:
		horizon_tint_gradient = _build_gradient(color_offsets, [
			Color(0.055, 0.085, 0.125, 1.0),
			Color(0.055, 0.085, 0.125, 1.0),
			Color(0.35, 0.17, 0.23, 1.0),
			Color(0.40, 0.50, 0.59, 1.0),
			Color(0.40, 0.50, 0.59, 1.0),
			Color(0.40, 0.50, 0.59, 1.0),
			Color(0.36, 0.15, 0.20, 1.0),
			Color(0.055, 0.085, 0.125, 1.0),
			Color(0.055, 0.085, 0.125, 1.0),
		])
	if upper_lift_color_gradient == null:
		upper_lift_color_gradient = _build_gradient(color_offsets, [
			Color(0.10, 0.15, 0.22, 1.0),
			Color(0.10, 0.15, 0.22, 1.0),
			Color(0.96, 0.89, 0.92, 1.0),
			Color(0.94, 0.97, 1.00, 1.0),
			Color(0.94, 0.97, 1.00, 1.0),
			Color(0.94, 0.97, 1.00, 1.0),
			Color(0.96, 0.88, 0.90, 1.0),
			Color(0.10, 0.15, 0.22, 1.0),
			Color(0.10, 0.15, 0.22, 1.0),
		])
	if cloud_tint_min_gradient == null:
		cloud_tint_min_gradient = _build_gradient(color_offsets, [
			Color(0.05, 0.075, 0.115, 1.0),
			Color(0.05, 0.075, 0.115, 1.0),
			Color(0.46, 0.28, 0.34, 1.0),
			Color(0.51, 0.60, 0.69, 1.0),
			Color(0.51, 0.60, 0.69, 1.0),
			Color(0.51, 0.60, 0.69, 1.0),
			Color(0.45, 0.25, 0.30, 1.0),
			Color(0.05, 0.075, 0.115, 1.0),
			Color(0.05, 0.075, 0.115, 1.0),
		])
	if cloud_tint_max_gradient == null:
		cloud_tint_max_gradient = _build_gradient(color_offsets, [
			Color(0.14, 0.19, 0.27, 1.0),
			Color(0.14, 0.19, 0.27, 1.0),
			Color(0.75, 0.59, 0.65, 1.0),
			Color(0.79, 0.85, 0.90, 1.0),
			Color(0.79, 0.85, 0.90, 1.0),
			Color(0.79, 0.85, 0.90, 1.0),
			Color(0.73, 0.55, 0.60, 1.0),
			Color(0.14, 0.19, 0.27, 1.0),
			Color(0.14, 0.19, 0.27, 1.0),
		])
	if ambient_energy_curve == null:
		ambient_energy_curve = _build_curve([
			Vector2(0.00, 0.24),
			Vector2(0.17, 0.22),
			Vector2(0.22, 0.14),
			Vector2(0.25, 0.16),
			Vector2(0.31, 0.42),
			Vector2(0.40, 0.64),
			Vector2(0.50, 0.68),
			Vector2(0.60, 0.64),
			Vector2(0.69, 0.42),
			Vector2(0.75, 0.16),
			Vector2(0.78, 0.14),
			Vector2(0.83, 0.22),
			Vector2(1.00, 0.24),
		])
	if fog_energy_curve == null:
		fog_energy_curve = _build_curve([
			Vector2(0.00, 0.25),
			Vector2(0.18, 0.24),
			Vector2(0.25, 0.48),
			Vector2(0.34, 0.84),
			Vector2(0.50, 1.00),
			Vector2(0.66, 0.84),
			Vector2(0.75, 0.48),
			Vector2(0.82, 0.24),
			Vector2(1.00, 0.25),
		])
	if sun_energy_curve == null:
		sun_energy_curve = _build_curve([
			Vector2(0.00, 0.26),
			Vector2(0.18, 0.24),
			Vector2(0.25, 0.04),
			Vector2(0.30, 0.62),
			Vector2(0.40, 0.94),
			Vector2(0.50, 1.00),
			Vector2(0.60, 0.94),
			Vector2(0.70, 0.62),
			Vector2(0.75, 0.04),
			Vector2(0.82, 0.24),
			Vector2(1.00, 0.26),
		])
	if sky_contribution_curve == null:
		sky_contribution_curve = _build_curve([
			Vector2(0.00, 0.00),
			Vector2(0.18, 0.00),
			Vector2(0.24, 0.05),
			Vector2(0.28, 0.12),
			Vector2(0.38, 0.40),
			Vector2(0.50, 0.46),
			Vector2(0.62, 0.40),
			Vector2(0.72, 0.12),
			Vector2(0.76, 0.05),
			Vector2(0.82, 0.00),
			Vector2(1.00, 0.00),
		])
	solar_eclipse_min_cooldown_days = maxi(solar_eclipse_min_cooldown_days, 1)
	blood_moon_min_cooldown_days = maxi(blood_moon_min_cooldown_days, 1)
	initial_days_since_solar_eclipse = maxi(initial_days_since_solar_eclipse, 0)
	initial_days_since_blood_moon = maxi(initial_days_since_blood_moon, 0)
	solar_eclipse_half_width = clampf(solar_eclipse_half_width, 0.01, 0.20)
	moon_orbit_speed_ratio = clampf(moon_orbit_speed_ratio, 0.5, 1.5)
	moon_min_normal_separation_degrees = clampf(moon_min_normal_separation_degrees, 10.0, 150.0)
	moon_eclipse_overlap_start_degrees = clampf(moon_eclipse_overlap_start_degrees, 1.0, 30.0)
	moon_eclipse_totality_degrees = clampf(moon_eclipse_totality_degrees, 0.1, moon_eclipse_overlap_start_degrees - 0.1)


func get_effective_duration() -> float:
	return maxf(cycle_duration_seconds, 1.0)


func sample_curve_safe(curve: Curve, offset: float, fallback: float = 0.0) -> float:
	if curve == null or curve.point_count == 0:
		return fallback
	return curve.sample_baked(clampf(offset, 0.0, 1.0))


func sample_gradient_safe(gradient: Gradient, offset: float, fallback: Color = Color.WHITE) -> Color:
	if gradient == null or gradient.get_point_count() == 0:
		return fallback
	return gradient.sample(clampf(offset, 0.0, 1.0))


func pick_start_time(
	prefer_daytime: bool,
	align_to_preference: bool,
	rng: RandomNumberGenerator = null
) -> float:
	var generator: RandomNumberGenerator = rng
	if generator == null:
		generator = RandomNumberGenerator.new()
		generator.randomize()

	if not randomize_start_time:
		var fixed_time: float = normalize_time(default_start_time)
		if align_to_preference:
			var is_day: bool = fixed_time >= 0.25 and fixed_time < 0.75
			if is_day != prefer_daytime:
				return 0.50 if prefer_daytime else 0.0
		return fixed_time

	var base_segments: Array[Vector2] = []
	var fixed_points: Array[float] = []

	if allowed_start_windows.is_empty():
		if align_to_preference:
			if prefer_daytime:
				base_segments.append(Vector2(0.28, 0.72))
			else:
				base_segments.append(Vector2(0.78, 1.0))
				base_segments.append(Vector2(0.0, 0.22))
		else:
			base_segments.append(Vector2(0.0, 1.0))
	else:
		for raw_window: Vector2 in allowed_start_windows:
			var a: float = clampf(raw_window.x, 0.0, 1.0)
			var b: float = clampf(raw_window.y, 0.0, 1.0)
			if is_equal_approx(a, b):
				fixed_points.append(normalize_time(a))
			elif a < b:
				base_segments.append(Vector2(a, b))
			else:
				if a < 1.0:
					base_segments.append(Vector2(a, 1.0))
				if b > 0.0:
					base_segments.append(Vector2(0.0, b))

		if base_segments.is_empty() and fixed_points.is_empty():
			base_segments.append(Vector2(0.0, 1.0))

	var chosen_segments: Array[Vector2] = base_segments
	var chosen_points: Array[float] = fixed_points

	if align_to_preference and not allowed_start_windows.is_empty():
		var pref_bounds: Array[Vector2] = []
		if prefer_daytime:
			pref_bounds.append(Vector2(0.25, 0.75))
		else:
			pref_bounds.append(Vector2(0.0, 0.25))
			pref_bounds.append(Vector2(0.75, 1.0))
		var intersected_segments: Array[Vector2] = []
		for seg: Vector2 in base_segments:
			for bound: Vector2 in pref_bounds:
				var start_v: float = maxf(seg.x, bound.x)
				var end_v: float = minf(seg.y, bound.y)
				if end_v > start_v:
					intersected_segments.append(Vector2(start_v, end_v))

		var intersected_points: Array[float] = []
		for pt: float in fixed_points:
			var pt_is_day: bool = pt >= 0.25 and pt < 0.75
			if pt_is_day == prefer_daytime:
				intersected_points.append(pt)

		if not intersected_segments.is_empty() or not intersected_points.is_empty():
			chosen_segments = intersected_segments
			chosen_points = intersected_points

	var total_length: float = 0.0
	for seg: Vector2 in chosen_segments:
		total_length += maxf(seg.y - seg.x, 0.0)

	if total_length > 0.0:
		var pick: float = generator.randf() * total_length
		var accum: float = 0.0
		for seg: Vector2 in chosen_segments:
			var seg_len: float = maxf(seg.y - seg.x, 0.0)
			if pick <= accum + seg_len:
				return normalize_time(seg.x + (pick - accum))
			accum += seg_len
		return normalize_time(chosen_segments[chosen_segments.size() - 1].x)

	if not chosen_points.is_empty():
		var idx: int = generator.randi_range(0, chosen_points.size() - 1)
		return normalize_time(chosen_points[idx])

	return 0.50 if prefer_daytime else 0.0


static func _build_curve(points: Array[Vector2]) -> Curve:
	var curve := Curve.new()
	curve.min_value = 0.0
	curve.max_value = 1.0
	for pt: Vector2 in points:
		curve.add_point(pt)
	curve.bake()
	return curve


static func _build_gradient(offsets: Array[float], colors: Array[Color]) -> Gradient:
	var gradient := Gradient.new()
	var count: int = mini(offsets.size(), colors.size())
	if count == 0:
		return gradient
	var off_arr := PackedFloat32Array()
	var col_arr := PackedColorArray()
	for i: int in range(count):
		off_arr.append(offsets[i])
		col_arr.append(colors[i])
	gradient.offsets = off_arr
	gradient.colors = col_arr
	return gradient
