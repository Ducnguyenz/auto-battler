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
##   - ngang (mac dinh): [icon] chu [gia]     -> nut dai; `mirror` dao thanh [gia] chu [icon]
##   - doc (`vertical = true`): icon tren, chu duoi, gia (subtext) duoi nua
##     -> o vuong nhu nut +XP cua bai giang.
##
## Dung:
##   var btn := PixelButton.new()
##   btn.size = Vector2(88, 56)
##   btn.text = "REROLL"
##   btn.subtext = "2"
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
## Lat guong hang ngang: gia ben trai, chu ben phai (shop ben trai).
@export var mirror := false:
	set(value):
		mirror = value
		if is_inside_tree():
			_layout()
## Dong phu (gia tien) — chi hien khi `vertical`.
@export var subtext := "" : set = _set_subtext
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

var _rect: ColorRect
var _mat: ShaderMaterial
var _icon: TextureRect
var _label: Label
var _sub: Label
var _hover := 0.0
var _hover_target := 0.0
var _press := 0.0
var _press_target := 0.0
var _holding := false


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


## O vuong: icon tren, chu duoi, gia duoi cung — canh giua ca nhom.
func _layout_vertical() -> void:
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var icon_size := Vector2.ZERO
	if icon != null:
		icon_size = icon.get_size() * icon_scale
	var gap := 3.0
	# Do cao that cua font (khong phai font_size) -> chu 32 van vua o vuong 48.
	var main_h := 0.0
	if text != "" and _label != null:
		main_h = _label.get_theme_font("font").get_height(font_size) + 2.0
	var sub_h := 0.0
	if subtext != "" and _sub != null:
		sub_h = _sub.get_theme_font("font").get_height(sub_font_size) + 2.0
	var total := icon_size.y + main_h + sub_h
	if icon_size.y > 0.0 and main_h + sub_h > 0.0:
		total += gap
	if sub_h > 0.0 and main_h > 0.0:
		total += gap

	var y := roundf((size.y - total) * 0.5)
	if _icon != null:
		_icon.visible = icon != null
		if icon != null:
			_icon.position = Vector2(roundf((size.x - icon_size.x) * 0.5), y)
			_icon.size = icon_size
			y += icon_size.y + gap

	var label_x := 2.0
	var label_w := size.x - 4.0
	_label.visible = text != ""
	_label.position = Vector2(label_x, y)
	_label.size = Vector2(label_w, main_h)
	if _sub != null:
		_sub.visible = subtext != ""
		if subtext != "":
			_sub.position = Vector2(label_x, y + main_h + gap)
			_sub.size = Vector2(label_w, sub_h)


## Nut dai: [icon] chu xep thanh 1 nhom canh giua.
func _layout_horizontal() -> void:
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var icon_w := 0.0
	if _icon != null and icon != null:
		icon_w = icon.get_size().x * icon_scale
	var text_w := 0.0
	if text != "":
		var font: Font = _label.get_theme_font("font")
		text_w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var sub_w := 0.0
	if _sub != null and subtext != "":
		var sub_font: Font = _sub.get_theme_font("font")
		sub_w = sub_font.get_string_size(subtext, HORIZONTAL_ALIGNMENT_LEFT, -1,
			sub_font_size).x
	var gap_icon := 6.0 if icon_w > 0.0 and text_w + sub_w > 0.0 else 0.0
	var gap_sub := 6.0 if text_w > 0.0 and sub_w > 0.0 else 0.0
	var start := roundf((size.x - (icon_w + gap_icon + text_w + gap_sub + sub_w)) * 0.5)

	if mirror:
		# [gia] [chu] [icon] — guong cua thu tu mac dinh.
		var cursor := start
		if _sub != null:
			_sub.visible = subtext != ""
			_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			if subtext != "":
				_sub.position = Vector2(cursor, 0.0)
				_sub.size = Vector2(sub_w + 2.0, size.y)
				cursor += sub_w + gap_sub
		if _label != null:
			_label.position = Vector2(cursor, 0.0)
			_label.size = Vector2(text_w + 2.0, size.y)
			cursor += text_w + gap_icon
		if _icon != null:
			_icon.visible = icon != null
			if icon != null:
				_icon.position = Vector2(cursor,
					roundf((size.y - icon.get_size().y * icon_scale) * 0.5))
				_icon.size = icon.get_size() * icon_scale
		return

	if _icon != null and icon != null:
		_icon.visible = true
		_icon.position = Vector2(start, roundf((size.y - icon.get_size().y * icon_scale) * 0.5))
		_icon.size = icon.get_size() * icon_scale
	elif _icon != null:
		_icon.visible = false

	if _label != null:
		_label.position = Vector2(start + icon_w + gap_icon, 0.0)
		_label.size = Vector2(text_w + 2.0, size.y)

	if _sub != null:
		_sub.visible = subtext != ""
		_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		if subtext != "":
			_sub.position = Vector2(start + icon_w + gap_icon + text_w + gap_sub, 0.0)
			_sub.size = Vector2(sub_w + 2.0, size.y)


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


func _set_disabled(value: bool) -> void:
	disabled = value
	if not is_inside_tree():
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE if value else Control.MOUSE_FILTER_STOP
	if value:
		_holding = false
		_press_target = 0.0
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
		_press_target = 1.0
		set_process(true)
		accept_event()
	elif _holding:
		_holding = false
		_press_target = 0.0
		set_process(true)
		if Rect2(Vector2.ZERO, size).has_point(event.position):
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
	_holding = false
	_press_target = 0.0
	set_process(true)


func _process(delta: float) -> void:
	_hover = move_toward(_hover, _hover_target, delta * 14.0)
	_press = move_toward(_press, _press_target, delta * 22.0)
	_mat.set_shader_parameter("hover", _hover)
	_mat.set_shader_parameter("press", _press)
	if is_equal_approx(_hover, _hover_target) and is_equal_approx(_press, _press_target):
		set_process(false)
