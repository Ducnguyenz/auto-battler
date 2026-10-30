class_name UnitModifiers
extends RefCounted
## Bo modifier cua 1 unit (RefCounted, khong phai Node).
##
## UnitRec / BattleUnitData deu la du lieu thuan nen khong the gan
## ModifierHandler extends Node nhu bai giang. Class nay thay the:
##   - tu tao Modifier khi can (khong can mang modifier_types trong Inspector)
##   - add/remove theo source
##   - get_modified_value(base, type)
##
## Chi so goc luon lay tu UnitStats; modifier chi song trong 1 tran / 1 record.

var modifiers: Dictionary = {}


func get_modifier(type: Modifier.Type) -> Modifier:
	if not modifiers.has(type):
		modifiers[type] = Modifier.new(type)
	return modifiers[type]


func has_modifier(type: Modifier.Type) -> bool:
	return modifiers.has(type)


## Cong 1 gia tri vao loai chi so `type`. `source` rong = lay tu value.source.
func add_value(type: Modifier.Type, value: ModifierValue,
		source := "") -> void:
	if value == null:
		return
	get_modifier(type).add_new_value(value, source)


func remove_source(source: String) -> void:
	for modifier: Modifier in modifiers.values():
		modifier.remove_value(source)


func clear() -> void:
	for modifier: Modifier in modifiers.values():
		modifier.clear_values()
	modifiers.clear()


func get_modified_value(base: float, type: Modifier.Type) -> float:
	if not modifiers.has(type):
		return base
	return (modifiers[type] as Modifier).get_modified_value(base)


func get_value(base: float, type: Modifier.Type) -> float:
	return get_modified_value(base, type)


func _to_string() -> String:
	var parts := PackedStringArray()
	for modifier: Modifier in modifiers.values():
		if not modifier.is_empty():
			parts.append(str(modifier))
	return "\n".join(parts)
