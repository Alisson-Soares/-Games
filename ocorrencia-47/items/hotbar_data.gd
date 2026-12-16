class_name HotbarData
extends Resource
## Modelo de dados extensível de 4 slots fixos para a hotbar e futura ponte com inventário.

const SLOT_COUNT: int = 4

signal slots_changed()
signal slot_changed(slot_index: int, item: ItemBase)
signal slots_swapped(from_index: int, to_index: int)

var _slots: Array[ItemBase] = [null, null, null, null]


func get_slot_count() -> int:
	return SLOT_COUNT


func is_valid_index(index: int) -> bool:
	return index >= 0 and index < SLOT_COUNT


func get_slot(index: int) -> ItemBase:
	if not is_valid_index(index):
		return null
	return _slots[index]


func get_all_slots() -> Array[ItemBase]:
	return _slots.duplicate()


func set_slot(index: int, item: ItemBase) -> ItemBase:
	if not is_valid_index(index):
		return null
	var previous: ItemBase = _slots[index]
	_slots[index] = item
	slot_changed.emit(index, item)
	slots_changed.emit()
	return previous


func insert_item(item: ItemBase) -> int:
	if item == null:
		return -1
	var empty_idx: int = find_first_empty()
	if empty_idx == -1:
		return -1
	_slots[empty_idx] = item
	slot_changed.emit(empty_idx, item)
	slots_changed.emit()
	return empty_idx


func remove_slot(index: int) -> ItemBase:
	if not is_valid_index(index):
		return null
	var removed: ItemBase = _slots[index]
	if removed == null:
		return null
	_slots[index] = null
	slot_changed.emit(index, null)
	slots_changed.emit()
	return removed


func swap_slots(from_index: int, to_index: int) -> bool:
	if not is_valid_index(from_index) or not is_valid_index(to_index):
		return false
	if from_index == to_index:
		return false
	var tmp: ItemBase = _slots[from_index]
	_slots[from_index] = _slots[to_index]
	_slots[to_index] = tmp
	slot_changed.emit(from_index, _slots[from_index])
	slot_changed.emit(to_index, _slots[to_index])
	slots_swapped.emit(from_index, to_index)
	slots_changed.emit()
	return true


func find_first_empty() -> int:
	for i: int in range(SLOT_COUNT):
		if _slots[i] == null:
			return i
	return -1


func find_item_by_id(item_id: StringName) -> int:
	for i: int in range(SLOT_COUNT):
		var item: ItemBase = _slots[i]
		if item != null and item.item_id == item_id:
			return i
	return -1


func transfer_slot_to_external(index: int) -> ItemBase:
	return remove_slot(index)


func receive_item_from_external(item: ItemBase, preferred_slot: int = -1) -> Dictionary:
	if item == null:
		return {"ok": false, "slot": -1, "displaced": null}
	if preferred_slot >= 0:
		if not is_valid_index(preferred_slot):
			return {"ok": false, "slot": -1, "displaced": null}
		var displaced: ItemBase = set_slot(preferred_slot, item)
		return {"ok": true, "slot": preferred_slot, "displaced": displaced}

	var empty_idx: int = insert_item(item)
	return {"ok": empty_idx != -1, "slot": empty_idx, "displaced": null}
