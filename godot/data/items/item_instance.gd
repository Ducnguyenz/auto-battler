class_name ItemInstance
extends RefCounted
## 1 ban item cu the dang nam trong tui / tren unit.
##
## Item la Resource dung chung (shop, .tres). ItemInstance giu `uid` rieng de
## modifier source khong trung khi 2 unit cung mac 1 loai item, va de UI biet
## item nao dang duoc keo.

static var _next_uid := 1

var item: Item
var uid := 0


func _init(p_item: Item = null) -> void:
	item = p_item
	uid = _next_uid
	_next_uid += 1


func is_valid() -> bool:
	return item != null


## Khoa source cho UnitModifiers (moi ban item 1 khoa).
func source_id() -> String:
	return "item_%d" % uid


func display_name() -> String:
	return item.name if item != null else "?"


func _to_string() -> String:
	return "ItemInstance(%s#%d)" % [display_name(), uid]
