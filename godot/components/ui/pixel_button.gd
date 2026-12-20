class_name PixelButton
extends Control
## Nút bấm pixel-art: nền + viền + bevel vẽ bằng shader (pixel_frame.gdshader), icon + chữ là node con.
## Không dùng Button + theme vì Button cần StyleBox cho từng trạng thái; ở đây đổi màu/độ đậm chỉ là set_shader_parameter().
## Hai kiểu bố cục: ngang mặc định ([icon] chữ [giá][xu] -> nút dài) và dọc (`vertical = true`: icon trên, chữ dưới, dòng giá dưới cùng -> ô vuông như nút +XP).
## Giá tiền: `subtext` = số tiền + `sub_icon` = icon đồng vàng -> luôn hiện "số rồi đến icon" (ví dụ "2 [coin]").
## Dùng: đặt size/text/subtext/sub_icon/vertical/icon rồi nối signal `pressed`.

signal pressed
signal toggled(on: bool)

const SHADER := preload("res://shader/pixel_frame.gdshader")
const FONT := preload("res://assets/fonts/VT323-Regular.ttf")

## Một art px = một px màn hình (viền 1px, không bị dày).
const PIXEL := 1.0
const BORDER := 1.0
## Viền + chữ khi hover (viền vàng).
const HOVER := Color(0.98, 0.98, 0.51)

## Chữ chính trên nút.
@export var text := "" : set = _set_text
## Icon cạnh chữ (bố cục dọc: icon ở trên).
@export var icon: Texture2D : set = _set_icon
## Độ phóng icon (1 = một pixel icon bằng một pixel màn hình; 2 = gấp đôi).
@export var icon_scale := 2.0
## Cỡ chữ chính. Tự co xuống tối thiểu 16 nếu nút quá nhỏ.
@export var font_size := 16
## Màu chữ chính.
@export var text_color := Color(0.94, 0.96, 1.0)
## Xếp dọc: icon trên, `text` dưới, `subtext` (giá) dưới cùng.
@export var vertical := false
## Dòng phụ (giá tiền) — hiện ở cả hai kiểu bố cục, luôn sau chữ.
@export var subtext := "" : set = _set_subtext
## Icon đặt ngay sau số tiền (ví dụ đồng vàng). null = không icon.
@export var sub_icon: Texture2D : set = _set_sub_icon
## Độ phóng icon giá (0 = tự tính theo sub_font_size: 16 -> x1, 24/32 -> x2).
@export var sub_icon_scale := 0.0
## Cỡ chữ dòng phụ. Tự co như `font_size`.
@export var sub_font_size := 14
## Màu chữ dòng phụ.
@export var sub_color := Color(0.95, 0.73, 0.29)
## Màu viền (hover: viền vàng).
@export var accent := Color(0.72, 0.76, 0.82)
## Màu nền nút.
@export var base_color := Color(0.0, 0.0, 0.0, 0.72)
## Màu khi ở trạng thái bật (nút khoá shop / nút đang chọn).
@export var toggle_color := Color(0.95, 0.73, 0.29)
## Bật chế độ chuyển đổi khi bấm.
@export var toggle_mode := false
## Trạng thái đang bật của nút chuyển đổi.
@export var button_pressed := false : set = _set_button_pressed
## Vô hiệu hoá nút (không bấm được, hiển thị mờ).
@export var disabled := false : set = _set_disabled

@export_group("Hold to Repeat")
## Bật: giữ chuột trên nút -> sau `hold_delay` tự phát `pressed` liên tục.
## Dùng cho nút +XP để không phải bấm nhiều lần.
@export var hold_repeat := false
## Thời gian giữ trước khi bắt đầu lặp (giây).
@export_range(0.1, 5.0, 0.05, "suffix:s") var hold_delay := 1.0
## Khoảng cách giữa hai lần lặp (giây).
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


## Dựng node con, áp style và bố cục lần đầu.
func _ready() -> void:
	_build()
	_apply_style()
	_layout()
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	set_process(false)


## Khi đổi kích thước thì bố cục lại.
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


# ---------------------------------------------------------------------------
# Dựng node con (một lần)
# ---------------------------------------------------------------------------
## Tạo nền, icon và hai Label một lần duy nhất.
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
# Bố cục
# ---------------------------------------------------------------------------
## Chọn kiểu bố cục dọc/ngang rồi tính lại vị trí mọi phần tử.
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


## Kích thước icon giá (0 nếu không có giá / không có icon).
func _sub_icon_size(sub_fs: int) -> Vector2:
	if sub_icon == null or subtext == "":
		return Vector2.ZERO
	var k := sub_icon_scale
	if k <= 0.0:
		k = maxf(1.0, roundf(sub_fs / 14.0))
	return sub_icon.get_size() * k


## Bề rộng chuỗi ở cỡ chữ cho trước; 0 nếu rỗng.
func _text_w(label: Label, txt: String, fsize: int) -> float:
	if txt == "" or label == null:
		return 0.0
	var font: Font = label.get_theme_font("font")
	return font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x


## Áp cỡ chữ chính và dòng phụ đã tính vào hai Label.
func _apply_font_sizes(main_fs: int, sub_fs: int) -> void:
	_label.add_theme_font_size_override("font_size", main_fs)
	_sub.add_theme_font_size_override("font_size", sub_fs)


## Ô vuông: icon trên, chữ giữa, dòng giá [số][xu] dưới cùng — căn giữa cả nhóm.
## Quá cao/quá rộng thì tự giảm cỡ chữ (mỗi lần 8px, không xuống dưới 16).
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


## Nút dài: [icon] chữ [số][xu] xếp thành một nhóm căn giữa.
## Quá rộng thì tự giảm cỡ chữ (mỗi lần 8px, không xuống dưới 16) cho vừa nút.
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
# Trạng thái
# ---------------------------------------------------------------------------
## Cập nhật màu nền/viền theo trạng thái hover, bật, vô hiệu hoá.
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


## Đặt chữ chính rồi bố cục lại.
func _set_text(value: String) -> void:
	text = value
	if _label != null:
		_label.text = value
		_layout()


## Đặt icon chính rồi bố cục lại.
func _set_icon(value: Texture2D) -> void:
	icon = value
	if _icon != null:
		_icon.texture = value
		_layout()


## Đặt dòng phụ rồi bố cục lại.
func _set_subtext(value: String) -> void:
	subtext = value
	if _sub != null:
		_sub.text = value
		_layout()


## Đặt icon giá rồi bố cục lại.
func _set_sub_icon(value: Texture2D) -> void:
	sub_icon = value
	if _sub_icon != null:
		_sub_icon.texture = value
		_layout()


## Bật/tắt vô hiệu hoá rồi áp style/bố cục lại.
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


## Đặt trạng thái bật của nút chuyển đổi rồi áp style lại.
func _set_button_pressed(value: bool) -> void:
	button_pressed = value
	if is_inside_tree():
		_apply_style()


# ---------------------------------------------------------------------------
# Chuột
# ---------------------------------------------------------------------------
## Chuột: hover, bấm (kèm giữ để lặp) và nhả.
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


## Kích hoạt nút: ở chế độ chuyển đổi thì lật trạng thái bật.
func _activate() -> void:
	if toggle_mode:
		button_pressed = not button_pressed
		toggled.emit(button_pressed)
	pressed.emit()


## Bắt đầu hiệu ứng hover.
func _on_mouse_entered() -> void:
	_hover_target = 1.0
	set_process(true)


## Kết thúc hover và huỷ giữ chuột.
func _on_mouse_exited() -> void:
	_hover_target = 0.0
	_reset_hold()
	_press_target = 0.0
	set_process(true)


## Tiến hiệu ứng hover và xử lý giữ-lặp theo thời gian.
func _process(delta: float) -> void:
	_update_hold_repeat(delta)
	_hover = move_toward(_hover, _hover_target, delta * 14.0)
	_press = move_toward(_press, _press_target, delta * 22.0)
	_mat.set_shader_parameter("hover", _hover)
	_mat.set_shader_parameter("press", _press)
	if is_equal_approx(_hover, _hover_target) \
			and is_equal_approx(_press, _press_target) and not (_holding and hold_repeat):
		set_process(false)


## Đếm thời gian giữ. Chỉ nút bật `hold_repeat` mới tự phát lại `pressed`.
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


## Huỷ trạng thái đang giữ chuột.
func _reset_hold() -> void:
	_holding = false
	_hold_time = 0.0
	_repeat_time = 0.0
	_repeating = false
