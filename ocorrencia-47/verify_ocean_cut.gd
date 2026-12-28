extends SceneTree

const MAIN_SCENE_PATH: String = "res://core/main.tscn"
const OCEAN_SHADER_PATH: String = "res://map/ocean/ocean.gdshader"


func _initialize() -> void:
	var ok: bool = true
	var main_packed: PackedScene = load(MAIN_SCENE_PATH) as PackedScene
	if main_packed == null:
		printerr("[VERIFY_OCEAN_CUT] FAIL: Could not load main.tscn")
		quit(1)
		return

	var main_node: Node = main_packed.instantiate()
	root.add_child(main_node)
	await process_frame
	await process_frame

	var ocean: Ocean = main_node.get_node_or_null(NodePath("Map/Ocean")) as Ocean
	var player: Player = main_node.get_node_or_null(NodePath("Player")) as Player
	var boat: Boat = main_node.get_node_or_null(NodePath("Boat")) as Boat

	ok = _check(ocean != null, "Ocean missing") and ok
	ok = _check(player != null, "Player missing") and ok
	ok = _check(boat != null, "Boat missing") and ok

	if ok:
		ok = _verify_ocean_setup(ocean) and ok
		ok = _verify_shader_normal_fix() and ok
		ok = _verify_boat_mask_preserved(ocean, boat) and ok
		ok = await _verify_swim_camera_clearance(ocean, player) and ok

	main_node.queue_free()
	await process_frame

	if ok:
		print("OCEAN_CUT_OK")
		quit(0)
	else:
		printerr("[VERIFY_OCEAN_CUT] FAILED")
		quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		printerr("[VERIFY_OCEAN_CUT] FAIL: %s" % msg)
		return false
	return true


func _verify_ocean_setup(ocean: Ocean) -> bool:
	var ok: bool = true
	ok = _check(ocean.visible, "Ocean.visible must be true in main.tscn") and ok
	ok = _check(ocean.process_priority == 1, "Ocean.process_priority expected 1, got %d" % ocean.process_priority) and ok
	var om: MeshInstance3D = ocean.ocean_mesh
	ok = _check(om != null and om.mesh is PlaneMesh, "OceanMesh must use PlaneMesh") and ok
	if om != null:
		ok = _check(om.custom_aabb.size.y >= 12.0, "OceanMesh.custom_aabb.size.y expected >= 12.0, got %.2f" % om.custom_aabb.size.y) and ok
		ok = _check(om.get_node_or_null(NodePath("OceanHorizonSkirt")) == null, "OceanHorizonSkirt must be removed") and ok
	return ok


func _verify_shader_normal_fix() -> bool:
	var ok: bool = true
	var shader_code: String = FileAccess.get_file_as_string(OCEAN_SHADER_PATH)
	ok = _check(not shader_code.is_empty(), "Could not read ocean.gdshader") and ok
	ok = _check(
		shader_code.contains("d_pos_x * inversesqrt(dx_len_sq)"),
		"ocean.gdshader must use scale-invariant derivative normalization"
	) and ok
	ok = _check(
		not shader_code.contains("safe_normalize(cross(dFdx(VERTEX), dFdy(VERTEX))"),
		"ocean.gdshader must not pass unnormalized dFdx/dFdy cross product into safe_normalize"
	) and ok
	return ok


func _verify_boat_mask_preserved(ocean: Ocean, boat: Boat) -> bool:
	var ok: bool = true
	var cabin_world: Vector3 = boat.to_global((boat.get_cabin_box_local()["center"] as Vector3))
	var far_world: Vector3 = boat.global_position + Vector3(45.0, 0.0, 45.0)
	ok = _check(ocean.is_point_blocked_by_boat(cabin_world), "Cabin center must remain blocked by boat mask") and ok
	ok = _check(not ocean.is_point_blocked_by_boat(far_world), "Far open ocean must NOT be blocked by boat mask") and ok
	return ok


func _verify_swim_camera_clearance(ocean: Ocean, player: Player) -> bool:
	var ok: bool = true
	var rig: CameraRig = player.camera_rig
	ok = _check(rig != null and rig.camera != null, "CameraRig/Camera3D missing") and ok
	if rig == null or rig.camera == null:
		return false

	var test_xz := Vector3(50.0, 0.0, 50.0)
	var wy: float = ocean.get_wave_height(test_xz)
	var surf_y: float = ocean.get_player_surface_y(test_xz)
	player.global_position = Vector3(test_xz.x, surf_y, test_xz.z)
	player.velocity = Vector3.ZERO
	player.state_machine.transition_to(&"SwimFree")
	await process_frame
	await process_frame

	var cam_y_surface: float = rig.camera.global_position.y
	var wave_at_cam: float = ocean.get_wave_height(rig.camera.global_position)
	ok = _check(cam_y_surface >= wave_at_cam + rig.swim_surface_min_clearance - 0.01, "Surface swim camera below min clearance: cam=%.3f wave=%.3f min=%.3f" % [cam_y_surface, wave_at_cam, wave_at_cam + rig.swim_surface_min_clearance]) and ok

	player.global_position = Vector3(test_xz.x, wy - 3.0, test_xz.z)
	player.velocity = Vector3(0.0, -1.5, 0.0)
	await process_frame
	await process_frame
	var cam_y_dived: float = rig.camera.global_position.y
	ok = _check(cam_y_dived < wy - 1.0, "Diving camera should descend below surface, got cam=%.3f wave=%.3f" % [cam_y_dived, wy]) and ok
	return ok
