class_name AreaBorder
extends Node2D
## Vẽ một đường viền bao quanh toàn bộ một PlayArea để người chơi biết vùng nào thả được — chỉ hiện lúc đang kéo unit, UnitMover bật/tắt.
## Dùng chung shader với viền ô nhưng đặt thông số "nhạt, tĩnh": fill alpha 0 (chỉ viền, không tô nền), wave_on false, anim_speed 0, shadow alpha 0.
## Node phủ cả hình chữ nhật của PlayArea và `cell_size` = chính kích thước đó, nên shader coi cả khu là "một ô" và chỉ vẽ đúng một viền quanh khu.

const HIGHLIGHT_SHADER := preload("res://shader/tile_highlight.gdshader")

## Bật/tắt vẽ viền khu vực.
@export var enabled := false : set = _set_enabled
## Vùng lưới cần vẽ viền.
@export var play_area: PlayArea

@export_group("Look")
## Màu viền. Alpha thực tế = alpha này × độ mờ khi fade.
@export var line_color := Color(1.0, 1.0, 1.0, 0.35) : set = _set_line_color
## Hàng tối bên trong của kiểu viền 2. Alpha 0 = một nét viền gọn.
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.0) : set = _set_shadow_color
## Kiểu viền: 0 = viền chạy, 1 = góc khung, 2 = đặc hai tông, 3 = đặc có chấm điểm.
@export_enum("Marching ants", "Corner brackets", "Two-tone solid", "Solid + dither")
var style := 2 : set = _set_style
## Độ dày viền, tính theo pixel hình (1–3).
@export_range(1.0, 3.0, 1.0) var line_width := 1.0 : set = _set_line_width
## Bo góc (pixel hình). 0 = góc vuông kiểu pixel-art.
@export_range(0.0, 4.0, 1.0) var corner_radius := 0.0 : set = _set_corner_radius
## Pixel màn hình cho một pixel hình (giống viền ô; đặt N nếu game render ở độ phóng xN).
@export_range(1.0, 8.0, 1.0) var pixel_size := 1.0 : set = _set_pixel_size

@export_group("Fade")
## Thời gian mờ khi bật / tan khi tắt (giây). 0 = hiện/tắt ngay.
@export_range(0.0, 1.0, 0.01, "suffix:s") var fade_time := 0.12

var _visual: ColorRect
var _material: ShaderMaterial
var _fade := 0.0
var _fade_tween: Tween


## Tạo khung vẽ nền và áp độ mờ ban đầu.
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
	# Scene có thể đã đặt enabled trước khi _ready chạy -> áp độ mờ ban đầu.
	_apply_fade(1.0 if enabled else 0.0)


## Tính lại vị trí/kích thước theo PlayArea. Gọi khi vùng đổi kích thước lúc chạy (ví dụ SellPlace đổi `zone_size`).
func refresh() -> void:
	_update_size()


## Khớp node với cả hình chữ nhật của PlayArea. Gọi lại được nếu đổi kích thước.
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
	# cell_size = chính kích thước node -> shader vẽ một viền quanh cả khu.
	_material.set_shader_parameter("cell_size", cells * px_scale)


## Đẩy toàn bộ thông số viền xuống shader.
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


## Đẩy màu viền, có nhân với độ mờ hiện tại (fade).
func _push_colors() -> void:
	if _material == null:
		return
	var lc := line_color
	lc.a *= _fade
	var sc := shadow_color
	sc.a *= _fade
	_material.set_shader_parameter("line_color", lc)
	_material.set_shader_parameter("shadow_color", sc)


## Áp mức mờ hiện tại lên màu viền.
func _apply_fade(value: float) -> void:
	_fade = value
	if _visual:
		_visual.visible = value > 0.001
	_push_colors()


## Bật/tắt viền; bật thì hiện dần theo fade.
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


## Đặt một uniform của shader nếu material đã sẵn sàng.
func _push(param_name: String, value) -> void:
	if _material:
		_material.set_shader_parameter(param_name, value)


# --- Setter: chỉnh trực tiếp qua Remote Inspector lúc chạy ---
## Đặt màu viền rồi đẩy xuống shader.
func _set_line_color(value: Color) -> void: line_color = value; _push_colors()
## Đặt màu hàng tối rồi đẩy xuống shader.
func _set_shadow_color(value: Color) -> void: shadow_color = value; _push_colors()
## Đặt kiểu viền rồi đẩy xuống shader.
func _set_style(value: int) -> void: style = value; _push("style", value)
## Đặt độ dày viền rồi đẩy xuống shader.
func _set_line_width(value: float) -> void: line_width = value; _push("line_width", value)
## Đặt bo góc rồi đẩy xuống shader.
func _set_corner_radius(value: float) -> void: corner_radius = value; _push("corner_radius", value)
## Đặt tỉ lệ pixel rồi đẩy xuống shader và khớp lại kích thước node.
func _set_pixel_size(value: float) -> void: pixel_size = value; _push("pixel_size", value); _update_size()
