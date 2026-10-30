class_name ItemBench
extends RefCounted
## Tui do (item bench) — DU LIEU, khong phai node.
##
## 8 o co dinh giong BenchItems cua bai giang. Item dang o day chua cong chi so;
## keo len unit moi mac. UI (scenes/item_shop/item_shop_ui.gd) chi doc/ghi qua
## cac ham ben duoi.

signal changed

const MAX_SLOTS := 8

var slots: Array[ItemInstance] = []


func _init(size := MAX_SLOTS) -> void:
	slots.resize(maxi(size, 1))


func has_space() -> bool:
	for stack: ItemInstance in slots:
		if stack == null:
			return true
	return false


func first_empty() -> int:
	for i in slots.size():
		if slots[i] == null:
			return i
	return -1


func add_item(stack: ItemInstance) -> int:
	if stack == null:
		return -1
	var index := first_empty()
	if index < 0:
		return -1
	slots[index] = stack
	changed.emit()
	return index


func take_at(index: int) -> ItemInstance:
	if index < 0 or index >= slots.size():
		return null
	var stack := slots[index]
	slots[index] = null
	if stack != null:
		changed.emit()
	return stack


func put_at(index: int, stack: ItemInstance) -> bool:
	if index < 0 or index >= slots.size():
		return false
	slots[index] = stack
	changed.emit()
	return true


func swap(index_a: int, index_b: int) -> void:
	if index_a < 0 or index_b < 0 or index_a >= slots.size() \
			or index_b >= slots.size() or index_a == index_b:
		return
	var temp := slots[index_a]
	slots[index_a] = slots[index_b]
	slots[index_b] = temp
	changed.emit()


func clear() -> void:
	for i in slots.size():
		slots[i] = null
	changed.emit()


func count() -> int:
	var total := 0
	for stack: ItemInstance in slots:
		if stack != null:
			total += 1
	return total
