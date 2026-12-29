class_name ShopItemData
extends Resource
## Definição de item/serviço comercializado no NPC vendedor do cais.

enum EntryType {
	CONSUMABLE_REFILL = 0,
	EQUIPMENT_ITEM = 1,
	BOAT_LIGHT_UPGRADE = 2,
	SERVICE_REPAIR_WINCH = 3,
}

@export var shop_id: StringName = &""
@export var entry_type: EntryType = EntryType.CONSUMABLE_REFILL
@export var title_key: String = ""
@export var description_key: String = ""
@export var price: int = 50
@export var target_item_id: StringName = &""
@export var boat_light_upgrade: BoatLightUpgradeData = null
