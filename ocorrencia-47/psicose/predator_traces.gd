class_name PredatorTraces
extends Node3D
## Vultos distantes na água sem colisão ou dano (com gancho para modelos futuros).

signal silhouette_spawned(world_position: Vector3)
signal silhouette_despawned()

@export var custom_silhouette_scene: PackedScene = null
@export var min_spawn_distance: float = 14.0
@export var max_spawn_distance: float = 24.0
@export var min_safe_clearance: float = 10.0

var _active_silhouettes: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func _process(delta: float) -> void:
	if _active_silhouettes.is_empty():
		return

	var player_node: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	var to_remove: Array[int] = []

	for i: int in range(_active_silhouettes.size()):
		var entry: Dictionary = _active_silhouettes[i]
		var node: Node3D = entry.get("node") as Node3D
		if node == null or not is_instance_valid(node):
			to_remove.append(i)
			continue

		var remaining: float = float(entry.get("remaining", 0.0)) - delta
		entry["remaining"] = remaining
		if remaining <= 0.0:
			node.queue_free()
			to_remove.append(i)
			silhouette_despawned.emit()
			continue

		var drift: Vector3 = entry.get("drift", Vector3.ZERO) as Vector3
		node.global_position += drift * delta

		if player_node != null and is_instance_valid(player_node):
			var away: Vector3 = node.global_position - player_node.global_position
			var dist: float = away.length()
			if dist < min_safe_clearance:
				var push_dir: Vector3 = away.normalized() if dist > 0.01 else Vector3.FORWARD
				node.global_position = player_node.global_position + push_dir * min_safe_clearance

		var total_dur: float = maxf(float(entry.get("duration", 1.0)), 0.1)
		var mat: StandardMaterial3D = entry.get("material") as StandardMaterial3D
		if mat != null:
			var life_t: float = clampf(remaining / total_dur, 0.0, 1.0)
			var fade_in: float = smoothstep(1.0, 0.80, life_t)
			var fade_out: float = smoothstep(0.0, 0.30, life_t)
			mat.albedo_color.a = 0.42 * fade_in * fade_out

	for idx: int in range(to_remove.size() - 1, -1, -1):
		_active_silhouettes.remove_at(to_remove[idx])


func spawn_water_silhouette(
	player_pos: Vector3,
	look_forward: Vector3,
	water_y: float,
	duration: float = 6.5
) -> Node3D:
	var fwd := Vector3(look_forward.x, 0.0, look_forward.z)
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()

	var side_angle: float = _rng.randf_range(-0.95, 0.95)
	if absf(side_angle) < 0.25:
		side_angle = 0.45 if side_angle >= 0.0 else -0.45
	var dir: Vector3 = fwd.rotated(Vector3.UP, side_angle)
	var dist: float = _rng.randf_range(maxf(min_spawn_distance, min_safe_clearance + 1.0), max_spawn_distance)
	var spawn_y: float = minf(player_pos.y - _rng.randf_range(0.5, 3.5), water_y - 2.5)
	var spawn_pos := Vector3(player_pos.x + dir.x * dist, spawn_y, player_pos.z + dir.z * dist)

	var silhouette_node: Node3D = null
	var mat_ref: StandardMaterial3D = null

	if custom_silhouette_scene != null:
		silhouette_node = custom_silhouette_scene.instantiate() as Node3D
	else:
		var mesh_inst := MeshInstance3D.new()
		mesh_inst.name = "ProvisionalWaterSilhouette"
		var body_mesh := CapsuleMesh.new()
		body_mesh.radius = 0.42
		body_mesh.height = 4.6
		body_mesh.radial_segments = 6
		body_mesh.rings = 1
		mesh_inst.mesh = body_mesh
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		mat_ref = StandardMaterial3D.new()
		mat_ref.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat_ref.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat_ref.albedo_color = Color(0.015, 0.025, 0.04, 0.0)
		mesh_inst.material_override = mat_ref
		silhouette_node = mesh_inst

	if silhouette_node == null:
		return null

	add_child(silhouette_node)
	silhouette_node.global_position = spawn_pos
	var swim_dir: Vector3 = Vector3(-dir.z, -0.18, dir.x).normalized()
	if _rng.randf() < 0.5:
		swim_dir = Vector3(dir.z, -0.18, -dir.x).normalized()
	silhouette_node.look_at(spawn_pos + swim_dir, Vector3.UP)
	silhouette_node.rotate_object_local(Vector3.RIGHT, PI * 0.5)

	_active_silhouettes.append({
		"node": silhouette_node,
		"material": mat_ref,
		"drift": swim_dir * _rng.randf_range(1.8, 3.2),
		"remaining": maxf(duration, 1.0),
		"duration": maxf(duration, 1.0),
	})
	silhouette_spawned.emit(spawn_pos)
	return silhouette_node


func clear_silhouettes() -> void:
	for entry: Dictionary in _active_silhouettes:
		var node: Node3D = entry.get("node") as Node3D
		if node != null and is_instance_valid(node):
			node.queue_free()
	_active_silhouettes.clear()


func get_active_silhouette_count() -> int:
	return _active_silhouettes.size()
