class_name Modifier
extends RefCounted
## Gom nhiều ModifierValue cho cùng một loại chỉ số, mỗi nguồn một giá trị.
## Thứ tự tính: ZERO thắng -> cộng FLAT -> nhân PERCENT.
## Ví dụ tốc độ đánh gốc 1.0, Elf +10% và Gauntlet +12%: 1.0 × (1 + 0.10 + 0.12) = 1.22.
## Quy ước dấu: UNIT_ATTACK_SPEED phần trăm dương = đánh nhanh hơn; UNIT_START_MANA = mana có sẵn lúc vào trận (không phải max mana).

signal changed

enum Type {
	UNIT_MAXHEALTH,
	UNIT_MAXMANA,
	## Tốc độ đánh (hệ số nhân). Phần trăm dương = đánh nhanh hơn. BattleSim đổi sang thời gian giữa hai đòn: base_interval / (1 + percent).
	UNIT_ATTACK_SPEED,
	UNIT_AD,
	UNIT_AP,
	UNIT_ARMOR,
	UNIT_MAGICRESIST,
	## Mana có sẵn khi vào trận (cộng vào UnitStats.starting_mana).
	## Thêm ở cuối để không đổi số của các type cũ trong file .tres.
	UNIT_START_MANA,
}

var type: Type
## source -> ModifierValue
var values: Dictionary = {}


## Tạo bộ modifier cho một loại chỉ số.
func _init(new_type: Type = Type.UNIT_AD) -> void:
	type = new_type


## Giá trị của một nguồn; null nếu nguồn chưa có giá trị.
func get_value(source: String) -> ModifierValue:
	return values.get(source, null)


## Thêm/thay giá trị của một nguồn. Luôn copy để không sửa resource .tres.
func add_new_value(value: ModifierValue, new_source := "") -> void:
	if value == null:
		return
	var source := new_source if new_source != "" else value.source
	if source == "":
		source = "default"
	values[source] = value.copy_for(source)
	changed.emit()


## Gỡ giá trị của một nguồn.
func remove_value(source: String) -> void:
	if not values.has(source):
		return
	values.erase(source)
	changed.emit()


## Xoá toàn bộ giá trị của mọi nguồn.
func clear_values() -> void:
	if values.is_empty():
		return
	values.clear()
	changed.emit()


## Chưa có giá trị nào không.
func is_empty() -> bool:
	return values.is_empty()


## Áp dụng toàn bộ giá trị lên chỉ số gốc theo thứ tự ZERO -> FLAT -> PERCENT.
func get_modified_value(base: float) -> float:
	if values.is_empty():
		return base

	# ZERO thắng tất cả (ví dụ hiệu ứng khoá chỉ số).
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


## Chuỗi debug gồm loại chỉ số và các giá trị theo nguồn.
func _to_string() -> String:
	return "> Modifier %s: %s" % [Type.keys()[type], values]
