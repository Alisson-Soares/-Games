class_name WreckPieceData
extends Resource
## Metadados tipados de um modelo 3D individual de destroço (madeira ou metal).

enum WreckCategory {
	MADEIRA = 0,
	PARTE_DE_MOTOR = 1,
	HELICE = 2,
	PLACAS_DE_METAL = 3,
	ASSENTOS = 4,
	ANCORAS = 5,
	BARRAS_DE_METAL = 6,
	JANELAS = 7,
	VOLANTES = 8,
}

enum MetalBarProfile {
	NONE = 0,
	THIN = 1,
	THICK = 2,
}

enum CollisionShapeType {
	AUTO_BOX = 0,
	AUTO_CONVEX = 1,
}

@export var piece_id: StringName = &""
@export var scene: PackedScene = null
@export var category: WreckCategory = WreckCategory.MADEIRA
@export var bar_profile: MetalBarProfile = MetalBarProfile.NONE
@export var subtype: StringName = &""
@export var tags: Array[StringName] = []

@export_group("Flutuabilidade e Encaixe")
@export var is_metal: bool = false
@export var can_float: bool = false
@export var base_weight: float = 1.0
@export var mesh_min_y: float = 0.0
@export var mesh_max_y: float = 0.1
@export var mesh_aabb_size: Vector3 = Vector3(0.5, 0.2, 0.5)
@export var mesh_aabb_center: Vector3 = Vector3.ZERO
@export var float_sink_offset: float = 0.032
@export var seabed_embed_depth: float = 0.04
@export var random_scale_range: Vector2 = Vector2(0.9, 1.1)

@export_group("Colisão")
@export var collision_shape_type: CollisionShapeType = CollisionShapeType.AUTO_BOX


## Invariante: somente MADEIRA pode ser não-metálica.
func get_effective_is_metal() -> bool:
	return category != WreckCategory.MADEIRA or is_metal


## Invariante obrigatória: nenhuma peça de metal pode flutuar, mesmo se marcada no .tres.
func get_effective_can_float() -> bool:
	if get_effective_is_metal():
		return false
	return can_float


## Peças modeladas em pé com pivô no centro geométrico (para apoiar deitadas/inclinadas no leito).
func is_radial_upright() -> bool:
	return (
		category == WreckCategory.HELICE
		or category == WreckCategory.JANELAS
		or category == WreckCategory.VOLANTES
	)


static func get_all_categories() -> Array[int]:
	return [
		WreckCategory.MADEIRA,
		WreckCategory.PARTE_DE_MOTOR,
		WreckCategory.HELICE,
		WreckCategory.PLACAS_DE_METAL,
		WreckCategory.ASSENTOS,
		WreckCategory.ANCORAS,
		WreckCategory.BARRAS_DE_METAL,
		WreckCategory.JANELAS,
		WreckCategory.VOLANTES,
	]


static func get_metal_categories() -> Array[int]:
	return [
		WreckCategory.PARTE_DE_MOTOR,
		WreckCategory.HELICE,
		WreckCategory.PLACAS_DE_METAL,
		WreckCategory.ASSENTOS,
		WreckCategory.ANCORAS,
		WreckCategory.BARRAS_DE_METAL,
		WreckCategory.JANELAS,
		WreckCategory.VOLANTES,
	]


static func get_category_name(cat: int) -> String:
	match cat:
		WreckCategory.MADEIRA:
			return "MADEIRA"
		WreckCategory.PARTE_DE_MOTOR:
			return "PARTE_DE_MOTOR"
		WreckCategory.HELICE:
			return "HELICE"
		WreckCategory.PLACAS_DE_METAL:
			return "PLACAS_DE_METAL"
		WreckCategory.ASSENTOS:
			return "ASSENTOS"
		WreckCategory.ANCORAS:
			return "ANCORAS"
		WreckCategory.BARRAS_DE_METAL:
			return "BARRAS_DE_METAL"
		WreckCategory.JANELAS:
			return "JANELAS"
		WreckCategory.VOLANTES:
			return "VOLANTES"
		_:
			return "NENHUMA"


static func get_category_short_name(cat: int) -> String:
	match cat:
		WreckCategory.MADEIRA:
			return "Mad"
		WreckCategory.PARTE_DE_MOTOR:
			return "Mot"
		WreckCategory.HELICE:
			return "Hel"
		WreckCategory.PLACAS_DE_METAL:
			return "Pla"
		WreckCategory.ASSENTOS:
			return "Ass"
		WreckCategory.ANCORAS:
			return "Anc"
		WreckCategory.BARRAS_DE_METAL:
			return "Bar"
		WreckCategory.JANELAS:
			return "Jan"
		WreckCategory.VOLANTES:
			return "Vol"
		_:
			return "-"
