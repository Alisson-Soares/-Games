extends SceneTree

const MAIN_SCENE_PATH: String = "res://core/main.tscn"
const CYCLE_RES_PATH: String = "res://weather/default_weather_cycle.tres"
const TEST_CFG_PATH: String = "user://verify_stage6_rare_events.cfg"


func _initialize() -> void:
	var ok: bool = true
	var main_packed: PackedScene = load(MAIN_SCENE_PATH) as PackedScene
	if main_packed == null:
		printerr("[VERIFY_STAGE6] FAIL: Could not load main scene")
		quit(1)
		return

	var main_node: Node = main_packed.instantiate()
	root.add_child(main_node)
	await process_frame
	await process_frame

	var weather: WeatherSystem = main_node.get_node_or_null(NodePath("Weather")) as WeatherSystem
	var hud: HUDController = main_node.get_node_or_null(NodePath("HUD")) as HUDController
	var menu_mgr: MenuManager = main_node.get_node_or_null(NodePath("MenuManager")) as MenuManager
	var debug_panel: DebugPanel = menu_mgr.get_debug_panel() as DebugPanel if menu_mgr != null else null

	ok = _check(weather != null, "WeatherSystem node missing") and ok
	ok = _check(hud != null, "HUDController node missing") and ok
	ok = _check(menu_mgr != null, "MenuManager node missing") and ok
	ok = _check(debug_panel != null, "DebugPanel node missing") and ok

	if ok:
		ok = _verify_debug_panel(debug_panel, weather, menu_mgr) and ok
		ok = _verify_cycle_resource_preserved(weather) and ok
		ok = _verify_rain_layers(weather) and ok
		ok = _verify_hud_polish(hud) and ok
		ok = _verify_stage1_to_5_invariants_and_moon_orbit(weather) and ok

	if FileAccess.file_exists(TEST_CFG_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG_PATH))

	main_node.queue_free()
	await process_frame

	if ok:
		print("STAGE6_OK")
		quit(0)
	else:
		printerr("[VERIFY_STAGE6] FAILED")
		quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		printerr("[VERIFY_STAGE6] FAIL: %s" % msg)
		return false
	return true


func _verify_debug_panel(panel: DebugPanel, weather: WeatherSystem, menu_mgr: MenuManager) -> bool:
	var ok: bool = true

	# Isolate persistence path during test
	var prev_persist: bool = weather.persist_rare_event_timers
	var prev_path: String = weather.rare_event_state_path
	weather.persist_rare_event_timers = true
	weather.rare_event_state_path = TEST_CFG_PATH
	if FileAccess.file_exists(TEST_CFG_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG_PATH))

	# Verify no duplicate buttons by text in debug panel
	var btn_counts: Dictionary = {}
	_count_buttons_recursive(panel, btn_counts)
	for label_txt: String in btn_counts.keys():
		var cnt: int = int(btn_counts[label_txt])
		ok = _check(cnt == 1, "Duplicate debug button text '%s' (%dx)" % [label_txt, cnt]) and ok

	# Reveal debug tab via Konami sequence simulation is already handled by MenuManager; ensure open
	menu_mgr.open_choices_menu(MenuManager.Screen.MAIN_MENU)
	menu_mgr.reveal_debug_tab(true)
	ok = _check(debug_panel_visible(panel), "DebugPanel should be visible after reveal_debug_tab") and ok
	ok = _check(not panel.is_debug_save_persistence_enabled(), "Debug save persistence toggle must default to OFF") and ok

	# Solar time presets
	for t_val: float in [0.25, 0.50, 0.75, 0.79, 0.00]:
		panel.set_solar_time(t_val)
		ok = _check(absf(weather.get_time_of_day() - t_val) < 0.002, "set_solar_time(%.2f) mismatch: got %.4f" % [t_val, weather.get_time_of_day()]) and ok

	# Clock toggle & time scale
	panel.set_solar_clock_enabled(false)
	ok = _check(not weather.solar_clock_enabled, "solar_clock_enabled toggle off failed") and ok
	panel.set_solar_clock_enabled(true)
	ok = _check(weather.solar_clock_enabled, "solar_clock_enabled toggle on failed") and ok

	panel.select_debug_time_scale(10.0)
	ok = _check(is_equal_approx(weather.get_debug_time_scale(), 10.0), "debug_time_scale 10x failed") and ok
	panel.select_debug_time_scale(60.0)
	ok = _check(is_equal_approx(weather.get_debug_time_scale(), 60.0), "debug_time_scale 60x failed") and ok

	# Advance clock manually with paused=false and 60x scale
	weather.set_simulation_paused(false)
	weather.set_weather(WeatherSystem.WeatherState.DAY, true)
	panel.set_solar_time(0.50)
	var before_t: float = weather.get_time_of_day()
	weather._advance_solar_clock(1.0) # 1s * 60x / 1200s = +0.05
	var after_t: float = weather.get_time_of_day()
	ok = _check(absf((after_t - before_t) - 0.05) < 0.002, "Expected +0.05 time advance at 60x scale, got %.4f" % (after_t - before_t)) and ok

	# Penumbra darkness override affects twilight/dusk (0.79, 0.75) and leaves midday (0.50) unchanged
	weather.set_weather(WeatherSystem.WeatherState.DAY, true)
	panel.set_solar_time(0.50)
	panel.set_debug_penumbra_darkness(1.0)
	var mid_amb_1: float = weather.get_surface_ambient_energy()
	panel.set_debug_penumbra_darkness(2.0)
	var mid_amb_2: float = weather.get_surface_ambient_energy()
	ok = _check(absf(mid_amb_2 - mid_amb_1) < 0.001, "Penumbra override should not alter midday ambient energy (%.3f vs %.3f)" % [mid_amb_1, mid_amb_2]) and ok

	panel.set_solar_time(0.75)
	panel.set_debug_penumbra_darkness(1.0)
	var dusk_amb_1: float = weather.get_surface_ambient_energy()
	panel.set_debug_penumbra_darkness(2.0)
	var dusk_amb_dark: float = weather.get_surface_ambient_energy()
	panel.set_debug_penumbra_darkness(0.5)
	var dusk_amb_bright: float = weather.get_surface_ambient_energy()
	ok = _check(dusk_amb_dark < dusk_amb_1 and dusk_amb_bright > dusk_amb_1, "Penumbra override failed at sunset: bright=%.3f base=%.3f dark=%.3f" % [dusk_amb_bright, dusk_amb_1, dusk_amb_dark]) and ok

	panel.set_solar_time(0.79)
	panel.set_debug_penumbra_darkness(1.0)
	var tw_amb_1: float = weather.get_surface_ambient_energy()
	panel.set_debug_penumbra_darkness(2.0)
	var tw_amb_dark: float = weather.get_surface_ambient_energy()
	ok = _check(tw_amb_dark < tw_amb_1, "Penumbra override failed at twilight 0.79: base=%.3f dark=%.3f" % [tw_amb_1, tw_amb_dark]) and ok

	# Reset debug overrides
	panel.reset_weather_debug_overrides()
	ok = _check(is_equal_approx(weather.get_debug_time_scale(), 1.0), "Reset Debug did not restore debug_time_scale to 1.0") and ok
	ok = _check(is_equal_approx(weather.get_debug_penumbra_darkness(), 1.0), "Reset Debug did not restore debug_penumbra_darkness to 1.0") and ok

	# Day advance & cooldown resets WITHOUT writing cfg (toggle OFF)
	var base_day: int = weather.get_day_count()
	panel.advance_debug_days(1)
	panel.advance_debug_days(15)
	panel.advance_debug_days(45)
	ok = _check(weather.get_day_count() == base_day + 61, "advance_debug_days mismatch: expected %d got %d" % [base_day + 61, weather.get_day_count()]) and ok
	ok = _check(weather.is_solar_eclipse_eligible() and weather.is_blood_moon_eligible(), "Expected both rare events eligible after +61d") and ok

	panel.reset_solar_eclipse_cooldown()
	ok = _check(weather.get_days_since_last_solar_eclipse() == 0 and not weather.is_solar_eclipse_eligible(), "Solar cooldown reset failed") and ok
	ok = _check(weather.is_blood_moon_eligible(), "Blood moon eligibility should remain independent after solar cooldown reset") and ok

	panel.reset_blood_moon_cooldown()
	ok = _check(weather.get_days_since_last_blood_moon() == 0 and not weather.is_blood_moon_eligible(), "Blood moon cooldown reset failed") and ok
	ok = _check(not FileAccess.file_exists(TEST_CFG_PATH), "Debug actions wrote .cfg even though persistence toggle is OFF") and ok

	# Orbital telemetry text
	panel.refresh_readout()
	var tele: String = panel.get_orbital_telemetry_text()
	for token: String in ["sun.y=", "moon.y=", "sep=", "overlap=", "ecl=", "blood=", "horE=", "rain="]:
		ok = _check(tele.contains(token), "Telemetry missing token '%s': %s" % [token, tele]) and ok

	# Restore paused state when leaving menu
	weather.set_simulation_paused(true)
	weather.persist_rare_event_timers = prev_persist
	weather.rare_event_state_path = prev_path
	return ok


func debug_panel_visible(panel: DebugPanel) -> bool:
	return panel != null and panel.is_visible_in_tree()


func _count_buttons_recursive(node: Node, counts: Dictionary) -> void:
	if node is Button and not (node is CheckButton):
		var txt: String = (node as Button).text.strip_edges()
		if txt != "":
			counts[txt] = int(counts.get(txt, 0)) + 1
	for child: Node in node.get_children():
		_count_buttons_recursive(child, counts)


func _verify_cycle_resource_preserved(weather: WeatherSystem) -> bool:
	var res: WeatherCycleData = ResourceLoader.load(CYCLE_RES_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as WeatherCycleData
	var ok: bool = _check(res != null, "Could not reload default_weather_cycle.tres")
	if ok:
		ok = _check(is_equal_approx(res.cycle_duration_seconds, 1200.0), "default_weather_cycle.tres cycle_duration_seconds altered: %.2f" % res.cycle_duration_seconds) and ok
	if weather.cycle_data != null:
		ok = _check(is_equal_approx(weather.cycle_data.cycle_duration_seconds, 1200.0), "Runtime cycle_data.cycle_duration_seconds altered: %.2f" % weather.cycle_data.cycle_duration_seconds) and ok
	return ok


func _verify_rain_layers(weather: WeatherSystem) -> bool:
	var ok: bool = true
	var layers: Array[GPUParticles3D] = weather.get_rain_layer_nodes()
	ok = _check(layers.size() == 3, "Expected 3 rain GPUParticles3D layers, got %d" % layers.size()) and ok
	for layer: GPUParticles3D in layers:
		ok = _check(layer.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s cast_shadow must be OFF" % layer.name) and ok
		ok = _check(layer.visibility_aabb.size.x > 0.0 and layer.visibility_aabb.size.y > 0.0 and layer.visibility_aabb.size.z > 0.0, "%s invalid visibility_aabb" % layer.name) and ok

	# Shared wind vector between far and near layers
	var far_proc: ParticleProcessMaterial = weather.rain_particles.process_material as ParticleProcessMaterial
	var near_proc: ParticleProcessMaterial = weather.rain_near_particles.process_material as ParticleProcessMaterial
	ok = _check(far_proc != null and near_proc != null, "Missing ParticleProcessMaterial on rain layers") and ok
	if far_proc != null and near_proc != null:
		ok = _check(far_proc.direction.normalized().distance_to(near_proc.direction.normalized()) < 0.001, "Far and near rain layers must share the same wind direction") and ok

	# Inactive in DAY / NIGHT
	weather.set_night_rain_override(false, true)
	weather.set_weather(WeatherSystem.WeatherState.DAY, true)
	weather.update_rain_particles(Vector3(0.0, 2.0, 0.0), 0.0, 0.0, false)
	for layer: GPUParticles3D in layers:
		ok = _check(not layer.emitting and not layer.visible, "%s must be inactive in DAY" % layer.name) and ok

	weather.set_weather(WeatherSystem.WeatherState.NIGHT, true)
	weather.update_rain_particles(Vector3(0.0, 2.0, 0.0), 0.0, 0.0, false)
	for layer: GPUParticles3D in layers:
		ok = _check(not layer.emitting and not layer.visible, "%s must be inactive in NIGHT" % layer.name) and ok

	# Active in RAIN (open ocean vs inside cabin)
	weather.set_weather(WeatherSystem.WeatherState.RAIN, true)
	weather.update_rain_particles(Vector3(50.0, 2.0, 50.0), 0.0, 0.0, false)
	var open_inner: float = near_proc.emission_ring_inner_radius if near_proc != null else 0.0
	for layer: GPUParticles3D in layers:
		ok = _check(layer.emitting and layer.visible, "%s must be active in RAIN" % layer.name) and ok

	# Cabin clearance widens inner radius
	weather.update_rain_particles(Vector3(50.0, 2.0, 50.0), 0.0, 0.0, true)
	var cabin_inner: float = near_proc.emission_ring_inner_radius if near_proc != null else 0.0
	ok = _check(cabin_inner > open_inner, "Rain near inner radius should expand inside cabin (%.2f -> %.2f)" % [open_inner, cabin_inner]) and ok

	# Active in night_rain_override
	weather.set_night_rain_override(true, true)
	weather.update_rain_particles(Vector3(0.0, 2.0, 0.0), 0.0, 0.0, false)
	for layer: GPUParticles3D in layers:
		ok = _check(layer.emitting and layer.visible, "%s must be active in night_rain_override" % layer.name) and ok

	# Hidden/stopped when submerged (blend or depth below water level)
	weather.update_rain_particles(Vector3(0.0, 2.0, 0.0), 0.8, 0.0, false)
	for layer: GPUParticles3D in layers:
		ok = _check(not layer.emitting and not layer.visible, "%s must stop/hide when underwater_blend >= 0.25" % layer.name) and ok

	weather.update_rain_particles(Vector3(0.0, -3.0, 0.0), 0.0, 0.0, false)
	for layer: GPUParticles3D in layers:
		ok = _check(not layer.emitting and not layer.visible, "%s must stop/hide when camera is below water level" % layer.name) and ok

	# Restore clean daytime state
	weather.set_night_rain_override(false, true)
	weather.set_weather(WeatherSystem.WeatherState.DAY, true)
	return ok


func _verify_hud_polish(hud: HUDController) -> bool:
	var ok: bool = true
	ok = _check(hud.overlay_root != null, "OverlayRoot missing") and ok
	if hud.overlay_root != null:
		ok = _check(_all_controls_mouse_ignore(hud.overlay_root), "All HUD overlay controls must have MOUSE_FILTER_IGNORE") and ok

	# Saturation reduced compared to legacy electric cyan (0.42, 0.80, 0.96)
	var old_cyan := Color(0.42, 0.80, 0.96, 1.0)
	ok = _check(HUDController.OXYGEN_COLOR_NORMAL.s < old_cyan.s, "Oxygen normal color saturation not reduced (%.3f vs %.3f)" % [HUDController.OXYGEN_COLOR_NORMAL.s, old_cyan.s]) and ok

	# Desaturation shader attached on hotbar buoy frame & item icon
	var hotbar: HotbarUI = hud.get_hotbar_ui()
	ok = _check(hotbar != null, "HotbarUI missing") and ok
	if hotbar != null:
		var slot0: HotbarSlotUI = hotbar.get_slot_ui(0)
		ok = _check(slot0 != null, "HotbarSlotUI[0] missing") and ok
		if slot0 != null:
			var buoy: TextureRect = slot0.get_node_or_null(NodePath("BuoyFrame")) as TextureRect
			var icon: TextureRect = slot0.get_node_or_null(NodePath("ItemIcon")) as TextureRect
			ok = _check(buoy != null and buoy.material is ShaderMaterial, "BuoyFrame must use desaturation ShaderMaterial") and ok
			ok = _check(icon != null and icon.material is ShaderMaterial, "ItemIcon must use desaturation ShaderMaterial") and ok

			# Active opacity > inactive opacity
			slot0.set_hotbar_disabled(false)
			slot0.set_swap_source(false)
			slot0.set_hold_progress(0.0)
			slot0.refresh_visuals()
			var inactive_alpha: float = slot0.modulate.a
			slot0.set_swap_source(true)
			var active_alpha: float = slot0.modulate.a
			slot0.set_swap_source(false)
			ok = _check(active_alpha > inactive_alpha and inactive_alpha <= 0.75 and active_alpha >= 0.92, "Hotbar active/inactive opacity invalid: inactive=%.2f active=%.2f" % [inactive_alpha, active_alpha]) and ok

	# Oxygen bar full vs critical (< 10%) + edge vignette
	hud._on_oxygen_changed(100.0, 100.0, 1.0)
	var full_alpha: float = hud.oxygen_bar_container.modulate.a
	hud._on_oxygen_changed(8.0, 100.0, 0.08)
	var agony_alpha: float = hud.oxygen_bar_container.modulate.a
	var fill_style: StyleBoxFlat = hud.oxygen_bar.get_theme_stylebox(&"fill") as StyleBoxFlat
	ok = _check(agony_alpha > full_alpha and is_equal_approx(agony_alpha, 1.0), "Oxygen bar alpha should increase to 1.0 in agony (full=%.2f agony=%.2f)" % [full_alpha, agony_alpha]) and ok
	ok = _check(fill_style != null and fill_style.bg_color == HUDController.OXYGEN_COLOR_AGONY, "Oxygen bar must use OXYGEN_COLOR_AGONY below 10%") and ok

	hud._on_agony_changed(0.75)
	var vig_mat: ShaderMaterial = hud.agony_vignette.material as ShaderMaterial
	ok = _check(vig_mat != null and float(vig_mat.get_shader_parameter(&"intensity")) >= 0.74, "Agony vignette did not receive intensity") and ok
	hud._on_agony_changed(0.0)
	hud._on_oxygen_changed(100.0, 100.0, 1.0)
	return ok


func _all_controls_mouse_ignore(node: Control) -> bool:
	if node.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		printerr("[VERIFY_STAGE6] Non-IGNORE mouse_filter (%d) on %s" % [node.mouse_filter, node.get_path()])
		return false
	for child: Node in node.get_children():
		if child is Control:
			if not _all_controls_mouse_ignore(child as Control):
				return false
	return true


func _verify_stage1_to_5_invariants_and_moon_orbit(weather: WeatherSystem) -> bool:
	var ok: bool = true
	var env: Environment = weather.get_runtime_environment()
	ok = _check(env != null and env.tonemap_mode == Environment.TONE_MAPPER_AGX, "Expected TONE_MAPPER_AGX") and ok
	ok = _check(env != null and env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY, "Expected AMBIENT_SOURCE_SKY") and ok
	var data: WeatherCycleData = weather.get_cycle_data()
	ok = _check(data.solar_eclipse_min_cooldown_days == 45 and data.blood_moon_min_cooldown_days == 45, "Expected 45d rare event cooldowns") and ok

	# Mutual exclusion check
	weather.set_weather(WeatherSystem.WeatherState.DAY, true)
	weather.set_time_of_day(0.50)
	weather.force_solar_eclipse(true, false)
	ok = _check(weather.get_solar_eclipse_weight() > 0.5 and weather.get_blood_moon_weight() == 0.0, "Solar eclipse active check failed") and ok
	weather.set_weather(WeatherSystem.WeatherState.NIGHT, true)
	weather.set_time_of_day(0.0)
	weather.force_blood_moon(true, false)
	ok = _check(weather.get_blood_moon_weight() > 0.5 and weather.get_solar_eclipse_weight() == 0.0, "Blood moon mutual exclusion check failed") and ok
	weather.clear_rare_event()

	# Read-only observation of moon normal separation threshold (38 deg) over 60 days
	weather.set_weather(WeatherSystem.WeatherState.DAY, true)
	var min_sep: float = 180.0
	var clamp_hits: int = 0
	var prev_dir: Vector3 = Vector3.ZERO
	var max_step_deg: float = 0.0
	for day_i: int in range(60):
		for step_i: int in range(24):
			weather.apply_rare_event_state({"day_count": day_i})
			weather.set_time_of_day(float(step_i) / 24.0)
			var sep: float = weather.get_sun_moon_separation_degrees()
			min_sep = minf(min_sep, sep)
			if sep <= data.moon_min_normal_separation_degrees + 10.0:
				clamp_hits += 1
			var m_dir: Vector3 = weather.get_moon_direction()
			if prev_dir != Vector3.ZERO:
				var step_deg: float = rad_to_deg(acos(clampf(prev_dir.dot(m_dir), -1.0, 1.0)))
				max_step_deg = maxf(max_step_deg, step_deg)
			prev_dir = m_dir
	print("[MOON_OBS] ratio=%.3f min_sep=%.2f° hits_near_38deg=%d max_1h_step=%.2f°" % [
		data.moon_orbit_speed_ratio, min_sep, clamp_hits, max_step_deg
	])
	return ok
