class_name LandmarkMarker
extends Node3D
## Marco geográfico low poly separado de colisão (Cais, Farol, Rochedo Alto ou Boia de Setor).
## Nenhuma luz decorativa aqui é registrada em WaterLightInfluence.

enum LandmarkKind {
	DOCK = 0,
	LIGHTHOUSE = 1,
	HIGH_ROCK = 2,
	SECTOR_BUOY = 3,
}

@export var landmark_id: StringName = &""
@export var kind: LandmarkKind = LandmarkKind.HIGH_ROCK
@export var display_name_key: String = ""
@export var display_name_fallback: String = ""
@export var footprint_radius: float = 12.0
@export var priority_weight: float = 1.0
@export var source_island_id: int = -1

var _visual_root: Node3D = null
var _collision_body: StaticBody3D = null
var _beacon_pivot: Node3D = null
var _blink_material: StandardMaterial3D = null
var _ocean: Ocean = null
var _blink_time: float = 0.0
var _base_y: float = 0.0


func configure(
	p_id: StringName,
	p_kind: LandmarkKind,
	p_name_key: String,
	p_fallback: String,
	p_pos: Vector3,
	p_footprint: float,
	p_priority: float,
	p_seed: int,
	target_ocean: Ocean = null,
	p_island_id: int = -1
) -> void:
	landmark_id = p_id
	kind = p_kind
	display_name_key = p_name_key
	display_name_fallback = p_fallback
	footprint_radius = maxf(p_footprint, 1.0)
	priority_weight = maxf(p_priority, 0.1)
	source_island_id = p_island_id
	name = "Landmark_%s" % String(p_id)
	position = p_pos
	_base_y = p_pos.y
	_ocean = target_ocean

	_clear_children()
	_beacon_pivot = null
	_blink_material = null
	_visual_root = null
	_collision_body = null

	if kind == LandmarkKind.DOCK:
		# DockHub já possui visual e colisão próprios.
		set_process(false)
		return

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_collision_body = StaticBody3D.new()
	_collision_body.name = "CollisionBody"
	_collision_body.collision_layer = 1
	_collision_body.collision_mask = 0
	add_child(_collision_body)

	var rng := RandomNumberGenerator.new()
	rng.seed = int((absi(p_seed) * 1664525 + 1013904223) & 0x7FFFFFFF)

	match kind:
		LandmarkKind.LIGHTHOUSE:
			_build_lighthouse()
			set_process(true)
		LandmarkKind.HIGH_ROCK:
			_build_high_rock(rng)
			set_process(false)
		LandmarkKind.SECTOR_BUOY:
			_build_sector_buoy(rng.randf_range(0.0, TAU))
			set_process(true)
		_:
			set_process(false)


func _process(delta: float) -> void:
	if kind == LandmarkKind.LIGHTHOUSE:
		if _beacon_pivot != null and is_instance_valid(_beacon_pivot):
			_beacon_pivot.rotate_y(delta * 0.85)
	elif kind == LandmarkKind.SECTOR_BUOY:
		_blink_time += delta
		if _ocean != null and is_instance_valid(_ocean) and is_inside_tree():
			var wave_y: float = _ocean.get_wave_height(global_position)
			global_position.y = lerpf(global_position.y, wave_y, clampf(delta * 6.0, 0.0, 1.0))
		if _blink_material != null:
			var cycle: float = fposmod(_blink_time, 2.6)
			var lit: bool = cycle < 0.32 or (cycle > 0.50 and cycle < 0.72)
			_blink_material.emission_energy_multiplier = 2.0 if lit else 0.12


func sync_height_to_seabed(target_ocean: Ocean) -> void:
	_ocean = target_ocean
	if _ocean == null or not is_instance_valid(_ocean):
		return
	var world_p: Vector3 = global_position if is_inside_tree() else position
	if kind == LandmarkKind.LIGHTHOUSE or kind == LandmarkKind.HIGH_ROCK:
		var y_val: float = maxf(_ocean.get_seabed_height(world_p) - 0.35, 1.2)
		if is_inside_tree():
			global_position.y = y_val
		else:
			position.y = y_val
		_base_y = y_val
	elif kind == LandmarkKind.SECTOR_BUOY:
		var w_y: float = _ocean.get_wave_height(world_p)
		if is_inside_tree():
			global_position.y = w_y
		else:
			position.y = w_y
		_base_y = w_y


func get_display_name() -> String:
	if not display_name_key.is_empty():
		return LocalizationManager.t(display_name_key, {}, display_name_fallback)
	return display_name_fallback


func get_radar_radius() -> float:
	match kind:
		LandmarkKind.DOCK:
			return 6.0
		LandmarkKind.SECTOR_BUOY:
			return 3.0
		_:
			return maxf(footprint_radius, 8.0)


func _clear_children() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()


func _build_lighthouse() -> void:
	var tower_mat := StandardMaterial3D.new()
	tower_mat.albedo_color = Color(0.68, 0.67, 0.63, 1.0)
	tower_mat.roughness = 0.88

	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(0.48, 0.21, 0.17, 1.0)
	stripe_mat.roughness = 0.86

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.18, 0.20, 0.22, 1.0)
	dark_mat.roughness = 0.72
	dark_mat.metallic = 0.38

	var amber_mat := StandardMaterial3D.new()
	amber_mat.albedo_color = Color(0.92, 0.66, 0.32, 1.0)
	amber_mat.emission_enabled = true
	amber_mat.emission = Color(0.95, 0.68, 0.32, 1.0)
	amber_mat.emission_energy_multiplier = 2.0

	var base_mesh := MeshInstance3D.new()
	base_mesh.name = "LighthouseBase"
	var base_cyl := CylinderMesh.new()
	base_cyl.top_radius = 2.4
	base_cyl.bottom_radius = 3.2
	base_cyl.height = 2.4
	base_cyl.radial_segments = 8
	base_mesh.mesh = base_cyl
	base_mesh.position = Vector3(0.0, 1.2, 0.0)
	base_mesh.material_override = dark_mat
	_visual_root.add_child(base_mesh)

	var body_lower := MeshInstance3D.new()
	body_lower.name = "TowerLower"
	var lower_cyl := CylinderMesh.new()
	lower_cyl.top_radius = 1.95
	lower_cyl.bottom_radius = 2.35
	lower_cyl.height = 5.6
	lower_cyl.radial_segments = 8
	body_lower.mesh = lower_cyl
	body_lower.position = Vector3(0.0, 5.2, 0.0)
	body_lower.material_override = tower_mat
	_visual_root.add_child(body_lower)

	var band := MeshInstance3D.new()
	band.name = "TowerBand"
	var band_cyl := CylinderMesh.new()
	band_cyl.top_radius = 1.82
	band_cyl.bottom_radius = 1.98
	band_cyl.height = 2.2
	band_cyl.radial_segments = 8
	band.mesh = band_cyl
	band.position = Vector3(0.0, 9.1, 0.0)
	band.material_override = stripe_mat
	_visual_root.add_child(band)

	var body_upper := MeshInstance3D.new()
	body_upper.name = "TowerUpper"
	var upper_cyl := CylinderMesh.new()
	upper_cyl.top_radius = 1.55
	upper_cyl.bottom_radius = 1.82
	upper_cyl.height = 3.8
	upper_cyl.radial_segments = 8
	body_upper.mesh = upper_cyl
	body_upper.position = Vector3(0.0, 12.1, 0.0)
	body_upper.material_override = tower_mat
	_visual_root.add_child(body_upper)

	var gallery := MeshInstance3D.new()
	gallery.name = "GalleryRing"
	var gal_cyl := CylinderMesh.new()
	gal_cyl.top_radius = 2.05
	gal_cyl.bottom_radius = 2.05
	gal_cyl.height = 0.42
	gal_cyl.radial_segments = 8
	gallery.mesh = gal_cyl
	gallery.position = Vector3(0.0, 14.1, 0.0)
	gallery.material_override = dark_mat
	_visual_root.add_child(gallery)

	_beacon_pivot = Node3D.new()
	_beacon_pivot.name = "BeaconPivot"
	_beacon_pivot.position = Vector3(0.0, 15.1, 0.0)
	_visual_root.add_child(_beacon_pivot)

	var lantern_core := MeshInstance3D.new()
	lantern_core.name = "LanternCore"
	var core_cyl := CylinderMesh.new()
	core_cyl.top_radius = 0.92
	core_cyl.bottom_radius = 0.92
	core_cyl.height = 1.45
	core_cyl.radial_segments = 8
	lantern_core.mesh = core_cyl
	lantern_core.material_override = amber_mat
	_beacon_pivot.add_child(lantern_core)

	# Placa giratória emissiva discreta para leitura de rotação à distância sem poluir WaterLightInfluence.
	var vane := MeshInstance3D.new()
	vane.name = "RotatingBeamVane"
	var vane_box := BoxMesh.new()
	vane_box.size = Vector3(0.28, 0.55, 2.35)
	vane.mesh = vane_box
	vane.position = Vector3(0.0, 0.0, 0.65)
	vane.material_override = amber_mat
	_beacon_pivot.add_child(vane)

	var cap := MeshInstance3D.new()
	cap.name = "LighthouseCap"
	var cap_cone := CylinderMesh.new()
	cap_cone.top_radius = 0.15
	cap_cone.bottom_radius = 1.55
	cap_cone.height = 1.65
	cap_cone.radial_segments = 8
	cap.mesh = cap_cone
	cap.position = Vector3(0.0, 16.65, 0.0)
	cap.material_override = dark_mat
	_visual_root.add_child(cap)

	var col_shape := CollisionShape3D.new()
	col_shape.name = "TowerCollision"
	var col_cyl := CylinderShape3D.new()
	col_cyl.radius = 2.9
	col_cyl.height = 15.0
	col_shape.shape = col_cyl
	col_shape.position = Vector3(0.0, 7.5, 0.0)
	_collision_body.add_child(col_shape)


func _build_high_rock(rng: RandomNumberGenerator) -> void:
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.21, 0.23, 0.24, 1.0)
	rock_mat.roughness = 0.94

	var main_h: float = rng.randf_range(5.5, 10.0)
	var main_r: float = rng.randf_range(2.2, 3.6)

	var spire := MeshInstance3D.new()
	spire.name = "RockSpireMain"
	var spire_mesh := CylinderMesh.new()
	spire_mesh.top_radius = main_r * 0.32
	spire_mesh.bottom_radius = main_r
	spire_mesh.height = main_h
	spire_mesh.radial_segments = 6
	spire.mesh = spire_mesh
	spire.position = Vector3(0.0, main_h * 0.42, 0.0)
	spire.rotation = Vector3(rng.randf_range(-0.14, 0.14), rng.randf_range(0.0, TAU), rng.randf_range(-0.14, 0.14))
	spire.material_override = rock_mat
	_visual_root.add_child(spire)

	var shoulder := MeshInstance3D.new()
	shoulder.name = "RockSpireSide"
	var sh_h: float = main_h * rng.randf_range(0.45, 0.72)
	var sh_r: float = main_r * rng.randf_range(0.55, 0.85)
	var sh_mesh := CylinderMesh.new()
	sh_mesh.top_radius = sh_r * 0.36
	sh_mesh.bottom_radius = sh_r
	sh_mesh.height = sh_h
	sh_mesh.radial_segments = 5
	shoulder.mesh = sh_mesh
	var ang: float = rng.randf_range(0.0, TAU)
	shoulder.position = Vector3(cos(ang) * main_r * 0.72, sh_h * 0.38, sin(ang) * main_r * 0.72)
	shoulder.rotation = Vector3(rng.randf_range(-0.22, 0.22), rng.randf_range(0.0, TAU), rng.randf_range(-0.22, 0.22))
	shoulder.material_override = rock_mat
	_visual_root.add_child(shoulder)

	var col_shape := CollisionShape3D.new()
	col_shape.name = "RockCollision"
	var col_cyl := CylinderShape3D.new()
	col_cyl.radius = main_r * 0.85
	col_cyl.height = main_h
	col_shape.shape = col_cyl
	col_shape.position = Vector3(0.0, main_h * 0.4, 0.0)
	_collision_body.add_child(col_shape)


func _build_sector_buoy(phase_offset: float) -> void:
	_blink_time = phase_offset

	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.54, 0.24, 0.19, 1.0)
	hull_mat.roughness = 0.78

	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.24, 0.27, 0.30, 1.0)
	metal_mat.metallic = 0.58
	metal_mat.roughness = 0.62

	_blink_material = StandardMaterial3D.new()
	_blink_material.albedo_color = Color(0.92, 0.68, 0.28, 1.0)
	_blink_material.emission_enabled = true
	_blink_material.emission = Color(0.95, 0.66, 0.24, 1.0)
	_blink_material.emission_energy_multiplier = 1.6

	var float_base := MeshInstance3D.new()
	float_base.name = "BuoyBase"
	var base_cyl := CylinderMesh.new()
	base_cyl.top_radius = 0.78
	base_cyl.bottom_radius = 0.92
	base_cyl.height = 1.15
	base_cyl.radial_segments = 8
	float_base.mesh = base_cyl
	float_base.position = Vector3(0.0, 0.12, 0.0)
	float_base.material_override = hull_mat
	_visual_root.add_child(float_base)

	var cage := MeshInstance3D.new()
	cage.name = "BuoyMast"
	var cage_cyl := CylinderMesh.new()
	cage_cyl.top_radius = 0.18
	cage_cyl.bottom_radius = 0.48
	cage_cyl.height = 2.45
	cage_cyl.radial_segments = 6
	cage.mesh = cage_cyl
	cage.position = Vector3(0.0, 1.85, 0.0)
	cage.material_override = metal_mat
	_visual_root.add_child(cage)

	var lamp := MeshInstance3D.new()
	lamp.name = "BuoyLamp"
	var lamp_sphere := SphereMesh.new()
	lamp_sphere.radius = 0.22
	lamp_sphere.height = 0.44
	lamp_sphere.radial_segments = 8
	lamp_sphere.rings = 4
	lamp.mesh = lamp_sphere
	lamp.position = Vector3(0.0, 3.22, 0.0)
	lamp.material_override = _blink_material
	_visual_root.add_child(lamp)

	var col_shape := CollisionShape3D.new()
	col_shape.name = "BuoyCollision"
	var col_cyl := CylinderShape3D.new()
	col_cyl.radius = 0.85
	col_cyl.height = 3.0
	col_shape.shape = col_cyl
	col_shape.position = Vector3(0.0, 1.0, 0.0)
	_collision_body.add_child(col_shape)
