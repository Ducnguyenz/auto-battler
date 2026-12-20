class_name ItemDB
extends Resource
## Danh sách item + công thức ghép (item_db.tres).
## `items` gồm cả linh kiện và item ghép: ItemField dùng để ghép atlas icon, UI dùng để tìm item theo id. `recipes` chỉ chứa công thức.
## Nguồn sự thật của từng item là data/items/<id>.tres; file này chỉ giữ đường dẫn tới chúng.
## Thứ tự `items` phải giữ nguyên vì quyết định index icon trong atlas.

## Danh sách mọi item (cả linh kiện lẫn item ghép). Thứ tự quyết định index icon trong atlas.
@export var items: Array[Item] = []
## Danh sách công thức ghép hai linh kiện.
@export var recipes: Array[ItemRecipe] = []

var _by_id: Dictionary = {}
var _icon_index: Dictionary = {}


## Dựng cache tra cứu theo id nếu chưa có.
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


## Tra item theo id; null nếu không có.
func get_item(id: StringName) -> Item:
	_ensure_cache()
	return _by_id.get(id, null)


## Danh sách linh kiện mua được ở shop (để roll đợt hàng).
func get_component_items() -> Array[Item]:
	var out: Array[Item] = []
	for item: Item in items:
		if item != null and item.component:
			out.append(item)
	return out


## Tìm công thức ghép hai linh kiện bất kỳ; null nếu không ghép được.
func find_recipe(item_a: Item, item_b: Item) -> ItemRecipe:
	if item_a == null or item_b == null:
		return null
	for recipe: ItemRecipe in recipes:
		if recipe != null and recipe.can_be_combined(item_a, item_b):
			return recipe
	return null


## Tìm công thức giữa item mới và một item đã mặc trên unit.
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


## Tìm vị trí bản item đầu tiên trong danh sách đang dùng id đã cho; -1 nếu không có.
func find_instance_with_item(equipped: Array[ItemInstance],
		item: Item) -> int:
	for i in equipped.size():
		var stack := equipped[i]
		if stack != null and stack.item != null and item != null \
				and stack.item.id == item.id:
			return i
	return -1


## Tạo một bản item mới từ id trong kho dữ liệu.
func make_instance(id: StringName) -> ItemInstance:
	var item := get_item(id)
	return ItemInstance.new(item) if item != null else null


## Chỉ số icon trong atlas của ItemField (index trong `items`). -1 = không có.
func icon_index(item: Item) -> int:
	if item == null:
		return -1
	_ensure_cache()
	return int(_icon_index.get(item.id, -1))


## Chuỗi debug gồm số item và số công thức.
func _to_string() -> String:
	return "ItemDB(%d items, %d recipes)" % [items.size(), recipes.size()]
