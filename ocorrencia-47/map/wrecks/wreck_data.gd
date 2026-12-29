class_name WreckData
extends Resource
## Registro lógico leve de um local de destroços (persiste em memória mesmo quando descarregado por distância).

enum WreckKind {
	DRIFT_SURFACE = 0,
	SHALLOW_WRECK = 1,
	DEEP_WRECK = 2,
	AMBIENT_DEBRIS = 3,
}

@export var wreck_id: StringName = &""
@export var position: Vector3 = Vector3.ZERO
@export var depth: float = 0.0
@export var seabed_depth: float = 0.0
@export var biome: SeabedBiomes.PrimaryBiome = SeabedBiomes.PrimaryBiome.SHALLOW
@export var wreck_kind: WreckKind = WreckKind.SHALLOW_WRECK
@export var landmark_ref_id: StringName = &""
@export var is_mission_site: bool = false
@export var props_seed: int = 0
@export var forced_piece_count: int = 0
