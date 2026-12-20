class_name GamePopup
extends PanelContainer
## Một cửa sổ tooltip — không phải node riêng cho từng unit.
## Dùng lại cho cả 3 loại: popup (tooltip unit: tên/tier/HP/mana/item đang mặc), popup_2 (tooltip chi tiết item/trait), notice (thông báo ngắn show_timed_popup).
## PanelContainer + StyleBoxFlat cùng chất liệu với TraitUI (nền tối, viền 1px màu đồng, font VT323) -> nhìn cùng một bộ UI, không tự vẽ khung mới.
## Vị trí luôn được canh lại trong màn hình (`_get_position`) nên tooltip mở ở mép phải/mép dưới không bị cắt mất chữ.
## Mỗi lần show chỉ giữ đúng 1 content; content cũ bị gỡ ngay (không đợi queue_free) để tránh chồng nhiều tooltip khi hover nhanh.

const FONT := preload("res://assets/fonts/VT323-Regular.ttf")

const BG_COLOR := Color(0.04, 0.05, 0.07, 0.97)
const BORDER_COLOR := Color(0.38, 0.30, 0.16, 1.0)
const MARGIN := 7

var content_container: MarginContainer

## Tăng mỗi lần show/hide; coroutine show cũ thấy số khác -> tự bỏ.
var _request := 0


## Dựng style/thân chứa và ẩn popup.
func _ready() -> void:
	_build_style()
	_build_content()
	hide_popup()


## Đặt theme mặc định (font VT323) và style nền/viền cho cả cây con.
func _build_style() -> void:
	# Font mặc định cho cả cây con: Label/RichTextLabel không phải đặt lại.
	var ui_theme := Theme.new()
	ui_theme.default_font = FONT
	ui_theme.default_font_size = 20
	theme = ui_theme

	var box := StyleBoxFlat.new()
	box.bg_color = BG_COLOR
	box.border_color = BORDER_COLOR
	box.set_border_width_all(1)
	box.set_content_margin_all(0)
	add_theme_stylebox_override("panel", box)


## Tạo vùng chứa nội dung với lề trong cố định.
func _build_content() -> void:
	content_container = get_node_or_null("ContentContainer") as MarginContainer
	if content_container == null:
		content_container = MarginContainer.new()
		content_container.name = "ContentContainer"
		add_child(content_container)
	content_container.add_theme_constant_override("margin_left", MARGIN)
	content_container.add_theme_constant_override("margin_top", MARGIN - 2)
	content_container.add_theme_constant_override("margin_right", MARGIN)
	content_container.add_theme_constant_override("margin_bottom", MARGIN - 2)


## Bấm ra ngoài popup hoặc phím huỷ thì đóng popup.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var mouse := event as InputEventMouseButton
		# Nếu click bên trong popup thì để content bên trong tự xử lý (nút close, item…)
		if get_global_rect().has_point(mouse.global_position):
			return
		hide_popup()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("cancel_drag"):
		hide_popup()


## Hiện `content` tại `pos` (toạ độ màn hình). `block_mouse` = true khi content cần bấm được (ví dụ icon item trong tooltip unit); tooltip hover để false để không làm mất hover của unit bên dưới.
func show_popup(content: Control, pos: Vector2, block_mouse := false) -> void:
	if content == null:
		return
	_request += 1
	var request := _request
	_clear()
	content_container.add_child(content)
	mouse_filter = Control.MOUSE_FILTER_STOP if block_mouse \
		else Control.MOUSE_FILTER_IGNORE
	show()
	# Đợi một frame để PanelContainer tính xong min size trước khi canh vị trí.
	await get_tree().process_frame
	if request != _request or not visible:
		return
	reset_size()
	global_position = _get_position(pos)


## Ẩn popup và gỡ content bên trong.
func hide_popup() -> void:
	_request += 1
	_clear()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


## Đặt popup giữa màn hình (dùng cho thông báo).
func center() -> void:
	var screen_size := get_tree().root.get_visible_rect().size
	global_position = (screen_size - size) * 0.5


## Kẹp vị trí popup trong màn hình để không bị cắt chữ.
func _get_position(pos: Vector2) -> Vector2:
	var screen_size := get_tree().root.get_visible_rect().size
	var max_pos := screen_size - size
	return Vector2(
		clampf(pos.x, 0.0, maxf(max_pos.x, 0.0)),
		clampf(pos.y, 0.0, maxf(max_pos.y, 0.0)))


## Gỡ toàn bộ content con ngay lập tức.
func _clear() -> void:
	for node: Node in content_container.get_children():
		content_container.remove_child(node)
		node.queue_free()
