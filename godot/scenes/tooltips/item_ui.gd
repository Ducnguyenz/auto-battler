class_name ItemUI
extends Control
## 1 o item 8x8 trong tooltip unit (S02E14).
##
## Khoa hoc dung scene item_ui.tscn (TextureRect + AtlasTexture). Ban data-only
## giu dung y do: 1 Control 26x26, ve nen + vien + icon 8x8 phong 2x bang
## `_draw` — khong them node anh, khong tao AtlasTexture moi lan hover.
##
## `interactive = true`  -> hover icon = mo tooltip chi tiet (popup_2).
## `interactive = false` -> chi de xem, khong nhan chuot.
##
## Icon trong tooltip unit cung bat interactive: TooltipHandler.is_mouse_over_tooltip()
## giu popup unit mo khi chuot nam trong popup, nen hover vao icon khong lam
## popup nhap nhay; tooltip item duoc dat ben phai popup unit.

const SLOT_SIZE := 26.0
## 1 pixel icon = 2.2 pixel man hinh.
const ICON_SCALE := 2.2

const BG_COLOR := Color(0.10, 0.08, 0.06, 1.0)
const BORDER_COLOR := Color(0.32, 0.24, 0.14, 1.0)
const BORDER_HOVER := Color(1.0, 0.84, 0.32, 1.0)
const EMPTY_DOT := Color(0.22, 0.18, 0.14, 1.0)

## false = chi de xem (khong nhan chuot). Dat false khi icon nam trong 1 popup
## dang hover (tooltip unit), neu khong hover vao icon se lam popup do tu an.
var interactive := true

var item: Item : set = _set_item

var _hover := false


func _ready() -> void:
	custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP if interactive \
		else Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = Control.CURSOR_HELP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if interactive:
		mouse_entered.connect(_on_mouse_entered)
		mouse_exited.connect(_on_mouse_exited)


func _set_item(value: Item) -> void:
	item = value
	queue_redraw()


func _exit_tree() -> void:
	# Icon co the bi xoa khi popup doi sang unit khac (mouse_exited khong chay)
	# -> tat luon tooltip chi tiet neu chinh icon nay dang mo no.
	if not interactive:
		return
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler != null:
		handler.hide_hover_item(self)


func _on_mouse_entered() -> void:
	_hover = true
	queue_redraw()
	if item == null:
		return
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler != null:
		var target_pos := global_position + Vector2(size.x + 6.0, 0.0)
		if handler.popup != null and handler.popup.visible and handler.popup.get_global_rect().has_point(global_position):
			# Nam trong unit tooltip -> hien ngay ben phai unit tooltip tranh che khuat noi dung
			var p_rect: Rect2 = handler.popup.get_global_rect()
			var screen_w := get_viewport_rect().size.x
			if p_rect.end.x + 210.0 <= screen_w:
				target_pos = Vector2(p_rect.end.x + 4.0, global_position.y - 12.0)
			else:
				target_pos = Vector2(p_rect.position.x - 208.0, global_position.y - 12.0)
		handler.show_hover_item(item, target_pos, self)


func _on_mouse_exited() -> void:
	_hover = false
	queue_redraw()
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler != null:
		handler.hide_hover_item(self)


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
