class_name WreckPieceInstance
extends Node3D
## Instância física individual de um destroço (flutuante em área de 1 m ou submersa estática no leito).

const DEFAULT_TETHER_RADIUS: float = 0.5 # 1,0 m de diâmetro máximo
const WRECK_COLLISION_LAYER: int = 1
const MAX_TILT_RAD: float = 0.733 # ~42°
const MAX_YAW_SWAY_RAD: float = 0.38 # ~22°
const BOAT_WAKE_RADIUS: float = 8.5

var piece_data: WreckPieceData = null
var is_floating: bool = false
var anchor_xz: Vector2 = Vector2.ZERO
var tether_radius: float = DEFAULT_TETHER_RADIUS
var piece_scale: float = 1.0
var base_yaw: float = 0.0
var wave_phase: float = 0.0
var tilt_jitter: Vector2 = Vector2.ZERO
var radial_rest_pitch: float = 1.38
var radial_rest_side: float = 1.0

var _ocean: Ocean = null
var _body: CollisionObject3D = null
var _visual_root: Node3D = null
var _col_shape: CollisionShape3D = null
var _is_active: bool = false

# Estado hidrodinâmico de 2ª ordem (exclusivo de peças flutuantes)
var _current_offset_xz: Vector2 = Vector2.ZERO
var _vel_xz: Vector2 = Vector2.ZERO
var _current_y: float = 0.0
var _vel_y: float = 0.0
var _prev_water_y: float = 0.0
var _current_pitch: float = 0.0
var _vel_pitch: float = 0.0
var _current_roll: float = 0.0
var _vel_roll: float = 0.0
var _current_yaw_delta: float = 0.0
var _vel_yaw: float = 0.0
var _local_time: float = 0.0

# Perfil hidrodinâmico derivado das dimensões reais da peça
var _sample_half_x: float = 0.45
var _sample_half_z: float = 0.25
var _mass_factor: float = 1.0
var _heave_stiffness: float = 28.0
var _heave_damping: float = 6.8
var _ang_stiffness_pitch: float = 24.0
var _ang_damping_pitch: float = 5.4
var _ang_stiffness_roll: float = 28.0
var _ang_damping_roll: float = 5.8
var _slope_response: float = 1.24
var _draft_extra: float = 0.0

# Cache leve da referência ao barco para reação de esteira (somente leitura)
var _cached_boat: Node3D = null
var _boat_lookup_timer: float = 0.0
var _initial_submerged_transform_set: bool = false


func configure(p_spec: Dictionary, target_ocean: Ocean) -> void:
	_clear_children()
	_ocean = target_ocean
	piece_data = p_spec.get("data", null) as WreckPieceData
	if piece_data == null:
		return

	# Invariante rígida: metal NUNCA flutua em hipótese alguma.
	var requested_float: bool = bool(p_spec.get("is_floating", false))
	is_floating = requested_float and piece_data.get_effective_can_float()

	var local_offset: Vector2 = p_spec.get("local_offset_xz", Vector2.ZERO) as Vector2
	anchor_xz = p_spec.get("anchor_xz", local_offset) as Vector2
	tether_radius = clampf(float(p_spec.get("tether_radius", DEFAULT_TETHER_RADIUS)), 0.1, DEFAULT_TETHER_RADIUS)
	piece_scale = clampf(float(p_spec.get("scale", 1.0)), 0.5, 2.0)
	base_yaw = float(p_spec.get("yaw", 0.0))
	wave_phase = float(p_spec.get("wave_phase", 0.0))
	tilt_jitter = p_spec.get("tilt_jitter", Vector2.ZERO) as Vector2
	radial_rest_pitch = float(p_spec.get("radial_rest_pitch", 1.38))
	radial_rest_side = float(p_spec.get("radial_rest_side", 1.0))

	name = "Piece_%s_%s" % [String(piece_data.piece_id), "float" if is_floating else "sub"]
	position = Vector3(local_offset.x, 0.0, local_offset.y)

	if is_floating:
		_compute_hydro_profile()
		var anim_body := AnimatableBody3D.new()
		anim_body.name = "FloatingBody"
		# Godot 4.8 + Jolt Physics: sync_to_physics = false garante atualização imediata
		# de global_transform e PhysicsServer3D ao mover no _physics_process (mesmo padrão de boat.tscn).
		anim_body.sync_to_physics = false
		anim_body.collision_layer = 0
		anim_body.collision_mask = 0
		anim_body.scale = Vector3.ONE
		add_child(anim_body)
		_body = anim_body
	else:
		var static_body := StaticBody3D.new()
		static_body.name = "SubmergedBody"
		static_body.collision_layer = 0
		static_body.collision_mask = 0
		static_body.scale = Vector3.ONE
		add_child(static_body)
		_body = static_body

	var visual_inst: Node3D = null
	if piece_data.scene != null:
		var raw_inst: Node = piece_data.scene.instantiate()
		visual_inst = raw_inst as Node3D
		if visual_inst == null:
			var wrapper := Node3D.new()
			wrapper.add_child(raw_inst)
			visual_inst = wrapper
	else:
		visual_inst = Node3D.new()

	visual_inst.name = "Visual"
	visual_inst.scale = Vector3.ONE * piece_scale
	_body.add_child(visual_inst)
	_visual_root = visual_inst

	_col_shape = _build_collision_shape(visual_inst)
	_body.add_child(_col_shape)

	_reset_hydro_state()

	if is_floating:
		_snap_floating_initial()
	else:
		snap_to_seabed(_ocean)

	set_process(false)
	set_physics_process(false)


func _compute_hydro_profile() -> void:
	var sz: Vector3 = piece_data.mesh_aabb_size * piece_scale
	var sx: float = maxf(sz.x, 0.25)
	var sz_len: float = maxf(sz.z, 0.16)
	var sy: float = maxf(sz.y, 0.04)

	# Pontos de amostragem distribuídos sob a prancha (garante sensibilidade mesmo em lascas estreitas).
	_sample_half_x = clampf(sx * 0.42, 0.28, 1.35)
	_sample_half_z = clampf(sz_len * 0.42, 0.22, 0.90)

	# Área em planta + altura estimam inércia (peça pequena responde rápido; seção de convés balança mais pesada).
	var area: float = clampf(sx * sz_len, 0.18, 3.0)
	_mass_factor = clampf(0.55 + area * 0.58 + sy * 0.95, 0.65, 2.55)
	var inv_sqrt_m: float = 1.0 / sqrt(_mass_factor)

	# Molas subamortecidas (zeta ~ 0.54–0.65) para reação viva e overshoot orgânico.
	_heave_stiffness = lerpf(42.0, 22.0, clampf((_mass_factor - 0.65) / 1.9, 0.0, 1.0))
	_heave_damping = 2.0 * 0.58 * sqrt(_heave_stiffness)

	_ang_stiffness_pitch = lerpf(36.0, 19.0, clampf((_mass_factor - 0.65) / 1.9, 0.0, 1.0))
	_ang_damping_pitch = 2.0 * 0.56 * sqrt(_ang_stiffness_pitch)

	# Peças estreitas rolam mais agilmente em torno do eixo longo.
	var roll_agility: float = clampf(sx / maxf(sz_len, 0.18), 1.0, 4.0)
	_ang_stiffness_roll = _ang_stiffness_pitch * lerpf(1.0, 1.32, (roll_agility - 1.0) / 3.0)
	_ang_damping_roll = 2.0 * 0.53 * sqrt(_ang_stiffness_roll)

	_slope_response = clampf(1.16 + 0.18 * inv_sqrt_m, 1.15, 1.38)
	_draft_extra = clampf((_mass_factor - 0.75) * 0.022, 0.0, 0.045)


func _reset_hydro_state() -> void:
	_current_offset_xz = Vector2.ZERO
	_vel_xz = Vector2.ZERO
	_current_y = 0.0
	_vel_y = 0.0
	_prev_water_y = 0.0
	_current_pitch = 0.0
	_vel_pitch = 0.0
	_current_roll = 0.0
	_vel_roll = 0.0
	_current_yaw_delta = 0.0
	_vel_yaw = 0.0
	_local_time = 0.0


func _build_collision_shape(visual_inst: Node3D) -> CollisionShape3D:
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	col.disabled = true

	var shape: Shape3D = null
	if piece_data.collision_shape_type == WreckPieceData.CollisionShapeType.AUTO_CONVEX:
		var first_mi: MeshInstance3D = _find_first_mesh_instance(visual_inst)
		if first_mi != null and first_mi.mesh != null:
			var convex: ConvexPolygonShape3D = first_mi.mesh.create_convex_shape(true, true)
			if convex != null:
				shape = convex
				col.scale = Vector3.ONE * piece_scale

	if shape == null:
		var box := BoxShape3D.new()
		var raw_size: Vector3 = piece_data.mesh_aabb_size * 0.94
		var min_thick: float = 0.075 if not is_floating else 0.085
		box.size = Vector3(
			maxf(raw_size.x, min_thick),
			maxf(raw_size.y, min_thick),
			maxf(raw_size.z, min_thick)
		) * piece_scale
		shape = box
		col.position = piece_data.mesh_aabb_center * piece_scale

	col.shape = shape
	return col


func _find_first_mesh_instance(root: Node) -> MeshInstance3D:
	if root is MeshInstance3D:
		return root as MeshInstance3D
	for child: Node in root.get_children():
		var found: MeshInstance3D = _find_first_mesh_instance(child)
		if found != null:
			return found
	return null


func _snap_floating_initial() -> void:
	if _ocean == null or not is_instance_valid(_ocean) or piece_data == null or _body == null:
		return
	var ocean_y: float = _ocean.global_position.y if _ocean.is_inside_tree() else _ocean.position.y
	var sample: Dictionary = _sample_plank_surface(anchor_xz, ocean_y, base_yaw)
	var water_y: float = float(sample["water_y"])
	var sink: float = piece_data.float_sink_offset + _draft_extra + piece_data.mesh_min_y * piece_scale * 0.35
	_prev_water_y = water_y
	_current_y = water_y - sink
	_vel_y = 0.0
	_current_pitch = clampf(float(sample["target_pitch"]), -MAX_TILT_RAD, MAX_TILT_RAD)
	_current_roll = clampf(float(sample["target_roll"]), -MAX_TILT_RAD, MAX_TILT_RAD)
	_vel_pitch = 0.0
	_vel_roll = 0.0
	_current_yaw_delta = 0.0
	_vel_yaw = 0.0
	_current_offset_xz = Vector2.ZERO
	_vel_xz = Vector2.ZERO
	_apply_body_world_transform(
		Vector3(anchor_xz.x, _current_y, anchor_xz.y),
		_compose_plank_basis(base_yaw, _current_pitch, _current_roll)
	)


func snap_to_seabed(target_ocean: Ocean) -> void:
	_ocean = target_ocean
	if piece_data == null or _body == null:
		return
	if is_floating:
		_snap_floating_initial()
		return
	if _ocean == null or not is_instance_valid(_ocean):
		return

	var ocean_y: float = _ocean.global_position.y if _ocean.is_inside_tree() else _ocean.position.y
	var world_pos := Vector3(anchor_xz.x, ocean_y, anchor_xz.y)
	var sb_y: float = _ocean.get_seabed_height(world_pos)
	var terrain_n: Vector3 = _sample_seabed_normal(world_pos)

	var basis: Basis
	if piece_data.is_radial_upright():
		var rest_euler := Vector3(radial_rest_pitch * radial_rest_side, base_yaw, tilt_jitter.y * 0.6)
		var align_q := Quaternion(Vector3.UP, terrain_n)
		basis = (Basis(align_q) * Basis.from_euler(rest_euler)).orthonormalized()
	else:
		var tilt_basis := Basis.from_euler(Vector3(tilt_jitter.x, base_yaw, tilt_jitter.y))
		var align_q := Quaternion(Vector3.UP, terrain_n)
		basis = (Basis(align_q) * tilt_basis).orthonormalized()

	var min_corner_y: float = _compute_rotated_aabb_min_y(basis)
	var seated_y: float = sb_y - min_corner_y - piece_data.seabed_embed_depth
	_current_y = seated_y
	_apply_body_world_transform(Vector3(anchor_xz.x, seated_y, anchor_xz.y), basis)
	_initial_submerged_transform_set = true


func set_streamed_active(active: bool) -> void:
	_is_active = active
	visible = active
	if _body != null and is_instance_valid(_body):
		_body.collision_layer = WRECK_COLLISION_LAYER if active else 0
	if _col_shape != null and is_instance_valid(_col_shape):
		_col_shape.disabled = not active
	# Peças submersas NUNCA executam _process ou _physics_process em runtime.
	set_process(false)
	set_physics_process(active and is_floating)


func _physics_process(delta: float) -> void:
	if not _is_active or not is_floating:
		return
	step_wave_simulation(delta)


func step_wave_simulation(delta: float, sim_time_override: float = -1.0) -> void:
	if not is_floating or _ocean == null or not is_instance_valid(_ocean) or piece_data == null or _body == null:
		return
	var dt: float = clampf(delta, 0.001, 0.05)
	_local_time = sim_time_override if sim_time_override >= 0.0 else (_local_time + dt)
	var t: float = _ocean.get_wave_time() if _ocean.has_method(&"get_wave_time") else _local_time

	var ocean_y: float = _ocean.global_position.y if _ocean.is_inside_tree() else _ocean.position.y
	var world_anchor := Vector3(anchor_xz.x, ocean_y, anchor_xz.y)
	var wave_disp: Vector3 = _ocean.get_wave_displacement(world_anchor)

	# 1. Amostragem multiponto (4 pontas da prancha rotacionadas pelo yaw atual + centro)
	var eff_yaw: float = base_yaw + _current_yaw_delta
	var current_xz: Vector2 = anchor_xz + _current_offset_xz
	var sample: Dictionary = _sample_plank_surface(current_xz, ocean_y, eff_yaw)
	var water_y: float = float(sample["water_y"])
	var wave_n: Vector3 = sample["wave_n"] as Vector3
	var wave_vel_y: float = clampf((water_y - _prev_water_y) / dt, -5.0, 5.0)
	_prev_water_y = water_y

	# Intensidade local do mar para modular micro-agitação (calmo em lago, vivo em tempestade)
	var sea_roughness: float = clampf((1.0 - wave_n.y) * 14.0 + absf(wave_vel_y) * 0.65, 0.0, 1.5)

	# 2. Esteira do barco próximo (somente leitura via grupo &"boat")
	var wake_data: Dictionary = _compute_boat_wake_impulse(dt, current_xz, t)
	var wake_force_xz: Vector2 = wake_data["force_xz"] as Vector2
	var wake_heave_impulse: float = float(wake_data["heave"])
	var wake_tilt_impulse: Vector2 = wake_data["tilt"] as Vector2

	# 3. Movimento orbital Gerstner + deslizamento na encosta + mola de contenção em raio 0,5 m (1,0 m diâmetro)
	var slope_slide := Vector2(wave_n.x, wave_n.z) * 1.15
	var orbital_target := Vector2(wave_disp.x, wave_disp.z) * 0.72 + slope_slide * 0.25
	var harmonic := Vector2(
		sin(t * (0.95 / sqrt(_mass_factor)) + wave_phase) * 0.09,
		cos(t * (0.78 / sqrt(_mass_factor)) + wave_phase * 1.37) * 0.09
	) * (0.65 + sea_roughness * 0.65)
	var desired_off: Vector2 = orbital_target + harmonic
	var desired_len: float = desired_off.length()
	if desired_len > 0.0001:
		var soft_len: float = tether_radius * tanh(desired_len / maxf(tether_radius, 0.05))
		desired_off = desired_off * (soft_len / desired_len)

	var tether_stiff: float = lerpf(16.0, 10.5, clampf((_mass_factor - 0.65) / 1.9, 0.0, 1.0))
	var tether_damp: float = 2.0 * 0.72 * sqrt(tether_stiff)
	var accel_xz: Vector2 = (desired_off - _current_offset_xz) * tether_stiff - _vel_xz * tether_damp + (wake_force_xz / _mass_factor)
	_vel_xz += accel_xz * dt
	_current_offset_xz += _vel_xz * dt

	# Contenção radial rígida: jamais ultrapassa 0,5 m de anchor_xz.
	var r_now: float = _current_offset_xz.length()
	if r_now > tether_radius:
		var n_out: Vector2 = _current_offset_xz / r_now
		_current_offset_xz = n_out * tether_radius
		var outward_v: float = _vel_xz.dot(n_out)
		if outward_v > 0.0:
			_vel_xz -= n_out * outward_v * 1.35

	# 4. Empuxo de Arquimedes (mola-amortecedor vertical acoplada à velocidade da onda)
	var sink: float = piece_data.float_sink_offset + _draft_extra + piece_data.mesh_min_y * piece_scale * 0.35
	var target_y: float = water_y - sink
	var disp_y: float = target_y - _current_y
	var accel_y: float = disp_y * _heave_stiffness + (wave_vel_y - _vel_y) * _heave_damping + (wake_heave_impulse / _mass_factor)
	_vel_y += accel_y * dt
	_current_y += _vel_y * dt
	if absf(_current_y - target_y) > 0.30:
		_current_y = target_y + signf(_current_y - target_y) * 0.30
		_vel_y = clampf(_vel_y, -2.2, 2.2)

	# 5. Balanço angular subamortecido (pitch & roll) + micro-agitação de chop
	var chop_freq: float = 1.65 / sqrt(_mass_factor)
	var chop_p: float = sin(t * chop_freq + wave_phase * 1.13) * 0.055 * sea_roughness
	var chop_r: float = cos(t * (chop_freq * 1.27) + wave_phase * 0.83) * 0.075 * sea_roughness
	var target_pitch: float = clampf(float(sample["target_pitch"]) + chop_p, -MAX_TILT_RAD, MAX_TILT_RAD)
	var target_roll: float = clampf(float(sample["target_roll"]) + chop_r, -MAX_TILT_RAD, MAX_TILT_RAD)

	var accel_pitch: float = (target_pitch - _current_pitch) * _ang_stiffness_pitch - _vel_pitch * _ang_damping_pitch + wake_tilt_impulse.x
	var accel_roll: float = (target_roll - _current_roll) * _ang_stiffness_roll - _vel_roll * _ang_damping_roll + wake_tilt_impulse.y
	_vel_pitch += accel_pitch * dt
	_vel_roll += accel_roll * dt
	_current_pitch = clampf(_current_pitch + _vel_pitch * dt, -MAX_TILT_RAD, MAX_TILT_RAD)
	_current_roll = clampf(_current_roll + _vel_roll * dt, -MAX_TILT_RAD, MAX_TILT_RAD)

	# 6. Torque orgânico de guinada (yaw) induzido pelo cruzamento onda x inclinação da prancha
	var orb_dir := Vector2(wave_disp.x, wave_disp.z)
	var slope_vec := Vector2(wave_n.x, wave_n.z)
	var cross_torque: float = (orb_dir.x * slope_vec.y - orb_dir.y * slope_vec.x) * 6.5
	var yaw_bob_target: float = sin(t * 0.58 + wave_phase * 0.7) * (0.08 + 0.08 * sea_roughness)
	var yaw_torque: float = clampf(cross_torque / _mass_factor, -1.6, 1.6)
	var accel_yaw: float = (yaw_bob_target - _current_yaw_delta) * 4.8 - _vel_yaw * 3.1 + yaw_torque
	_vel_yaw += accel_yaw * dt
	_current_yaw_delta = clampf(_current_yaw_delta + _vel_yaw * dt, -MAX_YAW_SWAY_RAD, MAX_YAW_SWAY_RAD)

	var world_xz: Vector2 = anchor_xz + _current_offset_xz
	var final_basis: Basis = _compose_plank_basis(base_yaw + _current_yaw_delta, _current_pitch, _current_roll)
	_apply_body_world_transform(Vector3(world_xz.x, _current_y, world_xz.y), final_basis)


func _sample_plank_surface(center_xz: Vector2, ocean_y: float, yaw_rad: float) -> Dictionary:
	var yaw_b := Basis(Vector3.UP, yaw_rad)
	var dir_x: Vector3 = yaw_b.x
	var dir_z: Vector3 = yaw_b.z

	var p_center := Vector3(center_xz.x, ocean_y, center_xz.y)
	var p_front: Vector3 = p_center + dir_z * _sample_half_z
	var p_back: Vector3 = p_center - dir_z * _sample_half_z
	var p_right: Vector3 = p_center + dir_x * _sample_half_x
	var p_left: Vector3 = p_center - dir_x * _sample_half_x

	var h_center: float = _ocean.get_wave_height(p_center)
	var h_front: float = _ocean.get_wave_height(p_front)
	var h_back: float = _ocean.get_wave_height(p_back)
	var h_right: float = _ocean.get_wave_height(p_right)
	var h_left: float = _ocean.get_wave_height(p_left)

	var water_y: float = (h_front + h_back + h_right + h_left + h_center * 2.0) / 6.0

	var wave_n: Vector3 = _ocean.get_wave_normal(p_center)
	if wave_n.length_squared() < 0.0001:
		wave_n = Vector3.UP
	else:
		wave_n = wave_n.normalized()

	# Inclinação multiponto em coordenadas locais da tábua (regra da mão direita em Godot)
	var mp_pitch: float = -atan2(h_front - h_back, maxf(2.0 * _sample_half_z, 0.1))
	var mp_roll: float = atan2(h_right - h_left, maxf(2.0 * _sample_half_x, 0.1))

	# Normal analítica projetada no espaço local da tábua
	var local_n: Vector3 = yaw_b.inverse() * wave_n
	var n_ny: float = maxf(local_n.y, 0.15)
	var n_pitch: float = -atan2(-local_n.z, n_ny)
	var n_roll: float = atan2(-local_n.x, n_ny)

	var target_pitch: float = lerpf(n_pitch, mp_pitch, 0.75) * _slope_response
	var target_roll: float = lerpf(n_roll, mp_roll, 0.75) * _slope_response

	return {
		"water_y": water_y,
		"wave_n": wave_n,
		"target_pitch": target_pitch,
		"target_roll": target_roll,
	}


func _compute_boat_wake_impulse(dt: float, current_xz: Vector2, t: float) -> Dictionary:
	var out := {"force_xz": Vector2.ZERO, "heave": 0.0, "tilt": Vector2.ZERO}
	if not is_inside_tree():
		return out
	_boat_lookup_timer -= dt
	if _cached_boat == null or not is_instance_valid(_cached_boat):
		if _boat_lookup_timer <= 0.0:
			_boat_lookup_timer = 0.5
			var tree: SceneTree = get_tree()
			if tree != null:
				_cached_boat = tree.get_first_node_in_group(&"boat") as Node3D
	if _cached_boat == null or not is_instance_valid(_cached_boat):
		return out

	var b_pos: Vector3 = _cached_boat.global_position
	var delta_xz := current_xz - Vector2(b_pos.x, b_pos.z)
	var dist: float = delta_xz.length()
	if dist <= 0.05 or dist > BOAT_WAKE_RADIUS:
		return out

	var spd_var: Variant = _cached_boat.get(&"current_forward_speed")
	var boat_speed: float = absf(float(spd_var)) if spd_var != null else 0.0
	if boat_speed <= 0.4:
		return out

	var falloff: float = 1.0 - smoothstep(1.8, BOAT_WAKE_RADIUS, dist)
	var strength: float = falloff * clampf(boat_speed / 5.5, 0.0, 1.5)
	var radial_dir: Vector2 = delta_xz / dist
	var wave_pulse: float = sin(t * 7.5 - dist * 1.4 + wave_phase)
	out["force_xz"] = radial_dir * (strength * 3.8)
	out["heave"] = wave_pulse * strength * 4.5
	out["tilt"] = Vector2(radial_dir.y, -radial_dir.x) * (wave_pulse * strength * 3.4)
	return out


func get_horizontal_offset_from_anchor() -> float:
	return _current_offset_xz.length()


func get_wave_telemetry() -> Dictionary:
	return {
		"radial_offset": _current_offset_xz.length(),
		"pitch_deg": rad_to_deg(_current_pitch),
		"roll_deg": rad_to_deg(_current_roll),
		"yaw_delta_deg": rad_to_deg(_current_yaw_delta),
		"vel_y": _vel_y,
		"mass_factor": _mass_factor,
	}


func get_body() -> CollisionObject3D:
	return _body


func get_collision_shape() -> CollisionShape3D:
	return _col_shape


func get_body_world_position() -> Vector3:
	if _body == null:
		return global_position if is_inside_tree() else position
	return _body.global_position if _body.is_inside_tree() else _body.position


func _apply_body_world_transform(world_pos: Vector3, basis: Basis) -> void:
	if _body == null:
		return
	var xf := Transform3D(basis.orthonormalized(), world_pos)
	if _body.is_inside_tree():
		_body.global_transform = xf
	else:
		var parent_origin := position
		if get_parent() is Node3D:
			var p3: Node3D = get_parent() as Node3D
			parent_origin = p3.position + position
		_body.transform = Transform3D(xf.basis, world_pos - parent_origin)


func _compose_plank_basis(yaw_rad: float, pitch_rad: float, roll_rad: float) -> Basis:
	var yaw_b := Basis(Vector3.UP, yaw_rad)
	var pitch_b := Basis(Vector3.RIGHT, pitch_rad)
	var roll_b := Basis(Vector3.BACK, roll_rad)
	return (yaw_b * pitch_b * roll_b).orthonormalized()


func _sample_seabed_normal(world_pos: Vector3) -> Vector3:
	var step: float = 0.65
	var hx0: float = _ocean.get_seabed_height(world_pos + Vector3(-step, 0.0, 0.0))
	var hx1: float = _ocean.get_seabed_height(world_pos + Vector3(step, 0.0, 0.0))
	var hz0: float = _ocean.get_seabed_height(world_pos + Vector3(0.0, 0.0, -step))
	var hz1: float = _ocean.get_seabed_height(world_pos + Vector3(0.0, 0.0, step))
	var n := Vector3(hx0 - hx1, 2.0 * step, hz0 - hz1)
	if n.length_squared() < 0.0001:
		return Vector3.UP
	return n.normalized()


func _compute_rotated_aabb_min_y(basis: Basis) -> float:
	var half: Vector3 = piece_data.mesh_aabb_size * 0.5 * piece_scale
	var center: Vector3 = piece_data.mesh_aabb_center * piece_scale
	var min_y: float = INF
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var corner: Vector3 = center + Vector3(half.x * sx, half.y * sy, half.z * sz)
				var ry: float = (basis * corner).y
				if ry < min_y:
					min_y = ry
	return min_y if min_y < INF else 0.0


func _clear_children() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_body = null
	_visual_root = null
	_col_shape = null
