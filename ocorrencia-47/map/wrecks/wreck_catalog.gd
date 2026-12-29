class_name WreckCatalog
extends Resource
## Catálogo configurável de peças de destroços, pesos por categoria e regras de sorteio.

const FORBIDDEN_ID_TOKENS: Array[String] = [
	"ref_",
	"ref_escala",
	"preview_",
	"_kit",
	"barco_rs047",
	"mergulhador",
	"plano_linha",
]

@export var pieces: Array[WreckPieceData] = []

@export_group("Pesos de Sorteio")
@export var category_weights: Dictionary = {
	WreckPieceData.WreckCategory.MADEIRA: 2.2,
	WreckPieceData.WreckCategory.PARTE_DE_MOTOR: 1.0,
	WreckPieceData.WreckCategory.HELICE: 1.0,
	WreckPieceData.WreckCategory.PLACAS_DE_METAL: 1.2,
	WreckPieceData.WreckCategory.ASSENTOS: 1.0,
	WreckPieceData.WreckCategory.ANCORAS: 0.9,
	WreckPieceData.WreckCategory.BARRAS_DE_METAL: 1.0,
	WreckPieceData.WreckCategory.JANELAS: 1.0,
	WreckPieceData.WreckCategory.VOLANTES: 0.9,
}

## Ponderação opcional para subtipos de BARRAS_DE_METAL (THIN = barra_fina, THICK = barra_grossa).
@export var bar_profile_weights: Dictionary = {
	WreckPieceData.MetalBarProfile.THIN: 1.0,
	WreckPieceData.MetalBarProfile.THICK: 1.0,
}

@export_group("Regras de Diversidade e Flutuação")
@export_range(0.0, 1.0, 0.01) var floating_wood_probability: float = 0.55
@export_range(1, 35, 1) var min_distinct_models_before_repeat: int = 8
@export_range(0.05, 0.9, 0.01) var first_metal_same_type_weight_multiplier: float = 0.25


func is_piece_id_forbidden(id: StringName) -> bool:
	var low: String = String(id).to_lower()
	if low.is_empty():
		return true
	for tok: String in FORBIDDEN_ID_TOKENS:
		if low.contains(tok):
			return true
	return false


func get_valid_pieces() -> Array[WreckPieceData]:
	var out: Array[WreckPieceData] = []
	var seen: Dictionary = {}
	for p: WreckPieceData in pieces:
		if p == null or p.scene == null:
			continue
		if is_piece_id_forbidden(p.piece_id):
			continue
		if seen.has(p.piece_id):
			continue
		seen[p.piece_id] = true
		out.append(p)
	return out


func get_pieces_by_category(cat: int) -> Array[WreckPieceData]:
	var out: Array[WreckPieceData] = []
	for p: WreckPieceData in get_valid_pieces():
		if int(p.category) == cat:
			out.append(p)
	return out


func get_category_weight(cat: int) -> float:
	if category_weights.has(cat):
		return maxf(float(category_weights[cat]), 0.0)
	var str_key: String = str(cat)
	if category_weights.has(str_key):
		return maxf(float(category_weights[str_key]), 0.0)
	return 1.0


func get_bar_profile_weight(profile: int) -> float:
	if bar_profile_weights.has(profile):
		return maxf(float(bar_profile_weights[profile]), 0.0)
	var str_key: String = str(profile)
	if bar_profile_weights.has(str_key):
		return maxf(float(bar_profile_weights[str_key]), 0.0)
	return 1.0


func get_piece_by_id(id: StringName) -> WreckPieceData:
	for p: WreckPieceData in get_valid_pieces():
		if p.piece_id == id:
			return p
	return null


func validate_catalog() -> Dictionary:
	var valid: Array[WreckPieceData] = get_valid_pieces()
	var counts: Dictionary = {}
	var bad_metal_float: Array[StringName] = []
	var bar_thin_count: int = 0
	var bar_thick_count: int = 0

	for cat: int in WreckPieceData.get_all_categories():
		counts[cat] = 0

	for p: WreckPieceData in valid:
		var c: int = int(p.category)
		counts[c] = int(counts.get(c, 0)) + 1
		if p.get_effective_is_metal() and p.get_effective_can_float():
			bad_metal_float.append(p.piece_id)
		if p.category == WreckPieceData.WreckCategory.BARRAS_DE_METAL:
			if p.bar_profile == WreckPieceData.MetalBarProfile.THIN:
				bar_thin_count += 1
			elif p.bar_profile == WreckPieceData.MetalBarProfile.THICK:
				bar_thick_count += 1

	return {
		"total_raw": pieces.size(),
		"total_valid": valid.size(),
		"category_counts": counts,
		"bad_metal_float": bad_metal_float,
		"bar_thin_count": bar_thin_count,
		"bar_thick_count": bar_thick_count,
	}
