class_name ItemDB
extends Resource
## Danh sach item + cong thuc ghep (data/items/item_db.tres).
##
## `items` gom CA component va item ghep: ItemField dung danh sach nay de ghep
## atlas icon, UI dung de tim item theo id. `recipes` chi chua cong thuc.
##
## NGUON SU THAT cua tung item la data/items/<id>.tres; file nay chi giu duong
## dan toi chung (`[ext_resource]`) chu KHONG copy du lieu. Sua chi so item thi
## sua file <id>.tres; them item moi thi them file + 1 dong trong `items`.
## THU TU `items` phai giu nguyen vi no quyet dinh index icon trong atlas.

@export var items: Array[Item] = []
@export var recipes: Array[ItemRecipe] = []

var _by_id: Dictionary = {}
var _icon_index: Dictionary = {}


func _ensure_cache() -> void:
	if not _by_id.is_empty():
		return
	for i in items.size():
		var item := items[i]
		if item == null:
			continue
		_by_id[item.id] = item
		if item.icon != null:
			_icon_index[item.id] = i


func get_item(id: StringName) -> Item:
	_ensure_cache()
	return _by_id.get(id, null)


func get_component_items() -> Array[Item]:
	var out: Array[Item] = []
	for item: Item in items:
		if item != null and item.component:
			out.append(item)
	return out


func find_recipe(item_a: Item, item_b: Item) -> ItemRecipe:
	if item_a == null or item_b == null:
		return null
	for recipe: ItemRecipe in recipes:
		if recipe != null and recipe.can_be_combined(item_a, item_b):
			return recipe
	return null


## Tim cong thuc giua item moi va 1 item da mac tren unit.
func get_recipe_for_new_item(equipped: Array[ItemInstance],
		new_item: Item) -> ItemRecipe:
	if new_item == null or not new_item.component:
		return null
	for stack: ItemInstance in equipped:
		if stack == null or stack.item == null or not stack.item.component:
			continue
		var recipe := find_recipe(stack.item, new_item)
		if recipe != null:
			return recipe
	return null


func find_instance_with_item(equipped: Array[ItemInstance],
		item: Item) -> int:
	for i in equipped.size():
		var stack := equipped[i]
		if stack != null and stack.item != null and item != null \
				and stack.item.id == item.id:
			return i
	return -1


func make_instance(id: StringName) -> ItemInstance:
	var item := get_item(id)
	return ItemInstance.new(item) if item != null else null


## Chi so icon trong atlas cua ItemField (index trong `items`). -1 = khong co.
func icon_index(item: Item) -> int:
	if item == null:
		return -1
	_ensure_cache()
	return int(_icon_index.get(item.id, -1))


func _to_string() -> String:
	return "ItemDB(%d items, %d recipes)" % [items.size(), recipes.size()]
