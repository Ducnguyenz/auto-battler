class_name ItemRecipe
extends Resource
## Công thức ghép hai linh kiện thành một item mới.

## Linh kiện thứ nhất của công thức.
@export var source_item_1: Item
## Linh kiện thứ hai của công thức.
@export var source_item_2: Item
## Item kết quả sau khi ghép.
@export var result: Item


## Hai item có ghép được theo công thức này không.
func can_be_combined(item1: Item, item2: Item) -> bool:
	if item1 == null or item2 == null or result == null:
		return false
	if source_item_1 == null or source_item_2 == null:
		return false
	var same := source_item_1.id == item1.id and source_item_2.id == item2.id
	var cross := source_item_1.id == item2.id and source_item_2.id == item1.id
	return same or cross


## Linh kiện còn lại của công thức khi đã biết một linh kiện.
func get_other_source_item(item: Item) -> Item:
	if item == null:
		return null
	if source_item_1 != null and source_item_1.id == item.id:
		return source_item_2
	if source_item_2 != null and source_item_2.id == item.id:
		return source_item_1
	return null
