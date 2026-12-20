class_name ItemUI
extends Control
## Một ô item 8x8 trong tooltip unit.
## Một Control 26x26 vẽ nền + viền + icon 8x8 phóng 2x bằng `_draw` — không thêm node ảnh, không tạo AtlasTexture mỗi lần hover.
## `interactive = true` -> hover icon mở tooltip chi tiết (popup_2). `interactive = false` -> chỉ để xem, không nhận chuột.
## Icon trong tooltip unit cũng bật interactive: TooltipHandler.is_mouse_over_tooltip() giữ popup unit mở khi chuột nằm trong popup, nên hover vào icon không làm popup nhấp nháy; tooltip item được đặt bên phải popup unit.

const SLOT_SIZE := 26.0
## Một pixel icon = 2.2 pixel màn hình.
const ICON_SCALE := 2.2

const BG_COLOR := Color(0.10, 0.08, 0.06, 1.0)
const BORDER_COLOR := Color(0.32, 0.24, 0.14, 1.0)
const BORDER_HOVER := Color(1.0, 0.84, 0.32, 1.0)
const EMPTY_DOT := Color(0.22, 0.18, 0.14, 1.0)

## false = chỉ để xem (không nhận chuột). Đặt false khi icon nằm trong một popup đang hover (tooltip unit), nếu không hover vào icon sẽ làm popup đó tự ẩn.
var interactive := true

var item: Item : set = _set_item

var _hover := false


## Đặt kích thước ô và nối tín hiệu hover.
func _ready() -> void:
	custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP if interactive \
		else Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = Control.CURSOR_HELP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if interactive:
		mouse_entered.connect(_on_mouse_entered)
		mouse_exited.connect(_on_mouse_exited)


## Đặt item của ô rồi vẽ lại.
func _set_item(value: Item) -> void:
	item = value
	queue_redraw()


## Rời cây: nếu tooltip chi tiết đang do icon này mở thì tắt nó.
func _exit_tree() -> void:
	# Icon có thể bị xoá khi popup đổi sang unit khác (mouse_exited không chạy) -> tắt luôn tooltip chi tiết nếu chính icon này đang mở nó.
	if not interactive:
		return
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler != null:
		handler.hide_hover_item(self)


## Hover vào icon: nổi ô và vẽ lại.
func _on_mouse_entered() -> void:
	_hover = true
	queue_redraw()
	if item == null:
		return
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler != null:
		var target_pos := global_position + Vector2(size.x + 6.0, 0.0)
		if handler.popup != null and handler.popup.visible and handler.popup.get_global_rect().has_point(global_position):
			# Nằm trong unit tooltip -> hiện ngay bên phải unit tooltip tránh che khuất nội dung
			var p_rect: Rect2 = handler.popup.get_global_rect()
			var screen_w := get_viewport_rect().size.x
			if p_rect.end.x + 210.0 <= screen_w:
				target_pos = Vector2(p_rect.end.x + 4.0, global_position.y - 12.0)
			else:
				target_pos = Vector2(p_rect.position.x - 208.0, global_position.y - 12.0)
		handler.show_hover_item(item, target_pos, self)


## Rời hover: tắt nổi và vẽ lại.
func _on_mouse_exited() -> void:
	_hover = false
	queue_redraw()
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler != null:
		handler.hide_hover_item(self)


## Vẽ nền ô, icon item (nếu có) và viền hover.
func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, BG_COLOR, true)
	draw_rect(rect, BORDER_HOVER if _hover else BORDER_COLOR, false, 1.0)
	if item == null or item.icon == null:
		var dot := Rect2(size * 0.5 - Vector2(2, 2), Vector2(4, 4))
		draw_rect(dot, EMPTY_DOT, true)
		return
	var icon_size := Vector2(8, 8) * ICON_SCALE
	draw_texture_rect(item.icon, Rect2((size - icon_size) * 0.5, icon_size), false)
