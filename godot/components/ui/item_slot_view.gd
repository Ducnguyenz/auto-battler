class_name ItemSlotView
extends Control
## Một ô trong túi đồ (8 ô). Chỉ vẽ + bắt chuột; logic kéo/ghép nằm ở ItemShopUI.

const BG := Color(0.08, 0.10, 0.13, 0.95)
const BORDER := Color(0.22, 0.26, 0.34, 1.0)
const BORDER_HOVER := Color(1.0, 0.84, 0.32, 1.0)
const EMPTY_DOT := Color(0.24, 0.28, 0.36, 1.0)

var slot_index := -1
var stack: ItemInstance
var shop_ui: Node

var _hover := false


## Nhận chuột và đặt con trỏ tay cho ô.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


## Đặt chồng item của ô rồi vẽ lại.
func set_stack(new_stack: ItemInstance) -> void:
	stack = new_stack
	# Tooltip là GamePopup trong TooltipHandler, không dùng tooltip_text native (chữ nhỏ, không cùng bộ pixel với UI).
	tooltip_text = ""
	queue_redraw()


## Hover vào: nổi ô và vẽ lại.
func _on_mouse_entered() -> void:
	_hover = true
	queue_redraw()
	_show_tooltip()


## Rời hover: tắt nổi và vẽ lại.
func _on_mouse_exited() -> void:
	_hover = false
	queue_redraw()
	_hide_tooltip()


## Hiện tooltip chi tiết của item trong ô.
func _show_tooltip() -> void:
	if stack == null or stack.item == null:
		return
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler != null:
		handler.show_hover_item(stack.item,
			get_global_rect().end + Vector2(6.0, -8.0), self)


## Ẩn tooltip chi tiết.
func _hide_tooltip() -> void:
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler != null:
		handler.hide_hover_item(self)


## Chuột trái: bắt đầu kéo item; chuột phải: báo để tháo item.
func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse := event as InputEventMouseButton
	if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT \
			and stack != null and shop_ui != null:
		shop_ui.begin_drag_from_slot(slot_index)
		accept_event()


## Vẽ nền ô, icon item (nếu có) và trạng thái hover/kéo.
func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, BG, true)
	draw_rect(rect, BORDER_HOVER if _hover else BORDER, false, 1.0)
	if stack == null or stack.item == null:
		var dot := Rect2(size * 0.5 - Vector2(2, 2), Vector2(4, 4))
		draw_rect(dot, EMPTY_DOT, true)
		return
	if stack.item.icon != null:
		var icon_size := minf(size.x, size.y) - 10.0
		var icon_pos := (size - Vector2.ONE * icon_size) * 0.5
		draw_texture_rect(stack.item.icon,
			Rect2(icon_pos, Vector2.ONE * icon_size), false)
