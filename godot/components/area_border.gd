class_name AreaBorder
extends Node2D
## Ve 1 duong vien bao quanh TOAN BO 1 PlayArea (arena, bench...) de nguoi choi
## biet vung nao tha duoc. CHI hien trong luc keo unit — UnitMover bat/tat.
##
## Dung CHUNG shader voi vien o (shader/tile_highlight.gdshader, xem
## components/tile_highlighter.gd) nhung set tham so "nhat, tinh":
##   - fill_color alpha 0  -> chi vien, khong to nen
##   - wave_on    false    -> khong song / khong glow
##   - anim_speed 0        -> dung yen, khong nhap nhay
##   - shadow_color alpha 0 -> vien 1 net (khong hang toi cua style 2)
##
## Node phu ca hinh chu nhat cua PlayArea, va `cell_size` = CHINH kich thuoc do,
## nen shader coi CA KHU la "1 o" -> chi ve dung 1 vien duy nhat quanh khu.
##
## Khac vien o: vien o = 1 o dang tro, sang + co song; vien khu = ca khu, nhat + tinh.

const HIGHLIGHT_SHADER := preload("res://shader/tile_highlight.gdshader")

@export var enabled := false : set = _set_enabled
@export var play_area: PlayArea

@export_group("Look")
## Mau vien. Alpha that khi hien = alpha nay * do mo cua fade.
@export var line_color := Color(1.0, 1.0, 1.0, 0.35) : set = _set_line_color
## Hang toi ben trong cua style 2. Alpha 0 = vien 1 net cho gon.
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.0) : set = _set_shadow_color
@export_enum("Marching ants", "Corner brackets", "Two-tone solid", "Solid + dither")
var style := 2 : set = _set_style
## Do day vien, tinh theo "art pixel" (1-3).
@export_range(1.0, 3.0, 1.0) var line_width := 1.0 : set = _set_line_width
## Bo goc (art pixel). 0 = goc vuong kieu pixel-art.
@export_range(0.0, 4.0, 1.0) var corner_radius := 0.0 : set = _set_corner_radius
## Screen pixel cho 1 art pixel (giong vien o; dat N neu game render o scale xN).
@export_range(1.0, 8.0, 1.0) var pixel_size := 1.0 : set = _set_pixel_size

@export_group("Fade")
## Thoi gian mo dan khi bat / tan dan khi tat (giay). 0 = hien/tat ngay.
@export_range(0.0, 1.0, 0.01, "suffix:s") var fade_time := 0.12

var _visual: ColorRect
var _material: ShaderMaterial
var _fade := 0.0
var _fade_tween: Tween


func _ready() -> void:
	_visual = ColorRect.new()
	_visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_visual.visible = false
	_material = ShaderMaterial.new()
	_material.shader = HIGHLIGHT_SHADER
	_visual.material = _material
	add_child(_visual)
	_push_all_parameters()
	_update_size()
	# Scene co the da set enabled tu truoc khi _ready chay -> ap dung do mo ban dau.
	_apply_fade(1.0 if enabled else 0.0)


## Tinh lai vi tri / kich thuoc theo PlayArea. Goi khi vung doi kich thuoc LUC CHAY
## (vd SellPlace doi `zone_size` trong Inspector -> components/sell_place.gd).
func refresh() -> void:
	_update_size()


## Khop node voi ca hinh chu nhat cua PlayArea. Goi lai duoc neu doi kich thuoc.
func _update_size() -> void:
	if _visual == null or play_area == null:
		return
	var rect := play_area.get_area_rect()
	var px_scale := maxf(pixel_size, 1.0)
	var cells := Vector2(
		maxf(floorf(rect.size.x / px_scale), 2.0),
		maxf(floorf(rect.size.y / px_scale), 2.0))
	_visual.position = to_local(rect.position)
	_visual.size = cells * px_scale
	# cell_size = CHINH kich thuoc node -> shader ve 1 vien quanh ca khu.
	_material.set_shader_parameter("cell_size", cells * px_scale)


func _push_all_parameters() -> void:
	if _material == null:
		return
	_material.set_shader_parameter("fill_color", Color(0.0, 0.0, 0.0, 0.0))  # chi vien
	_material.set_shader_parameter("pixel_size", pixel_size)
	_material.set_shader_parameter("pad", 0.0)
	_material.set_shader_parameter("style", style)
	_material.set_shader_parameter("line_width", line_width)
	_material.set_shader_parameter("corner_radius", corner_radius)
	_material.set_shader_parameter("wave_on", false)                        # khong glow
	_material.set_shader_parameter("anim_speed", 0.0)                       # dung yen
	_push_colors()


## Day mau vien, co nhan voi do mo hien tai (fade).
func _push_colors() -> void:
	if _material == null:
		return
	var lc := line_color
	lc.a *= _fade
	var sc := shadow_color
	sc.a *= _fade
	_material.set_shader_parameter("line_color", lc)
	_material.set_shader_parameter("shadow_color", sc)


func _apply_fade(value: float) -> void:
	_fade = value
	if _visual:
		_visual.visible = value > 0.001
	_push_colors()


func _set_enabled(value: bool) -> void:
	enabled = value
	if _visual == null:
		return  # chua _ready: _ready se ap dung lai do mo ban dau
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
	var target := 1.0 if value else 0.0
	if value:
		_visual.visible = true
	if fade_time <= 0.0:
		_apply_fade(target)
		return
	_fade_tween = create_tween()
	_fade_tween.tween_method(_apply_fade, _fade, target, fade_time)


func _push(param_name: String, value) -> void:
	if _material:
		_material.set_shader_parameter(param_name, value)


# --- Setters: cho phep tune live qua Remote Inspector ---
func _set_line_color(value: Color) -> void: line_color = value; _push_colors()
func _set_shadow_color(value: Color) -> void: shadow_color = value; _push_colors()
func _set_style(value: int) -> void: style = value; _push("style", value)
func _set_line_width(value: float) -> void: line_width = value; _push("line_width", value)
func _set_corner_radius(value: float) -> void: corner_radius = value; _push("corner_radius", value)
func _set_pixel_size(value: float) -> void: pixel_size = value; _push("pixel_size", value); _update_size()
