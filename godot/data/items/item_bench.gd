class_name ItemBench
extends RefCounted
## Túi đồ (item bench) — dữ liệu, không phải node.
## 12 ô (3 cột × 4 hàng) trượt slide. Item đang ở đây chưa cộng chỉ số; kéo lên unit mới mặc.
## UI chỉ đọc/ghi qua các hàm bên dưới.

signal changed

const MAX_SLOTS := 12

var slots: Array[ItemInstance] = []


## Tạo túi đồ với số ô cho trước (mặc định MAX_SLOTS).
func _init(size := MAX_SLOTS) -> void:
	slots.resize(maxi(size, 1))


## Còn ô trống không.
func has_space() -> bool:
	for stack: ItemInstance in slots:
		if stack == null:
			return true
	return false


## Chỉ số ô trống đầu tiên; -1 nếu túi đầy.
func first_empty() -> int:
	for i in slots.size():
		if slots[i] == null:
			return i
	return -1


## Đặt item vào ô trống đầu tiên; trả về chỉ số ô, -1 nếu túi đầy.
func add_item(stack: ItemInstance) -> int:
	if stack == null:
		return -1
	var index := first_empty()
	if index < 0:
		return -1
	slots[index] = stack
	changed.emit()
	return index


## Lấy item ở một ô ra (ô đó thành trống); null nếu ô trống/không hợp lệ.
func take_at(index: int) -> ItemInstance:
	if index < 0 or index >= slots.size():
		return null
	var stack := slots[index]
	slots[index] = null
	if stack != null:
		changed.emit()
	return stack


## Đặt chồng item vào một ô; false nếu chỉ số ngoài túi.
func put_at(index: int, stack: ItemInstance) -> bool:
	if index < 0 or index >= slots.size():
		return false
	slots[index] = stack
	changed.emit()
	return true


## Đổi chỗ hai ô (bỏ qua nếu chỉ số không hợp lệ/trùng nhau).
func swap(index_a: int, index_b: int) -> void:
	if index_a < 0 or index_b < 0 or index_a >= slots.size() \
			or index_b >= slots.size() or index_a == index_b:
		return
	var temp := slots[index_a]
	slots[index_a] = slots[index_b]
	slots[index_b] = temp
	changed.emit()


## Làm trống toàn bộ túi.
func clear() -> void:
	for i in slots.size():
		slots[i] = null
	changed.emit()


## Tổng số chồng item đang có trong túi.
func count() -> int:
	var total := 0
	for stack: ItemInstance in slots:
		if stack != null:
			total += 1
	return total
