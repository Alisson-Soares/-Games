class_name MissionData
extends Resource
## Resource de definição de contrato (tipo, categoria, bioma, alvo, clima, recompensas e ordem).

enum MissionCategory {
	STORY = 0,
	SIDE = 1,
	SEASONAL = 2,
}

@export var mission_id: StringName = &""
@export var mission_type: StringName = &""
@export var biome: StringName = &""
@export var weather_preset: StringName = &""

@export_group("Board & Narrative")
@export var title_key: String = ""
@export var description_key: String = ""
@export var area_hint_key: String = ""
@export var category: MissionCategory = MissionCategory.STORY
@export var order_index: int = 0
@export var availability_tag: String = ""
@export var max_depth_hint: float = 0.0

@export_group("Search & Risk")
@export var search_radius_min: float = 28.0
@export var search_radius_max: float = 52.0
@export var is_surface_only: bool = false
@export var allow_predator_and_cut: bool = true
@export var required_min_depth: float = 0.0

@export_group("Economy")
@export var reward_bonus: int = 180
@export var reward_normal: int = 130
@export var reward_reduced: int = 85
@export var reward_minimum: int = 60
@export var cable_fee: int = 20


func get_title() -> String:
	if not title_key.is_empty():
		return LocalizationManager.t(title_key, {}, String(mission_id))
	return String(mission_id)


func get_description() -> String:
	if not description_key.is_empty():
		return LocalizationManager.t(description_key, {}, "")
	return ""


func get_area_hint() -> String:
	if not area_hint_key.is_empty():
		return LocalizationManager.t(area_hint_key, {}, "")
	return ""


func get_category_label() -> String:
	match category:
		MissionCategory.SEASONAL:
			return LocalizationManager.t("missions.categories.seasonal")
		MissionCategory.SIDE:
			return LocalizationManager.t("missions.categories.side")
		_:
			return LocalizationManager.t("missions.categories.story")

