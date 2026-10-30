class_name ItemRecipe
extends Resource
## Cong thuc ghep 2 component thanh 1 item moi.

@export var source_item_1: Item
@export var source_item_2: Item
@export var result: Item


func can_be_combined(item1: Item, item2: Item) -> bool:
	if item1 == null or item2 == null or result == null:
		return false
	if source_item_1 == null or source_item_2 == null:
		return false
	var same := source_item_1.id == item1.id and source_item_2.id == item2.id
	var cross := source_item_1.id == item2.id and source_item_2.id == item1.id
	return same or cross


func get_other_source_item(item: Item) -> Item:
	if item == null:
		return null
	if source_item_1 != null and source_item_1.id == item.id:
		return source_item_2
	if source_item_2 != null and source_item_2.id == item.id:
		return source_item_1
	return null
