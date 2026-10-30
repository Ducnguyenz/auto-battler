class_name ItemSlotView
extends Control
## 1 o trong tui do (8 o). Chi ve + bat chuot; logic keo/ghep nam o
## scenes/item_shop/item_shop_ui.gd.

const BG := Color(0.09, 0.07, 0.05, 0.92)
const BORDER := Color(0.38, 0.25, 0.14, 1.0)
const BORDER_HOVER := Color(0.98, 0.98, 0.51, 1.0)
const EMPTY_DOT := Color(0.28, 0.20, 0.13, 1.0)

var slot_index := -1
var stack: ItemInstance
var shop_ui: Node

var _hover := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func set_stack(new_stack: ItemInstance) -> void:
	stack = new_stack
	if stack != null and stack.item != null:
		tooltip_text = stack.item.get_tooltip()
	else:
		tooltip_text = ""
	queue_redraw()


func _on_mouse_entered() -> void:
	_hover = true
	queue_redraw()


func _on_mouse_exited() -> void:
	_hover = false
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse := event as InputEventMouseButton
	if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT \
			and stack != null and shop_ui != null:
		shop_ui.begin_drag_from_slot(slot_index)
		accept_event()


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
