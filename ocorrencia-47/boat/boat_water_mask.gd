@tool
class_name BoatWaterMask
extends Area3D
## Nó editável no barco que define a forma e o tamanho do recorte da água via shader.

enum MaskShapeType {
	NONE = -1,
	BOX = 0,
	SPHERE = 1,
	CYLINDER = 2,
	CAPSULE = 3,
	CONVEX = 4,
}

const MAX_CONVEX_PLANES: int = 24

@export var mask_enabled: bool = true:
	set(value):
		mask_enabled = value
		_mark_preview_dirty()

## Se true, ajusta automaticamente MaskShape ao AABB do casco ao iniciar. Desative para manter o MaskShape editado manualmente.
@export var auto_fit_to_hull: bool = false

## Fração do comprimento (-X) de uma BoxShape3D que afunila em direção à proa (0.0 = caixa exata igual ao MaskShape).
@export_range(0.0, 1.0, 0.01) var bow_taper_ratio: float = 0.0:
	set(value):
		bow_taper_ratio = clampf(value, 0.0, 1.0)
		_mark_preview_dirty()

## Fração da meia-largura da BoxShape3D mantida na ponta da proa (-X).
@export_range(0.0, 1.0, 0.01) var bow_tip_width_ratio: float = 1.0:
	set(value):
		bow_tip_width_ratio = clampf(value, 0.0, 1.0)
		_mark_preview_dirty()

var _preview_mesh_instance: MeshInstance3D = null
var _preview_dirty: bool = true
var _last_preview_signature: String = ""
var _cached_convex_shape_id: int = 0
var _cached_convex_planes: PackedVector4Array = PackedVector4Array()


func _ready() -> void:
	# Volume puramente geométrico para máscara de shader; não participa de colisões físicas.
	collision_layer = 0
	collision_mask = 0
	monitoring = false
	monitorable = false
	input_ray_pickable = false
	if Engine.is_editor_hint():
		_update_editor_preview()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		_update_editor_preview()


func get_active_collision_shape() -> CollisionShape3D:
	var preferred: CollisionShape3D = get_node_or_null(NodePath("MaskShape")) as CollisionShape3D
	if preferred != null and not preferred.disabled and preferred.shape != null:
		return preferred
	for child: Node in get_children():
		if child is CollisionShape3D:
			var col: CollisionShape3D = child as CollisionShape3D
			if not col.disabled and col.shape != null:
				return col
	return null


func fit_to_hull_aabb(hull_aabb: AABB, deck_y: float, force: bool = false) -> void:
	if not force and not auto_fit_to_hull and get_active_collision_shape() != null:
		return
	if hull_aabb.size.length_squared() <= 0.0001:
		return
	var col_shape: CollisionShape3D = get_node_or_null(NodePath("MaskShape")) as CollisionShape3D
	if col_shape == null:
		col_shape = get_active_collision_shape()
	if col_shape == null:
		col_shape = CollisionShape3D.new()
		col_shape.name = "MaskShape"
		add_child(col_shape)

	var box: BoxShape3D = col_shape.shape as BoxShape3D
	if box == null:
		box = BoxShape3D.new()
		col_shape.shape = box

	var x_min: float = hull_aabb.position.x + 0.22
	var x_max: float = hull_aabb.end.x - 0.14
	if x_max <= x_min + 0.2:
		x_min = hull_aabb.position.x
		x_max = hull_aabb.end.x
	var y_min: float = hull_aabb.position.y - 0.45
	var y_max: float = deck_y + 0.10
	if y_max <= y_min + 0.2:
		y_max = hull_aabb.end.y
	var size_z: float = hull_aabb.size.z * 0.88

	var center := Vector3(
		(x_min + x_max) * 0.5,
		(y_min + y_max) * 0.5,
		hull_aabb.get_center().z
	)
	var size := Vector3(
		maxf(x_max - x_min, 0.5),
		maxf(y_max - y_min, 0.5),
		maxf(size_z, 0.4)
	)

	transform = Transform3D.IDENTITY
	col_shape.transform = Transform3D(Basis.IDENTITY, center)
	box.size = size
	_mark_preview_dirty()


func get_shader_mask_data() -> Dictionary:
	var hidden_in_tree: bool = is_inside_tree() and not is_visible_in_tree()
	if not mask_enabled or not visible or hidden_in_tree:
		return _make_disabled_data()

	var col_shape: CollisionShape3D = get_active_collision_shape()
	if col_shape == null or col_shape.shape == null:
		return _make_disabled_data()

	var shape: Shape3D = col_shape.shape
	var safe_xform: Transform3D = _safe_global_transform(col_shape)

	if shape is BoxShape3D:
		var box: BoxShape3D = shape as BoxShape3D
		var half: Vector3 = box.size * 0.5
		return {
			"enabled": true,
			"shape_type": MaskShapeType.BOX,
			"inv_transform": safe_xform.affine_inverse(),
			"params": Vector4(maxf(half.x, 0.001), maxf(half.y, 0.001), maxf(half.z, 0.001), 0.0),
			"taper": Vector2(bow_taper_ratio, bow_tip_width_ratio),
			"planes": PackedVector4Array(),
		}

	if shape is SphereShape3D:
		var sphere: SphereShape3D = shape as SphereShape3D
		var r: float = maxf(sphere.radius, 0.001)
		return {
			"enabled": true,
			"shape_type": MaskShapeType.SPHERE,
			"inv_transform": safe_xform.affine_inverse(),
			"params": Vector4(r, r, r, 0.0),
			"taper": Vector2.ZERO,
			"planes": PackedVector4Array(),
		}

	if shape is CylinderShape3D:
		var cyl: CylinderShape3D = shape as CylinderShape3D
		return {
			"enabled": true,
			"shape_type": MaskShapeType.CYLINDER,
			"inv_transform": safe_xform.affine_inverse(),
			"params": Vector4(maxf(cyl.radius, 0.001), maxf(cyl.height * 0.5, 0.001), 0.0, 0.0),
			"taper": Vector2.ZERO,
			"planes": PackedVector4Array(),
		}

	if shape is CapsuleShape3D:
		var cap: CapsuleShape3D = shape as CapsuleShape3D
		var r_cap: float = maxf(cap.radius, 0.001)
		var seg_half_h: float = maxf(cap.height * 0.5 - r_cap, 0.0)
		return {
			"enabled": true,
			"shape_type": MaskShapeType.CAPSULE,
			"inv_transform": safe_xform.affine_inverse(),
			"params": Vector4(r_cap, seg_half_h, 0.0, 0.0),
			"taper": Vector2.ZERO,
			"planes": PackedVector4Array(),
		}

	if shape is ConvexPolygonShape3D:
		var planes: PackedVector4Array = _get_convex_planes_cached(shape as ConvexPolygonShape3D)
		if not planes.is_empty():
			return {
				"enabled": true,
				"shape_type": MaskShapeType.CONVEX,
				"inv_transform": safe_xform.affine_inverse(),
				"params": Vector4.ZERO,
				"taper": Vector2.ZERO,
				"planes": planes,
			}

	# Fallback genérico via AABB da malha de debug.
	var debug_mesh: ArrayMesh = shape.get_debug_mesh()
	if debug_mesh != null:
		var aabb: AABB = debug_mesh.get_aabb()
		if aabb.size.length_squared() > 0.00001:
			var shifted_xform: Transform3D = safe_xform * Transform3D(Basis.IDENTITY, aabb.get_center())
			var half_aabb: Vector3 = aabb.size * 0.5
			return {
				"enabled": true,
				"shape_type": MaskShapeType.BOX,
				"inv_transform": shifted_xform.affine_inverse(),
				"params": Vector4(
					maxf(half_aabb.x, 0.001),
					maxf(half_aabb.y, 0.001),
					maxf(half_aabb.z, 0.001),
					0.0
				),
				"taper": Vector2.ZERO,
				"planes": PackedVector4Array(),
			}

	return _make_disabled_data()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if get_active_collision_shape() == null:
		warnings.append("Adicione um filho CollisionShape3D ativo (ex.: MaskShape) com Shape3D para definir o recorte da água.")
	return warnings


func _make_disabled_data() -> Dictionary:
	return {
		"enabled": false,
		"shape_type": MaskShapeType.NONE,
		"inv_transform": Transform3D.IDENTITY,
		"params": Vector4.ZERO,
		"taper": Vector2.ZERO,
		"planes": PackedVector4Array(),
	}


func _get_convex_planes_cached(convex: ConvexPolygonShape3D) -> PackedVector4Array:
	var shape_id: int = convex.get_instance_id()
	if shape_id == _cached_convex_shape_id and not _cached_convex_planes.is_empty():
		return _cached_convex_planes

	var planes := PackedVector4Array()
	var debug_mesh: ArrayMesh = convex.get_debug_mesh()
	if debug_mesh == null or debug_mesh.get_surface_count() == 0:
		return planes

	var arrays: Array = debug_mesh.surface_get_arrays(0)
	if arrays.is_empty():
		return planes
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	if verts.size() < 3:
		return planes

	var center := Vector3.ZERO
	for v: Vector3 in verts:
		center += v
	center /= float(verts.size())

	var tri_count: int = verts.size() / 3
	for t: int in range(tri_count):
		var a: Vector3 = verts[t * 3]
		var b: Vector3 = verts[t * 3 + 1]
		var c: Vector3 = verts[t * 3 + 2]
		var n: Vector3 = (b - a).cross(c - a)
		var len_sq: float = n.length_squared()
		if len_sq < 0.0000001:
			continue
		n /= sqrt(len_sq)
		if n.dot(a - center) < 0.0:
			n = -n
		var d: float = -n.dot(a)

		var duplicate: bool = false
		for existing: Vector4 in planes:
			if existing.x * n.x + existing.y * n.y + existing.z * n.z > 0.9985 and absf(existing.w - d) < 0.002:
				duplicate = true
				break
		if not duplicate:
			planes.append(Vector4(n.x, n.y, n.z, d))
			if planes.size() >= MAX_CONVEX_PLANES:
				break

	_cached_convex_shape_id = shape_id
	_cached_convex_planes = planes
	return planes


func _safe_global_transform(node: Node3D) -> Transform3D:
	var xform: Transform3D
	if is_inside_tree() and node.is_inside_tree():
		xform = node.global_transform
	elif node == self:
		xform = transform
	else:
		xform = transform * node.transform

	var b: Basis = xform.basis
	if b.x.length_squared() < 0.000001:
		b.x = Vector3(0.001, 0.0, 0.0)
	if b.y.length_squared() < 0.000001:
		b.y = Vector3(0.0, 0.001, 0.0)
	if b.z.length_squared() < 0.000001:
		b.z = Vector3(0.0, 0.0, 0.001)
	return Transform3D(b, xform.origin)


func _mark_preview_dirty() -> void:
	_preview_dirty = true


func _update_editor_preview() -> void:
	if not Engine.is_editor_hint():
		return

	var col_shape: CollisionShape3D = get_active_collision_shape()
	var show_preview: bool = (
		mask_enabled
		and visible
		and col_shape != null
		and col_shape.shape is BoxShape3D
		and bow_taper_ratio > 0.001
	)

	if not show_preview:
		if _preview_mesh_instance != null:
			_preview_mesh_instance.visible = false
		return

	var box: BoxShape3D = col_shape.shape as BoxShape3D
	var half: Vector3 = box.size * 0.5
	var sig: String = "%.4f|%.4f|%.4f|%.3f|%.3f|%s" % [
		half.x,
		half.y,
		half.z,
		bow_taper_ratio,
		bow_tip_width_ratio,
		str(col_shape.transform),
	]
	if not _preview_dirty and sig == _last_preview_signature and _preview_mesh_instance != null:
		_preview_mesh_instance.visible = true
		return

	_last_preview_signature = sig
	_preview_dirty = false
	_ensure_preview_mesh_instance()
	_preview_mesh_instance.transform = col_shape.transform
	_preview_mesh_instance.visible = true

	var imm: ImmediateMesh = _preview_mesh_instance.mesh as ImmediateMesh
	imm.clear_surfaces()
	imm.surface_begin(Mesh.PRIMITIVE_LINES)

	var hx: float = maxf(half.x, 0.001)
	var hy: float = maxf(half.y, 0.001)
	var hz: float = maxf(half.z, 0.001)
	var taper_x: float = lerpf(-hx, hx, clampf(bow_taper_ratio, 0.0, 1.0))
	var tip_hz: float = hz * clampf(bow_tip_width_ratio, 0.0, 1.0)

	# Contorno superior e inferior do recorte afunilado da proa (-X) à popa (+X).
	for sign_y: float in [-1.0, 1.0]:
		var y: float = sign_y * hy
		var pts: Array[Vector3] = [
			Vector3(-hx, y, -tip_hz),
			Vector3(taper_x, y, -hz),
			Vector3(hx, y, -hz),
			Vector3(hx, y, hz),
			Vector3(taper_x, y, hz),
			Vector3(-hx, y, tip_hz),
		]
		for i: int in range(pts.size()):
			imm.surface_add_vertex(pts[i])
			imm.surface_add_vertex(pts[(i + 1) % pts.size()])

	# Arestas verticais conectando topo e base.
	var vertical_anchors: Array[Vector2] = [
		Vector2(-hx, -tip_hz),
		Vector2(taper_x, -hz),
		Vector2(hx, -hz),
		Vector2(hx, hz),
		Vector2(taper_x, hz),
		Vector2(-hx, tip_hz),
	]
	for anchor: Vector2 in vertical_anchors:
		imm.surface_add_vertex(Vector3(anchor.x, -hy, anchor.y))
		imm.surface_add_vertex(Vector3(anchor.x, hy, anchor.y))

	imm.surface_end()


func _ensure_preview_mesh_instance() -> void:
	if _preview_mesh_instance != null and is_instance_valid(_preview_mesh_instance):
		return
	_preview_mesh_instance = MeshInstance3D.new()
	_preview_mesh_instance.name = "_WaterMaskTaperPreview"
	_preview_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.22, 0.88, 1.0, 0.92)
	mat.no_depth_test = false
	_preview_mesh_instance.material_override = mat
	_preview_mesh_instance.mesh = ImmediateMesh.new()
	add_child(_preview_mesh_instance)
