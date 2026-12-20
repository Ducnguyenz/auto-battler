class_name TileHighlighter
extends Node2D
## Vẽ highlight lên ô lưới đang hover bằng shader (tile_highlight.gdshader) — không TileMapLayer, không CanvasGroup.
## Node chỉ làm hai việc: (1) đặt ColorRect lên ô đang hover (arena 32px lẫn bench 64px);
## (2) phơi mọi uniform của shader thành @export để chỉnh trong Inspector kể cả Remote Inspector lúc chạy.
## Về `pad`: khi > 0 sóng chạy ra ngoài ô nên ColorRect phải lớn hơn ô `pad * pixel_size` px ở mỗi phía — script tự xử lý; `cell_size` luôn là cỡ ô.

const HIGHLIGHT_SHADER := preload("res://shader/tile_highlight.gdshader")
const NO_TILE := Vector2i(-9999, -9999)

## Bật/tắt vẽ highlight ô.
@export var enabled := true : set = _set_enabled
## Vùng lưới cần highlight; để trống thì không vẽ.
@export var play_area: PlayArea

@export_group("Colors")
## Màu phủ bên trong ô.
@export var fill_color := Color(1, 1, 1, 0.12) : set = _set_fill_color
## Màu viền và sóng lan.
@export var line_color := Color(1, 1, 1, 1.0) : set = _set_line_color
## Màu tối cho hàng bóng / bóng sóng.
@export var shadow_color := Color(0.04, 0.06, 0.12, 0.85) : set = _set_shadow_color

@export_group("Pixel grid")
## Pixel màn hình trên một pixel hình. Đặt N nếu game render ở độ phóng xN.
@export var pixel_size := 1.0 : set = _set_pixel_size
## Số pixel hình node mở rộng ra ngoài ô ở mỗi phía.
## 0 = sóng chạy trong ô; > 0 = sóng lan ra ngoài.
@export var pad := 0.0 : set = _set_pad

@export_group("Border style")
## Kiểu viền: 0 = viền chạy, 1 = góc khung, 2 = đặc hai tông, 3 = đặc có chấm điểm.
@export_enum("Marching ants", "Corner brackets", "Two-tone solid", "Solid + dither")
var style := 2 : set = _set_style
## Độ dày viền (pixel hình, 1–3).
@export var line_width := 1.0 : set = _set_line_width
## Bo góc (pixel hình). 0 = góc vuông sắc kiểu pixel-art.
@export var corner_radius := 0.0 : set = _set_corner_radius
## Độ dài góc khung (kiểu 1, pixel hình).
@export var bracket_len := 6.0 : set = _set_bracket_len
## Độ dài nét đứt của viền chạy (kiểu 0, pixel hình).
@export var dash_len := 3.0 : set = _set_dash_len

@export_group("Wave")
## Bật sóng lan ra từ ô.
@export var wave_on := true : set = _set_wave_on
## Kiểu sóng: 0 = vòng lan lặp ra ngoài, 1 = bung ra rồi thu lại.
@export_enum("Ring", "Pop") var wave_style := 0 : set = _set_wave_style
## Vẽ bóng tối 1px ngoài vòng sóng (dễ đọc trên nền sáng).
@export var wave_shadow := false : set = _set_wave_shadow
## Độ dày vòng sóng (pixel hình, 1–3).
@export var wave_thickness := 2.0 : set = _set_wave_thickness
## Chu kỳ lặp của sóng (giây).
@export var wave_period := 1.6 : set = _set_wave_period
## Phần chu kỳ sóng đang chạy (còn lại là nghỉ). 1 = chạy liên tục.
@export var wave_duty := 0.75 : set = _set_wave_duty

@export_group("Animation")
## Bước chuyển động mỗi giây (nét đứt, thở, sóng). 0 = sóng mượt, hiệu ứng khác đứng yên.
@export var anim_speed := 8.0 : set = _set_anim_speed

var _hovered_tile := NO_TILE
var _visual: ColorRect
var _material: ShaderMaterial


## Tạo ColorRect nền và áp toàn bộ thông số shader.
func _ready() -> void:
	_visual = ColorRect.new()
	_visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_visual.visible = false
	_material = ShaderMaterial.new()
	_material.shader = HIGHLIGHT_SHADER
	_visual.material = _material
	add_child(_visual)
	_push_all_parameters()


## Mỗi frame: tìm ô dưới chuột và di chuyển khung highlight theo ô đó.
func _process(_delta: float) -> void:
	if not enabled or play_area == null:
		return

	var tile: Vector2i = play_area.get_hovered_tile()
	if not play_area.is_tile_in_bounds(tile):
		tile = NO_TILE

	if tile != _hovered_tile:
		_hovered_tile = tile
		_update_visual()


## Tính lại ô đang sáng. Gọi khi vùng đổi kích thước lúc chạy (ví dụ SellPlace đổi `zone_size`); xoá ô đang nhớ, frame sau _process vẽ lại theo ô hiện tại với kích thước mới.
func refresh() -> void:
	_hovered_tile = NO_TILE
	_update_visual()


## Đặt khung highlight lên ô đang hover (đúng vị trí và kích thước ô).
func _update_visual() -> void:
	if _visual == null:
		return
	if _hovered_tile == NO_TILE:
		_visual.visible = false
		return

	var cell: Vector2 = Vector2(play_area.tile_size)
	var px_scale: float = maxf(pixel_size, 1.0)
	# Số pixel hình theo mỗi trục, khớp công thức trong shader.
	var cells: Vector2 = Vector2(maxf(floorf(cell.x / px_scale), 2.0), maxf(floorf(cell.y / px_scale), 2.0))
	var pad_px: float = floorf(pad)
	# Node phải lớn hơn ô `pad` pixel hình ở mỗi phía.
	var margin: Vector2 = Vector2.ONE * (pad_px * px_scale)

	_visual.position = to_local(play_area.get_global_from_tile(_hovered_tile) - cell * 0.5 - margin)
	_visual.size = (cells + Vector2(pad_px * 2.0, pad_px * 2.0)) * px_scale
	_material.set_shader_parameter("cell_size", cell)   # the CELL size, not the node size
	_visual.visible = true


## Đẩy toàn bộ thông số đã cấu hình xuống shader.
func _push_all_parameters() -> void:
	if _material == null:
		return
	_material.set_shader_parameter("fill_color", fill_color)
	_material.set_shader_parameter("line_color", line_color)
	_material.set_shader_parameter("shadow_color", shadow_color)
	_material.set_shader_parameter("pixel_size", pixel_size)
	_material.set_shader_parameter("pad", pad)
	_material.set_shader_parameter("style", style)
	_material.set_shader_parameter("line_width", line_width)
	_material.set_shader_parameter("corner_radius", corner_radius)
	_material.set_shader_parameter("bracket_len", bracket_len)
	_material.set_shader_parameter("dash_len", dash_len)
	_material.set_shader_parameter("wave_on", wave_on)
	_material.set_shader_parameter("wave_style", wave_style)
	_material.set_shader_parameter("wave_shadow", wave_shadow)
	_material.set_shader_parameter("wave_thickness", wave_thickness)
	_material.set_shader_parameter("wave_period", wave_period)
	_material.set_shader_parameter("wave_duty", wave_duty)
	_material.set_shader_parameter("anim_speed", anim_speed)


# --- Setter: chỉnh trực tiếp qua Remote Inspector lúc chạy ---
## Đặt một uniform của shader nếu material đã sẵn sàng.
func _set_shader_parameter(param_name: String, value) -> void:
	if _material:
		_material.set_shader_parameter(param_name, value)

## Đặt màu phủ ô rồi đẩy xuống shader.
func _set_fill_color(value: Color) -> void: fill_color = value; _set_shader_parameter("fill_color", value)
## Đặt màu viền rồi đẩy xuống shader.
func _set_line_color(value: Color) -> void: line_color = value; _set_shader_parameter("line_color", value)
## Đặt màu hàng tối rồi đẩy xuống shader.
func _set_shadow_color(value: Color) -> void: shadow_color = value; _set_shader_parameter("shadow_color", value)
## Đặt tỉ lệ pixel rồi đẩy xuống shader và cập nhật khung.
func _set_pixel_size(value: float) -> void: pixel_size = value; _set_shader_parameter("pixel_size", value); _update_visual()
## Đặt độ mở rộng ngoài ô rồi đẩy xuống shader và cập nhật khung.
func _set_pad(value: float) -> void: pad = value; _set_shader_parameter("pad", value); _update_visual()
## Đặt kiểu viền rồi đẩy xuống shader.
func _set_style(value: int) -> void: style = value; _set_shader_parameter("style", value)
## Đặt độ dày viền rồi đẩy xuống shader.
func _set_line_width(value: float) -> void: line_width = value; _set_shader_parameter("line_width", value)
## Đặt bo góc rồi đẩy xuống shader.
func _set_corner_radius(value: float) -> void: corner_radius = value; _set_shader_parameter("corner_radius", value)
## Đặt độ dài góc khung rồi đẩy xuống shader.
func _set_bracket_len(value: float) -> void: bracket_len = value; _set_shader_parameter("bracket_len", value)
## Đặt độ dài nét đứt rồi đẩy xuống shader.
func _set_dash_len(value: float) -> void: dash_len = value; _set_shader_parameter("dash_len", value)
## Bật/tắt sóng lan rồi đẩy xuống shader.
func _set_wave_on(value: bool) -> void: wave_on = value; _set_shader_parameter("wave_on", value)
## Đặt kiểu sóng rồi đẩy xuống shader.
func _set_wave_style(value: int) -> void: wave_style = value; _set_shader_parameter("wave_style", value)
## Bật/tắt bóng sóng rồi đẩy xuống shader.
func _set_wave_shadow(value: bool) -> void: wave_shadow = value; _set_shader_parameter("wave_shadow", value)
## Đặt độ dày vòng sóng rồi đẩy xuống shader.
func _set_wave_thickness(value: float) -> void: wave_thickness = value; _set_shader_parameter("wave_thickness", value)
## Đặt chu kỳ sóng rồi đẩy xuống shader.
func _set_wave_period(value: float) -> void: wave_period = value; _set_shader_parameter("wave_period", value)
## Đặt phần chu kỳ sóng chạy rồi đẩy xuống shader.
func _set_wave_duty(value: float) -> void: wave_duty = value; _set_shader_parameter("wave_duty", value)
## Đặt tốc độ chuyển động rồi đẩy xuống shader.
func _set_anim_speed(value: float) -> void: anim_speed = value; _set_shader_parameter("anim_speed", value)

## Bật/tắt highlight; tắt thì ẩn khung ngay.
func _set_enabled(new_value: bool) -> void:
	enabled = new_value
	if not enabled:
		_hovered_tile = NO_TILE
		if _visual:
			_visual.visible = false
