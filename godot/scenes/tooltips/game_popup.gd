class_name GamePopup
extends PanelContainer
## 1 cua so tooltip (S02E14) — KHONG phai node rieng cho tung unit.
##
## Dung lai cho ca 3 loai tooltip:
##   - popup   : tooltip unit (ten / tier / HP / mana / item dang mac)
##   - popup_2 : tooltip chi tiet (item, trait)
##   - notice  : thong bao ngan (show_timed_popup)
##
## Vi sao PanelContainer + StyleBoxFlat: cung chat lieu voi TraitUI (nen toi,
## vien 1 px mau dong, font m5x7) -> nhin cung 1 bo UI, khong tu ve khung moi.
##
## Vi tri luon duoc canh lai trong man hinh (`_get_position`): tooltip mo o mep
## phai / mep duoi khong bi cat mat chu.
##
## Moi lan show chi giu DUNG 1 content; content cu bi go ngay (khong doi
## queue_free) de khong bi chong nhieu tooltip khi hover nhanh.

const FONT := preload("res://assets/fonts/m5x7.ttf")

const BG_COLOR := Color(0.04, 0.05, 0.07, 0.97)
const BORDER_COLOR := Color(0.38, 0.30, 0.16, 1.0)
const MARGIN := 7

var content_container: MarginContainer

## Tang moi lan show/hide; coroutine show cu thay so khac -> tu bo.
var _request := 0


func _ready() -> void:
	_build_style()
	_build_content()
	hide_popup()


func _build_style() -> void:
	# Font mac dinh cho ca cay con: Label / RichTextLabel khong phai set lai.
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


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var mouse := event as InputEventMouseButton
		# Neu click ben trong popup thi de content ben trong tu xu ly (nut close, item...)
		if get_global_rect().has_point(mouse.global_position):
			return
		hide_popup()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("cancel_drag"):
		hide_popup()


## Hien `content` tai `pos` (toa do man hinh). `block_mouse` = true khi content
## can bam duoc (vd icon item trong tooltip unit); tooltip hover de false de
## khong lam mat hover cua unit ben duoi.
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
	# Doi 1 frame de PanelContainer tinh xong min size truoc khi canh vi tri.
	await get_tree().process_frame
	if request != _request or not visible:
		return
	reset_size()
	global_position = _get_position(pos)


func hide_popup() -> void:
	_request += 1
	_clear()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


## Dat popup giua man hinh (dung cho thong bao).
func center() -> void:
	var screen_size := get_tree().root.get_visible_rect().size
	global_position = (screen_size - size) * 0.5


func _get_position(pos: Vector2) -> Vector2:
	var screen_size := get_tree().root.get_visible_rect().size
	var max_pos := screen_size - size
	return Vector2(
		clampf(pos.x, 0.0, maxf(max_pos.x, 0.0)),
		clampf(pos.y, 0.0, maxf(max_pos.y, 0.0)))


func _clear() -> void:
	for node: Node in content_container.get_children():
		content_container.remove_child(node)
		node.queue_free()
