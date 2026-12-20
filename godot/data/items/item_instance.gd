class_name ItemInstance
extends RefCounted
## Một bản item cụ thể đang nằm trong túi / trên unit.
## Item là Resource dùng chung; ItemInstance giữ `uid` riêng để source modifier không trùng
## khi hai unit cùng mặc một loại item, và để UI biết item nào đang được kéo.

static var _next_uid := 1

var item: Item
var uid := 0


## Tạo bản item mới với uid tự tăng.
func _init(p_item: Item = null) -> void:
	item = p_item
	uid = _next_uid
	_next_uid += 1


## Bản item còn tham chiếu tới item hợp lệ không.
func is_valid() -> bool:
	return item != null


## Khoá source cho UnitModifiers (mỗi bản item một khoá).
func source_id() -> String:
	return "item_%d" % uid


## Tên item để hiển thị/debug theo dõi.
func display_name() -> String:
	return item.name if item != null else "?"


## Chuỗi debug gồm tên item và uid.
func _to_string() -> String:
	return "ItemInstance(%s#%d)" % [display_name(), uid]
