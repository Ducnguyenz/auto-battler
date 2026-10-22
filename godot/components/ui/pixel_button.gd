class_name PixelButton
extends Control
## Nut bam pixel-art: NEN + VIEN + BEVEL ve bang shader (shader/pixel_frame.gdshader),
## icon + chu la node con.
##
## Vi sao khong dung Button + theme:
##   - Button phai co StyleBox cho tung trang thai (normal/hover/pressed/disabled) ->
##     ít nhat 1 file .tres hoac 4 sub_resource moi nut, doi mau la phai sua StyleBox.
##   - O day doi mau / do dam chi la set_shader_parameter().
## So node: Control + ColorRect + TextureRect (icon) + 2 Label = 5 (khong co StyleBox).
##
## 2 kieu bo cuc:
##   - ngang (mac dinh): [icon] chu [gia][xu]   -> nut dai
##   - doc (`vertical = true`): icon tren, chu duoi, dong gia [gia][xu] duoi nua
##     -> o vuong nhu nut +XP cua bai giang.
##
## GIA TIEN: dat `subtext` = so tien + `sub_icon` = icon dong vang -> luon hien
## "so roi den icon" (vd "2 [coin]"). Khong con `mirror`: nut KHONG bao gio bi dao
## noi dung, shop ben trai chi doi VI TRI nut.
##
## Dung:
##   var btn := PixelButton.new()
##   btn.size = Vector2(88, 56)
##   btn.text = "REROLL"
##   btn.subtext = "2"
##   btn.sub_icon = preload("res://.../coin.png")
##   btn.vertical = true
##   btn.icon = preload("res://.../dice_d6.png")
##   btn.pressed.connect(_on_reroll)
##   add_child(btn)

signal pressed
signal toggled(on: bool)

const SHADER := preload("res://shader/pixel_frame.gdshader")
const FONT := preload("res://assets/fonts/m5x7.ttf")

## 1 art px = 1 px man hinh (ep8: vien 1 px, khong bi day).
const PIXEL := 1.0
const BORDER := 1.0
## Vien + chu khi hover (ep8: vien vang).
const HOVER := Color(0.98, 0.98, 0.51)

@export var text := "" : set = _set_text
@export var icon: Texture2D : set = _set_icon
## Do phong icon (1 = 1 px icon = 1 px man hinh; 2 = 1 px icon = 2 px man hinh).
@export var icon_scale := 2.0
@export var font_size := 16
@export var text_color := Color(0.94, 0.96, 1.0)
## Xep doc: icon tren, `text` duoi, `subtext` (gia) duoi cung.
@export var vertical := false
## Dong phu (gia tien) — hien o ca 2 kieu bo cuc, luon sau chu.
@export var subtext := "" : set = _set_subtext
## Icon dat NGAY SAU so tien (vd dong vang). null = khong icon.
@export var sub_icon: Texture2D : set = _set_sub_icon
## Phong icon gia (0 = tu tinh theo sub_font_size: 16 -> x1, 24/32 -> x2).
@export var sub_icon_scale := 0.0
@export var sub_font_size := 14
@export var sub_color := Color(0.95, 0.73, 0.29)
## Mau vien (ep8: xam nhat, hover vang).
@export var accent := Color(0.72, 0.76, 0.82)
@export var base_color := Color(0.0, 0.0, 0.0, 0.72)
## Mau khi o trang thai BAT (nut khoa shop / nut dang chon).
@export var toggle_color := Color(0.95, 0.73, 0.29)
@export var toggle_mode := false
@export var button_pressed := false : set = _set_button_pressed
@export var disabled := false : set = _set_disabled

@export_group("Giu de lap")
## Bat: giu chuot tren nut -> sau `hold_delay` tu phat `pressed` lien tuc.
## Dung cho nut +XP de khong phai bam nhieu lan.
@export var hold_repeat := false
## Thoi gian giu truoc khi bat dau lap (giay).
@export_range(0.1, 5.0, 0.05, "suffix:s") var hold_delay := 1.0
## Khoang cach giua 2 lan lap (giay).
@export_range(0.05, 2.0, 0.01, "suffix:s") var hold_repeat_interval := 0.15

var _rect: ColorRect
var _mat: ShaderMaterial
var _icon: TextureRect
var _label: Label
var _sub: Label
var _sub_icon: TextureRect
var _hover := 0.0
var _hover_target := 0.0
var _press := 0.0
var _press_target := 0.0
var _holding := false
var _hold_time := 0.0
var _repeat_time := 0.0
var _repeating := false


func _ready() -> void:
	_build()
	_apply_style()
	_layout()
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


# ---------------------------------------------------------------------------
# Dung node con (1 lan)
# ---------------------------------------------------------------------------
func _build() -> void:
	if _rect != null:
		return
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER

	_rect = ColorRect.new()
	_rect.name = "Rect"
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	add_child(_rect)

	_icon = TextureRect.new()
	_icon.name = "Icon"
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_SCALE
	_icon.texture = icon
	_icon.visible = false
	add_child(_icon)

	_label = Label.new()
	_label.name = "Text"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.text = text
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label.clip_text = true
	_label.add_theme_font_override("font", FONT)
	_label.add_theme_font_size_override("font_size", font_size)
	_label.add_theme_color_override("font_color", text_color)
	_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	_label.add_theme_constant_override("shadow_outline_size", 0)
	add_child(_label)

	_sub = Label.new()
	_sub.name = "Sub"
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub.text = subtext
	_sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.clip_text = true
	_sub.add_theme_font_override("font", FONT)
	_sub.add_theme_font_size_override("font_size", sub_font_size)
	_sub.add_theme_color_override("font_color", sub_color)
	_sub.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	_sub.add_theme_constant_override("shadow_offset_x", 1)
	_sub.add_theme_constant_override("shadow_offset_y", 2)
	_sub.add_theme_constant_override("shadow_outline_size", 0)
	add_child(_sub)

	_sub_icon = TextureRect.new()
	_sub_icon.name = "SubIcon"
	_sub_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sub_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sub_icon.stretch_mode = TextureRect.STRETCH_SCALE
	_sub_icon.texture = sub_icon
	_sub_icon.visible = false
	add_child(_sub_icon)


# ---------------------------------------------------------------------------
# Bo cuc
# ---------------------------------------------------------------------------
func _layout() -> void:
	if _rect == null or size.x < 8.0 or size.y < 8.0:
		return
	_rect.position = Vector2.ZERO
	_rect.size = size
	_mat.set_shader_parameter("frame_px", size)
	_mat.set_shader_parameter("pixel", PIXEL)
	_mat.set_shader_parameter("border", BORDER)

	if vertical:
		_layout_vertical()
	else:
		_layout_horizontal()


## Kich thuoc icon gia (0 neu khong co gia / khong co icon).
func _sub_icon_size(sub_fs: int) -> Vector2:
	if sub_icon == null or subtext == "":
		return Vector2.ZERO
	var k := sub_icon_scale
	if k <= 0.0:
		k = maxf(1.0, roundf(sub_fs / 14.0))
	return sub_icon.get_size() * k


func _text_w(label: Label, txt: String, fsize: int) -> float:
	if txt == "" or label == null:
		return 0.0
	var font: Font = label.get_theme_font("font")
	return font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x


func _apply_font_sizes(main_fs: int, sub_fs: int) -> void:
	_label.add_theme_font_size_override("font_size", main_fs)
	_sub.add_theme_font_size_override("font_size", sub_fs)


## O vuong: icon tren, chu giua, dong gia [so][xu] duoi cung — canh giua ca nhom.
## Qua cao / qua rong thi tu giam co chu (moi lan 8 px, khong xuong duoi 16).
func _layout_vertical() -> void:
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var icon_size := Vector2.ZERO
	if icon != null:
		icon_size = icon.get_size() * icon_scale
	var gap := 3.0

	var fs := font_size
	var ss := sub_font_size
	var main_h := 0.0
	var sub_h := 0.0
	var sub_w := 0.0
	var coin := Vector2.ZERO
	var total := 0.0
	for _i in 3:
		main_h = 0.0
		if text != "":
			main_h = _label.get_theme_font("font").get_height(fs) + 2.0
		coin = _sub_icon_size(ss)
		sub_h = 0.0
		sub_w = 0.0
		if subtext != "":
			sub_h = maxf(_sub.get_theme_font("font").get_height(ss) + 2.0, coin.y)
			sub_w = _text_w(_sub, subtext, ss)
		total = icon_size.y + main_h + sub_h
		if icon_size.y > 0.0 and main_h + sub_h > 0.0:
			total += gap
		if sub_h > 0.0 and main_h > 0.0:
			total += gap
		var row_w := sub_w + (4.0 + coin.x if coin.x > 0.0 else 0.0)
		var fits := total <= size.y - 4.0 and row_w <= size.x - 4.0 \
			and _text_w(_label, text, fs) <= size.x - 4.0
		if fits or (fs <= 16 and ss <= 16):
			break
		fs = maxi(16, fs - 8)
		ss = maxi(16, ss - 8)
	_apply_font_sizes(fs, ss)

	var y := roundf((size.y - total) * 0.5)
	_icon.visible = icon != null
	if icon != null:
		_icon.position = Vector2(roundf((size.x - icon_size.x) * 0.5), y)
		_icon.size = icon_size
		y += icon_size.y + gap

	_label.visible = text != ""
	_label.position = Vector2(2.0, y)
	_label.size = Vector2(size.x - 4.0, main_h)

	var row_y := y + main_h + (gap if main_h > 0.0 else 0.0)
	_sub.visible = subtext != ""
	_sub_icon.visible = coin.x > 0.0
	if subtext != "":
		var gap_coin := 4.0 if coin.x > 0.0 else 0.0
		var x0 := roundf((size.x - (sub_w + gap_coin + coin.x)) * 0.5)
		_sub.position = Vector2(x0, row_y)
		_sub.size = Vector2(sub_w + 2.0, sub_h)
		if coin.x > 0.0:
			_sub_icon.texture = sub_icon
			_sub_icon.position = Vector2(x0 + sub_w + gap_coin,
				row_y + roundf((sub_h - coin.y) * 0.5))
			_sub_icon.size = coin


## Nut dai: [icon] chu [so][xu] xep thanh 1 nhom canh giua.
## Qua rong thi tu giam co chu (moi lan 8 px, khong xuong duoi 16) cho vua nut.
func _layout_horizontal() -> void:
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var icon_w := 0.0
	if icon != null:
		icon_w = icon.get_size().x * icon_scale

	var fs := font_size
	var ss := sub_font_size
	var text_w := 0.0
	var sub_w := 0.0
	var coin := Vector2.ZERO
	var total := 0.0
	for _i in 3:
		text_w = _text_w(_label, text, fs)
		sub_w = _text_w(_sub, subtext, ss)
		coin = _sub_icon_size(ss)
		total = icon_w + text_w + sub_w + coin.x
		total += 6.0 if icon_w > 0.0 and text_w + sub_w > 0.0 else 0.0
		total += 8.0 if text_w > 0.0 and sub_w > 0.0 else 0.0
		total += 4.0 if coin.x > 0.0 else 0.0
		if total <= size.x - 8.0 or fs <= 16:
			break
		fs = maxi(16, fs - 8)
		if ss > 16:
			ss -= 8
	_apply_font_sizes(fs, ss)

	var gap_icon := 6.0 if icon_w > 0.0 and text_w + sub_w > 0.0 else 0.0
	var gap_sub := 8.0 if text_w > 0.0 and sub_w > 0.0 else 0.0
	var gap_coin := 4.0 if coin.x > 0.0 else 0.0
	var x := roundf((size.x - total) * 0.5)

	_icon.visible = icon != null
	if icon != null:
		_icon.position = Vector2(x, roundf((size.y - icon.get_size().y * icon_scale) * 0.5))
		_icon.size = icon.get_size() * icon_scale
	x += icon_w + gap_icon

	_label.visible = text != ""
	_label.position = Vector2(x, 0.0)
	_label.size = Vector2(text_w + 2.0, size.y)
	x += text_w + gap_sub

	_sub.visible = subtext != ""
	_sub_icon.visible = coin.x > 0.0
	if subtext != "":
		_sub.position = Vector2(x, 0.0)
		_sub.size = Vector2(sub_w + 2.0, size.y)
		x += sub_w + gap_coin
		if coin.x > 0.0:
			_sub_icon.texture = sub_icon
			_sub_icon.position = Vector2(x, roundf((size.y - coin.y) * 0.5))
			_sub_icon.size = coin


# ---------------------------------------------------------------------------
# Trang thai
# ---------------------------------------------------------------------------
func _apply_style() -> void:
	if _mat == null:
		return
	var bg := base_color
	var bd := accent
	if button_pressed:
		bg = toggle_color.darkened(0.78)
		bd = toggle_color
	_mat.set_shader_parameter("bg_color", bg)
	_mat.set_shader_parameter("border_color", bd)
	_mat.set_shader_parameter("hover_color", HOVER)
	_mat.set_shader_parameter("disabled", 1.0 if disabled else 0.0)

	var alpha := 0.45 if disabled else 1.0
	if _icon != null:
		_icon.modulate.a = alpha
	if _label != null:
		_label.modulate.a = alpha
	if _sub != null:
		_sub.modulate.a = alpha
	if _sub_icon != null:
		_sub_icon.modulate.a = alpha


func _set_text(value: String) -> void:
	text = value
	if _label != null:
		_label.text = value
		_layout()


func _set_icon(value: Texture2D) -> void:
	icon = value
	if _icon != null:
		_icon.texture = value
		_layout()


func _set_subtext(value: String) -> void:
	subtext = value
	if _sub != null:
		_sub.text = value
		_layout()


func _set_sub_icon(value: Texture2D) -> void:
	sub_icon = value
	if _sub_icon != null:
		_sub_icon.texture = value
		_layout()


func _set_disabled(value: bool) -> void:
	disabled = value
	if not is_inside_tree():
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE if value else Control.MOUSE_FILTER_STOP
	if value:
		_reset_hold()
		_hover_target = 0.0
		set_process(true)
	_apply_style()


func _set_button_pressed(value: bool) -> void:
	button_pressed = value
	if is_inside_tree():
		_apply_style()


# ---------------------------------------------------------------------------
# Chuot
# ---------------------------------------------------------------------------
func _gui_input(event: InputEvent) -> void:
	if disabled:
		return
	if not (event is InputEventMouseButton):
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_holding = true
		_hold_time = 0.0
		_repeat_time = 0.0
		_repeating = false
		_press_target = 1.0
		set_process(true)
		accept_event()
	elif _holding:
		var was_repeating := _repeating
		_reset_hold()
		_press_target = 0.0
		set_process(true)
		if not was_repeating and Rect2(Vector2.ZERO, size).has_point(event.position):
			_activate()
		accept_event()


func _activate() -> void:
	if toggle_mode:
		button_pressed = not button_pressed
		toggled.emit(button_pressed)
	pressed.emit()


func _on_mouse_entered() -> void:
	_hover_target = 1.0
	set_process(true)


func _on_mouse_exited() -> void:
	_hover_target = 0.0
	_reset_hold()
	_press_target = 0.0
	set_process(true)


func _process(delta: float) -> void:
	_update_hold_repeat(delta)
	_hover = move_toward(_hover, _hover_target, delta * 14.0)
	_press = move_toward(_press, _press_target, delta * 22.0)
	_mat.set_shader_parameter("hover", _hover)
	_mat.set_shader_parameter("press", _press)
	if is_equal_approx(_hover, _hover_target) \
			and is_equal_approx(_press, _press_target) and not (_holding and hold_repeat):
		set_process(false)


## Dem thoi gian giu. Chi nut bat `hold_repeat` moi tu phat lai `pressed`.
func _update_hold_repeat(delta: float) -> void:
	if not _holding or not hold_repeat:
		return
	if not _repeating:
		_hold_time += delta
		if _hold_time < hold_delay:
			return
		_repeating = true
		_repeat_time = 0.0
		_activate()
		return
	_repeat_time += delta
	if _repeat_time < hold_repeat_interval:
		return
	_repeat_time -= hold_repeat_interval
	_activate()


func _reset_hold() -> void:
	_holding = false
	_hold_time = 0.0
	_repeat_time = 0.0
	_repeating = false
