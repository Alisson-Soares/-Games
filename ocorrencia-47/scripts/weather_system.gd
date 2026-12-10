extends Node3D
class_name WeatherSystem

enum WeatherState {
	DAY,
	NIGHT,
	RAIN,
}

signal weather_changed(new_state: WeatherState)

@export var water_atmosphere: Node
@export var camera_controller: Node3D
@export var sun_light: DirectionalLight3D
@export var ocean: Node3D
@export var base_fog_distance: float = 115.0
@export var transition_speed: float = 2.6
@export var cloud_cluster_count: int = 16

var current_weather: WeatherState = WeatherState.DAY

var _cloud_layer: MultiMeshInstance3D
var _cloud_multimesh: MultiMesh
var _cloud_mat: StandardMaterial3D
var _rain_particles: GPUParticles3D
var _rain_audio: AudioStreamPlayer

var _puff_cluster_idx := PackedInt32Array()
var _puff_local_offset := PackedVector3Array()
var _puff_scale := PackedVector3Array()
var _cluster_offset := PackedVector3Array()
var _cluster_speed := PackedFloat32Array()

var _current_profile: Dictionary = {}
var _target_profile: Dictionary = {}
var _active_fog_end: float = 115.0
var _settings: Node
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	# Run after CameraRig (10) and before WaterAtmosphere (20)
	process_physics_priority = 15
	_rng.seed = 4709

	if water_atmosphere == null:
		water_atmosphere = get_node_or_null("../WaterAtmosphere")
	if camera_controller == null:
		camera_controller = get_node_or_null("../CameraRig") as Node3D
	if sun_light == null:
		sun_light = get_node_or_null("../DirectionalLight3D") as DirectionalLight3D
	if ocean == null:
		ocean = get_node_or_null("../Ocean") as Node3D

	_settings = get_node_or_null("/root/GameSettings")
	if _settings != null:
		if _settings.has_method("get_weather_mode"):
			current_weather = int(_settings.get_weather_mode()) as WeatherState
		if _settings.has_method("get_fog_distance"):
			base_fog_distance = float(_settings.get_fog_distance())
		if _settings.has_signal("debug_settings_changed") and not _settings.debug_settings_changed.is_connected(_on_debug_settings_changed):
			_settings.debug_settings_changed.connect(_on_debug_settings_changed)

	_setup_cloud_layer()
	_setup_rain_particles()
	_setup_rain_audio()

	_target_profile = _build_target_profile(current_weather)
	_current_profile = _target_profile.duplicate(true)
	_apply_current_profile(true)


func _on_debug_settings_changed() -> void:
	if _settings == null:
		return
	if _settings.has_method("get_weather_mode"):
		var target_w: WeatherState = int(_settings.get_weather_mode()) as WeatherState
		if target_w != current_weather:
			set_weather(target_w, false)
	if _settings.has_method("get_fog_distance"):
		set_base_fog_distance(float(_settings.get_fog_distance()))


func set_weather(new_state: WeatherState, immediate: bool = false) -> void:
	var clamped_state: WeatherState = clampi(int(new_state), 0, 2) as WeatherState
	current_weather = clamped_state
	_target_profile = _build_target_profile(current_weather)
	if immediate:
		_current_profile = _target_profile.duplicate(true)
		_apply_current_profile(true)
	weather_changed.emit(current_weather)


func cycle_weather() -> WeatherState:
	var next_w: WeatherState = ((int(current_weather) + 1) % 3) as WeatherState
	set_weather(next_w, false)
	return current_weather


func set_base_fog_distance(dist: float) -> void:
	base_fog_distance = clampf(dist, 50.0, 240.0)
	_target_profile = _build_target_profile(current_weather)


func get_effective_fog_distance() -> float:
	return _active_fog_end


func get_weather_name() -> String:
	match current_weather:
		WeatherState.NIGHT:
			return "Noite"
		WeatherState.RAIN:
			return "Chuva"
		_:
			return "Dia"


func _setup_cloud_layer() -> void:
	_cloud_layer = get_node_or_null("CloudLayer") as MultiMeshInstance3D
	if _cloud_layer == null:
		_cloud_layer = MultiMeshInstance3D.new()
		_cloud_layer.name = "CloudLayer"
		add_child(_cloud_layer)

	_cloud_mat = StandardMaterial3D.new()
	_cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_cloud_mat.albedo_color = Color(0.95, 0.97, 1.0, 1.0)
	_cloud_mat.roughness = 0.95
	_cloud_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

	var puff_mesh := SphereMesh.new()
	puff_mesh.radius = 1.0
	puff_mesh.height = 1.2
	puff_mesh.radial_segments = 6
	puff_mesh.rings = 3
	puff_mesh.material = _cloud_mat

	var puffs_per_cluster: int = 3
	var total_puffs: int = maxi(cloud_cluster_count, 4) * puffs_per_cluster
	_puff_cluster_idx.resize(total_puffs)
	_puff_local_offset.resize(total_puffs)
	_puff_scale.resize(total_puffs)
	_cluster_offset.resize(maxi(cloud_cluster_count, 4))
	_cluster_speed.resize(maxi(cloud_cluster_count, 4))

	var clusters_n: int = _cluster_offset.size()
	for c in range(clusters_n):
		var c_pos := Vector3(
			_rng.randf_range(-155.0, 155.0),
			_rng.randf_range(-3.0, 5.5),
			_rng.randf_range(-155.0, 155.0)
		)
		_cluster_offset[c] = c_pos
		_cluster_speed[c] = _rng.randf_range(0.75, 1.35)
		for p in range(puffs_per_cluster):
			var idx: int = c * puffs_per_cluster + p
			_puff_cluster_idx[idx] = c
			if p == 0:
				_puff_local_offset[idx] = Vector3.ZERO
				_puff_scale[idx] = Vector3(_rng.randf_range(9.0, 14.0), _rng.randf_range(2.6, 3.8), _rng.randf_range(6.5, 9.5))
			else:
				var side_sign: float = -1.0 if p == 1 else 1.0
				_puff_local_offset[idx] = Vector3(
					side_sign * _rng.randf_range(4.8, 7.8),
					_rng.randf_range(-0.6, 0.8),
					_rng.randf_range(-2.6, 2.6)
				)
				_puff_scale[idx] = Vector3(_rng.randf_range(6.2, 9.5), _rng.randf_range(2.0, 3.0), _rng.randf_range(5.0, 7.8))

	_cloud_multimesh = MultiMesh.new()
	_cloud_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_cloud_multimesh.mesh = puff_mesh
	_cloud_multimesh.instance_count = total_puffs

	_cloud_layer.multimesh = _cloud_multimesh
	_cloud_layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cloud_layer.extra_cull_margin = 220.0


func _setup_rain_particles() -> void:
	_rain_particles = get_node_or_null("RainParticles") as GPUParticles3D
	if _rain_particles == null:
		_rain_particles = GPUParticles3D.new()
		_rain_particles.name = "RainParticles"
		add_child(_rain_particles)

	var rain_mat := ParticleProcessMaterial.new()
	rain_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rain_mat.emission_box_extents = Vector3(18.0, 1.5, 18.0)
	rain_mat.direction = Vector3(-0.14, -1.0, -0.06)
	rain_mat.spread = 4.0
	rain_mat.initial_velocity_min = 24.0
	rain_mat.initial_velocity_max = 31.0
	rain_mat.gravity = Vector3(0.0, -14.0, 0.0)

	var streak_mat := StandardMaterial3D.new()
	streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak_mat.albedo_color = Color(0.74, 0.84, 0.94, 0.42)
	streak_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	streak_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var streak_mesh := QuadMesh.new()
	streak_mesh.size = Vector2(0.032, 0.85)
	streak_mesh.material = streak_mat

	_rain_particles.amount = 220
	_rain_particles.lifetime = 0.78
	_rain_particles.local_coords = false
	_rain_particles.visibility_aabb = AABB(Vector3(-22.0, -28.0, -22.0), Vector3(44.0, 32.0, 44.0))
	_rain_particles.process_material = rain_mat
	_rain_particles.draw_pass_1 = streak_mesh
	_rain_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_particles.emitting = false


func _setup_rain_audio() -> void:
	_rain_audio = get_node_or_null("RainAudio") as AudioStreamPlayer
	if _rain_audio == null:
		_rain_audio = AudioStreamPlayer.new()
		_rain_audio.name = "RainAudio"
		add_child(_rain_audio)
	_rain_audio.stream = ProceduralSFX.create_rain_loop()
	_rain_audio.volume_db = -14.0


func _build_target_profile(state: WeatherState) -> Dictionary:
	var fog_base: float = clampf(base_fog_distance, 50.0, 240.0)
	match state:
		WeatherState.NIGHT:
			var night_end: float = clampf(fog_base * 0.78, 42.0, 210.0)
			return {
				"sky_top_color": Color(0.02, 0.05, 0.12, 1.0),
				"sky_horizon_color": Color(0.08, 0.15, 0.26, 1.0),
				"ground_bottom_color": Color(0.01, 0.03, 0.07, 1.0),
				"ground_horizon_color": Color(0.05, 0.10, 0.18, 1.0),
				"fog_color": Color(0.07, 0.13, 0.23, 1.0),
				"fog_begin": night_end * 0.22,
				"fog_end": night_end,
				"fog_curve": 1.12,
				"fog_max_density": 0.97,
				"fog_sky_affect": 0.82,
				"light_color": Color(0.56, 0.72, 0.98, 1.0),
				"light_energy": 0.34,
				"light_pitch_deg": -34.0,
				"ambient_energy": 0.55,
				"underwater_light_scale": 0.58,
				"cloud_color": Color(0.14, 0.19, 0.28, 1.0),
				"cloud_height": 48.0,
				"cloud_scale": 1.05,
				"cloud_speed": 1.4,
				"rain_active": 0.0,
			}
		WeatherState.RAIN:
			var rain_end: float = clampf(fog_base * 0.64, 38.0, 175.0)
			return {
				"sky_top_color": Color(0.16, 0.22, 0.28, 1.0),
				"sky_horizon_color": Color(0.36, 0.43, 0.49, 1.0),
				"ground_bottom_color": Color(0.07, 0.11, 0.16, 1.0),
				"ground_horizon_color": Color(0.28, 0.35, 0.41, 1.0),
				"fog_color": Color(0.34, 0.41, 0.47, 1.0),
				"fog_begin": rain_end * 0.18,
				"fog_end": rain_end,
				"fog_curve": 1.05,
				"fog_max_density": 0.98,
				"fog_sky_affect": 0.92,
				"light_color": Color(0.76, 0.84, 0.92, 1.0),
				"light_energy": 0.58,
				"light_pitch_deg": -52.0,
				"ambient_energy": 0.82,
				"underwater_light_scale": 0.74,
				"cloud_color": Color(0.36, 0.41, 0.47, 1.0),
				"cloud_height": 38.0,
				"cloud_scale": 1.28,
				"cloud_speed": 3.4,
				"rain_active": 1.0,
			}
		_:
			var day_end: float = fog_base
			return {
				"sky_top_color": Color(0.22, 0.48, 0.74, 1.0),
				"sky_horizon_color": Color(0.64, 0.77, 0.85, 1.0),
				"ground_bottom_color": Color(0.08, 0.16, 0.24, 1.0),
				"ground_horizon_color": Color(0.45, 0.58, 0.68, 1.0),
				"fog_color": Color(0.62, 0.75, 0.84, 1.0),
				"fog_begin": day_end * 0.28,
				"fog_end": day_end,
				"fog_curve": 1.15,
				"fog_max_density": 0.96,
				"fog_sky_affect": 0.65,
				"light_color": Color(1.0, 0.98, 0.94, 1.0),
				"light_energy": 1.2,
				"light_pitch_deg": -45.0,
				"ambient_energy": 1.0,
				"underwater_light_scale": 1.0,
				"cloud_color": Color(0.95, 0.97, 1.0, 1.0),
				"cloud_height": 50.0,
				"cloud_scale": 1.0,
				"cloud_speed": 1.8,
				"rain_active": 0.0,
			}


func _physics_process(delta: float) -> void:
	var blend_t: float = 1.0 - exp(-transition_speed * delta)
	_blend_current_profile(blend_t)
	_apply_current_profile(false)
	_update_clouds(delta)
	_update_rain(delta)


func _blend_current_profile(t: float) -> void:
	for key_name in _target_profile.keys():
		var target_val: Variant = _target_profile[key_name]
		if target_val is Color:
			var cur_col: Color = _current_profile.get(key_name, target_val) as Color
			_current_profile[key_name] = cur_col.lerp(target_val as Color, t)
		else:
			var cur_num: float = float(_current_profile.get(key_name, target_val))
			_current_profile[key_name] = lerpf(cur_num, float(target_val), t)


func _apply_current_profile(force_push: bool) -> void:
	_active_fog_end = float(_current_profile.get("fog_end", base_fog_distance))

	if water_atmosphere != null and water_atmosphere.has_method("apply_weather_profile"):
		water_atmosphere.apply_weather_profile(_current_profile)

	if sun_light != null:
		var pitch_rad: float = deg_to_rad(float(_current_profile.get("light_pitch_deg", -45.0)))
		var rot_euler: Vector3 = sun_light.rotation
		rot_euler.x = pitch_rad
		sun_light.rotation = rot_euler

	if _cloud_mat != null:
		_cloud_mat.albedo_color = _current_profile.get("cloud_color", Color.WHITE) as Color

	if force_push and _rain_particles != null:
		var underwater: bool = water_atmosphere != null and water_atmosphere.get("is_underwater") == true
		_rain_particles.emitting = (not underwater) and (current_weather == WeatherState.RAIN)


func _update_clouds(delta: float) -> void:
	if _cloud_layer == null or _cloud_multimesh == null:
		return

	var underwater: bool = water_atmosphere != null and water_atmosphere.get("is_underwater") == true
	_cloud_layer.visible = not underwater
	if underwater:
		return

	var cam_pos: Vector3 = _get_camera_world_pos()
	var cloud_height: float = float(_current_profile.get("cloud_height", 50.0))
	var cloud_scale: float = float(_current_profile.get("cloud_scale", 1.0))
	var cloud_speed: float = float(_current_profile.get("cloud_speed", 1.8))

	_cloud_layer.global_position = Vector3(cam_pos.x, cloud_height, cam_pos.z)

	var clusters_n: int = _cluster_offset.size()
	for c in range(clusters_n):
		var c_pos: Vector3 = _cluster_offset[c]
		c_pos.x += cloud_speed * _cluster_speed[c] * delta
		if c_pos.x > 165.0:
			c_pos.x -= 330.0
		_cluster_offset[c] = c_pos

	var total_puffs: int = _puff_cluster_idx.size()
	for i in range(total_puffs):
		var c_idx: int = _puff_cluster_idx[i]
		var puff_pos: Vector3 = _cluster_offset[c_idx] + _puff_local_offset[i] * cloud_scale
		var puff_dims: Vector3 = _puff_scale[i] * cloud_scale
		var puff_basis := Basis.IDENTITY.scaled(puff_dims)
		_cloud_multimesh.set_instance_transform(i, Transform3D(puff_basis, puff_pos))


func _update_rain(_delta: float) -> void:
	var underwater: bool = water_atmosphere != null and water_atmosphere.get("is_underwater") == true
	var rain_on: bool = (not underwater) and (current_weather == WeatherState.RAIN)

	if _rain_particles != null:
		var cam_pos: Vector3 = _get_camera_world_pos()
		_rain_particles.global_position = Vector3(cam_pos.x, maxf(cam_pos.y + 14.0, 12.0), cam_pos.z)
		_rain_particles.emitting = rain_on

	if _rain_audio != null and _rain_audio.stream != null:
		if rain_on:
			if not _rain_audio.playing:
				_rain_audio.play()
			var rain_blend: float = clampf(float(_current_profile.get("rain_active", 1.0)), 0.0, 1.0)
			_rain_audio.volume_db = lerpf(-28.0, -14.0, rain_blend)
		elif _rain_audio.playing:
			_rain_audio.stop()


func _get_camera_world_pos() -> Vector3:
	if camera_controller != null:
		if camera_controller.has_method("get_camera"):
			var cam: Camera3D = camera_controller.get_camera()
			if cam != null:
				return cam.global_position
		return camera_controller.global_position
	return Vector3.ZERO
