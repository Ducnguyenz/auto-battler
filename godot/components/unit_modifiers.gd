class_name UnitModifiers
extends RefCounted
## Bộ modifier của một unit (RefCounted, không phải Node).
## UnitRec/BattleUnitData đều là dữ liệu thuần nên tự tạo Modifier khi cần, cộng/gỡ theo source,
## và tính giá trị đã sửa bằng `get_modified_value(base, type)`. Chỉ số gốc luôn lấy từ UnitStats.

var modifiers: Dictionary = {}


## Bộ modifier của loại chỉ số, tự tạo nếu chưa có.
func get_modifier(type: Modifier.Type) -> Modifier:
	if not modifiers.has(type):
		modifiers[type] = Modifier.new(type)
	return modifiers[type]


## Đã có modifier cho loại chỉ số này chưa.
func has_modifier(type: Modifier.Type) -> bool:
	return modifiers.has(type)


## Cộng một giá trị vào loại chỉ số `type`. `source` rỗng = lấy từ value.source.
func add_value(type: Modifier.Type, value: ModifierValue,
		source := "") -> void:
	if value == null:
		return
	get_modifier(type).add_new_value(value, source)


## Gỡ mọi giá trị thuộc một nguồn khỏi tất cả loại chỉ số.
func remove_source(source: String) -> void:
	for modifier: Modifier in modifiers.values():
		modifier.remove_value(source)


## Xoá toàn bộ modifier của unit.
func clear() -> void:
	for modifier: Modifier in modifiers.values():
		modifier.clear_values()
	modifiers.clear()


## Giá trị sau khi áp toàn bộ modifier của một loại chỉ số lên giá trị gốc.
func get_modified_value(base: float, type: Modifier.Type) -> float:
	if not modifiers.has(type):
		return base
	return (modifiers[type] as Modifier).get_modified_value(base)


## Alias của get_modified_value (giữ tương thích với code cũ).
func get_value(base: float, type: Modifier.Type) -> float:
	return get_modified_value(base, type)


## Chuỗi debug gồm các modifier đang có.
func _to_string() -> String:
	var parts := PackedStringArray()
	for modifier: Modifier in modifiers.values():
		if not modifier.is_empty():
			parts.append(str(modifier))
	return "\n".join(parts)
