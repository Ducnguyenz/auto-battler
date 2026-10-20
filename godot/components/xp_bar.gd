class_name XpBar
extends Control
## XP TRACKER kieu ep8: nen phang + thanh do day 8 px o tren
## + "xp/can" ben trai, "lvl: N" ben phai. `mirror` doi hai ben va day tu phai.
##
## Dung:
##   xp_bar.set_value(player_stats.xp, player_stats.get_xp_requirement())
##   xp_bar.set_level(player_stats.level)
## maximum <= 0 (hoac da cap cao nhat) -> hien "MAX" + day kin + mau vang.

const SHADER := preload("res://shader/pixel_frame.gdshader")
const FONT := preload("res://assets/fonts/m5x7.ttf")

const FONT_SIZE := 32
## Chieu cao thanh do day (px man hinh) — phan con lai danh cho chu.
const BAR_H := 8.0
const INSET := 2.0
const TEXT_COLOR := Color(0.94, 0.96, 1.0)
const LEVEL_COLOR := Color(0.98, 0.98, 0.51)
## Nen chip mo (de doc tren co).
const CHIP_BG := Color(0.0, 0.0, 0.0, 0.58)

@export var fill_color := Color(0.337, 0.635, 0.882)
@export var max_color := Color(0.95, 0.73, 0.29)
## Lat guong: lvl ben trai, xp ben phai, thanh day tu phai sang trai.
@export var mirror := false:
	set(value):
		mirror = value
		if is_inside_tree():
			_layout()

var value := 0
var maximum := 0
var level := 0

var _mat: ShaderMaterial
var _bar_mat: ShaderMaterial
var _rect: ColorRect
var _bar: ColorRect
var _left: Label
var _right: Label


func _ready() -> void:
	_build()
	_layout()
	_apply()
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


func _build() -> void:
	if _mat != null:
		return

	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("border", 1.0)
	_mat.set_shader_parameter("bg_color", CHIP_BG)
	_mat.set_shader_parameter("border_color", Color(0.16, 0.20, 0.26, 0.95))

	var rect := ColorRect.new()
	rect.name = "Rect"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = _mat
	add_child(rect)
	_rect = rect

	# Thanh do day: 1 px = 1 px man hinh cho net.
	_bar_mat = ShaderMaterial.new()
	_bar_mat.shader = SHADER
	_bar_mat.set_shader_parameter("pixel", 1.0)
	_bar_mat.set_shader_parameter("border", 1.0)
	_bar_mat.set_shader_parameter("bg_color", Color(0.02, 0.03, 0.05, 0.96))
	_bar_mat.set_shader_parameter("border_color", Color(0.10, 0.14, 0.20))

	_bar = ColorRect.new()
	_bar.name = "Bar"
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.material = _bar_mat
	add_child(_bar)

	_left = _label("Text", HORIZONTAL_ALIGNMENT_LEFT, TEXT_COLOR)
	_right = _label("Level", HORIZONTAL_ALIGNMENT_RIGHT, LEVEL_COLOR)


func _label(node_name: String, align: int, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("shadow_outline_size", 0)
	add_child(label)
	return label


func _layout() -> void:
	if _mat == null or size.x < 16.0 or size.y < 16.0:
		return
	_rect.position = Vector2.ZERO
	_rect.size = size
	_mat.set_shader_parameter("frame_px", size)
	_mat.set_shader_parameter("pixel", 1.0)

	_bar.position = Vector2(INSET, INSET)
	_bar.size = Vector2(size.x - INSET * 2.0, BAR_H)
	_bar_mat.set_shader_parameter("frame_px", _bar.size)
	_bar_mat.set_shader_parameter("fill_from_right", 1.0 if mirror else 0.0)

	var text_y := INSET + BAR_H + 1.0
	var text_w := size.x - INSET * 2.0
	if mirror:
		# lvl ben trai, xp ben phai (guong cua bo cuc mac dinh).
		_right.position = Vector2(INSET + 1.0, text_y)
		_right.size = Vector2(text_w * 0.45 - 1.0, size.y - text_y)
		_right.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_left.position = Vector2(INSET + 1.0 + text_w * 0.45, text_y)
		_left.size = Vector2(text_w * 0.55, size.y - text_y)
		_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	else:
		_left.position = Vector2(INSET + 1.0, text_y)
		_left.size = Vector2(text_w * 0.55, size.y - text_y)
		_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_right.position = Vector2(INSET + 1.0 + text_w * 0.55, text_y)
		_right.size = Vector2(text_w * 0.45 - 1.0, size.y - text_y)
		_right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


## `need` <= 0 = da cap cao nhat (hien "MAX").
func set_value(new_value: int, need: int) -> void:
	value = new_value
	maximum = need
	_apply()


func set_level(new_level: int) -> void:
	level = new_level
	if _right != null:
		_right.text = "lvl: %d" % level


func _apply() -> void:
	if _bar_mat == null:
		return
	var at_max := maximum <= 0
	var ratio := 1.0
	if not at_max:
		ratio = clampf(float(value) / float(maximum), 0.0, 1.0)
	_bar_mat.set_shader_parameter("fill", ratio)
	_bar_mat.set_shader_parameter("fill_color", max_color if at_max else fill_color)
	_left.text = "MAX" if at_max else "%d/%d" % [value, maximum]
