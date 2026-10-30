class_name Modifier
extends RefCounted
## Gom nhieu ModifierValue cho CUNG 1 loai chi so, moi nguon 1 gia tri.
##
## Thu tu tinh (giong bai giang): ZERO thang -> cong FLAT -> nhan PERCENT.
## Vi du attack interval goc 1.0, Elf -10% va Boots -12%:
##   1.0 * (1 - 0.10 - 0.12) = 0.78 giay.

signal changed

enum Type {
	UNIT_MAXHEALTH,
	UNIT_MAXMANA,
	## Thoi gian GIUA 2 don (giay). Percent am = danh nhanh hon.
	UNIT_ATKSPEED,
	UNIT_AD,
	UNIT_AP,
	UNIT_ARMOR,
	UNIT_MAGICRESIST,
}

var type: Type
## source -> ModifierValue
var values: Dictionary = {}


func _init(new_type: Type = Type.UNIT_AD) -> void:
	type = new_type


func get_value(source: String) -> ModifierValue:
	return values.get(source, null)


## Them / thay gia tri cua 1 nguon. Luon copy de khong sua resource .tres.
func add_new_value(value: ModifierValue, new_source := "") -> void:
	if value == null:
		return
	var source := new_source if new_source != "" else value.source
	if source == "":
		source = "default"
	values[source] = value.copy_for(source)
	changed.emit()


func remove_value(source: String) -> void:
	if not values.has(source):
		return
	values.erase(source)
	changed.emit()


func clear_values() -> void:
	if values.is_empty():
		return
	values.clear()
	changed.emit()


func is_empty() -> bool:
	return values.is_empty()


func get_modified_value(base: float) -> float:
	if values.is_empty():
		return base

	# ZERO thang tat ca (vd hieu ung khoa chi so).
	for value: ModifierValue in values.values():
		if value.type == ModifierValue.Type.ZERO:
			return 0.0

	var flat := base
	for value: ModifierValue in values.values():
		if value.type == ModifierValue.Type.FLAT:
			flat += value.flat_value

	var percent := 1.0
	for value: ModifierValue in values.values():
		if value.type == ModifierValue.Type.PERCENT_BASED:
			percent += value.percent_value

	return flat * percent


func _to_string() -> String:
	return "> Modifier %s: %s" % [Type.keys()[type], values]
