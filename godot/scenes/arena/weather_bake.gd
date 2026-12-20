class_name WeatherBake
extends Node
## Bake hoa văn chậm (mây, sương, nhiễu gió/vũng) của WeatherOverlay vào 1 SubViewport nhỏ,
## cập nhật vài lần mỗi giây, để shader overlay chỉ cần đọc 1 texel thay vì tính noise mỗi pixel.
##
## Cách dùng: node này đặt cạnh WeatherOverlay (con của Arena), kéo WeatherOverlay vào `overlay`.
## Không cần sửa weather_overlay.gd. Shader overlay phải là bản *_baked.
## Tắt bake: bake_enabled = false (overlay tự quay về tính trực tiếp, hoa văn giống hệt).

## WeatherOverlay cần bake hoa văn.
@export var overlay: ColorRect
## Shader dùng để bake hoa văn chậm vào SubViewport.
@export var bake_shader: Shader = preload("res://shader/weather_bake.gdshader")
## Tắt = overlay tự tính trực tiếp (hoa văn giống hệt, tốn GPU hơn).
@export var bake_enabled: bool = true:
	set(value):
		bake_enabled = value
		if not value:
			_disable_bake()
## Tần số bake cho nắng/đêm (mây trôi rất chậm nên 8 Hz là đủ, tăng nếu thấy mây nhích giật).
@export_range(1.0, 60.0, 0.5, "suffix:Hz") var clouds_hz := 8.0
## Tần số bake cho mưa (gió mưa đổi nhanh hơn mây).
@export_range(1.0, 60.0, 0.5, "suffix:Hz") var rain_hz := 20.0
## Giới hạn số ô bake (vùng overlay / pixel_size). Vượt quá thì tự quay về tính trực tiếp.
@export var max_cells := 1_000_000
## Hiện texture bake ở góc trên-trái màn hình để kiểm tra bake có chạy không.
@export var debug_preview: bool = false:
	set(value):
		debug_preview = value
		_update_debug()

enum Mode { CLOUDS, RAIN }

## Tham số overlay cần chép sang shader bake (chỉ chép nếu shader overlay có uniform đó).
const SYNC_PARAMS := ["wind", "cloud_scale", "cloud_coverage", "cloud_speed", "cloud_height",
		"cloud_shadow_amount", "cloud_visible", "mist_amount", "puddle_amount", "rain_amount"]
const LIGHT_PARAMS := ["moon_pos", "sun_pos"]

var _vp: SubViewport
var _rect: ColorRect
var _bake_mat: ShaderMaterial
var _dbg_layer: CanvasLayer
var _acc := 999.0              # lớn để bake ngay lần đầu
var _bound_mat: ShaderMaterial # material overlay đang được gắn bake_tex
var _touched: Array[ShaderMaterial] = []
var _uniforms := {}            # tên uniform của shader overlay hiện tại
var _mode := -1                # -1 = shader hiện tại không hỗ trợ bake
var _confirmed := false        # đã có 1 lần bake đúng material này chưa
var _warned_size := false


## Tự tìm WeatherOverlay nếu chưa gán và chuẩn bị viewport bake.
func _ready() -> void:
	if overlay == null:
		overlay = get_node_or_null("../WeatherOverlay") as ColorRect
	if overlay == null or bake_shader == null:
		push_warning("WeatherBake: thiếu overlay hoặc bake_shader.")
		set_process(false)
		return

	_bake_mat = ShaderMaterial.new()
	_bake_mat.shader = bake_shader

	_vp = SubViewport.new()
	_vp.name = "WeatherBakeViewport"
	_vp.size = Vector2i(8, 8)
	_vp.disable_3d = true
	_vp.transparent_bg = true            # giữ kênh alpha (dùng chứa sương ban đêm)
	_vp.gui_disable_input = true
	_vp.handle_input_locally = false
	_vp.physics_object_picking = false
	_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED  # chỉ render khi mình yêu cầu

	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.size = Vector2(8, 8)
	_rect.material = _bake_mat
	_vp.add_child(_rect)

	# Đặt SubViewport dưới overlay (ColorRect không vẽ viewport con) thay vì dưới node này,
	# vì nếu node này là SubViewportContainer thì nó sẽ vẽ kết quả bake lên màn hình.
	overlay.add_child.call_deferred(_vp)
	_update_debug()


## Tắt bake và xoá viewport tạm khi rời cây.
func _exit_tree() -> void:
	_disable_bake()
	if is_instance_valid(_vp):
		_vp.queue_free()


## Đến nhịp bake thì chụp lại hoa văn vào SubViewport.
func _process(delta: float) -> void:
	if not bake_enabled or _vp == null or not _vp.is_inside_tree():
		return
	_acc += delta
	var hz := rain_hz if _mode == Mode.RAIN else clouds_hz
	if _acc < 1.0 / hz:
		return
	_acc = 0.0
	_bake()


## Chụp ảnh overlay hiện tại vào texture bake tần suất thấp.
func _bake() -> void:
	var mat := overlay.material as ShaderMaterial
	if mat == null or mat.shader == null or not overlay.is_visible_in_tree():
		return  # clear / ẩn -> không bake
	if mat != _bound_mat:
		_bind(mat)
	if _mode < 0 or _is_idle(mat):
		return

	# Vùng thế giới mà overlay phủ -> các ô low-res (cùng công thức p = floor(world_pos / pixel_size))
	var ps_v = _param(mat, "pixel_size")
	var ps := maxf(float(ps_v) if ps_v != null else 3.0, 1.0)
	var xf := overlay.get_global_transform()
	var org := xf.origin
	var sz := overlay.size * xf.get_scale().abs()
	var c0 := (org / ps).floor()
	var c1 := ((org + sz) / ps).ceil()
	var cells := Vector2i(maxi(int(c1.x - c0.x), 1), maxi(int(c1.y - c0.y), 1))
	if cells.x * cells.y > max_cells:
		if not _warned_size:
			_warned_size = true
			push_warning("WeatherBake: vùng overlay quá lớn (%d ô), tắt bake. Tăng max_cells hoặc pixel_size." % (cells.x * cells.y))
		mat.set_shader_parameter("use_bake", false)
		return
	if _vp.size != cells:
		_vp.size = cells
		_rect.size = Vector2(cells)

	# Tham số cho shader bake
	_bake_mat.set_shader_parameter("mode", _mode)
	_bake_mat.set_shader_parameter("cell_origin", c0)
	_bake_mat.set_shader_parameter("bake_size", Vector2(cells))
	for n in SYNC_PARAMS:
		if _uniforms.has(n):
			var v = _param(mat, n)
			if v != null:
				_bake_mat.set_shader_parameter(n, v)
	if _mode == Mode.CLOUDS:
		_bake_mat.set_shader_parameter("sd", _light_dir(mat))

	# Tham số cho shader overlay
	mat.set_shader_parameter("bake_origin", c0)
	if _uniforms.has("bake_size"):  # tương thích bản shader cũ có uniform bake_size
		mat.set_shader_parameter("bake_size", Vector2(cells))
	# Chỉ bật use_bake sau khi đã có ít nhất 1 lần bake cho đúng material này
	mat.set_shader_parameter("use_bake", _confirmed)
	_confirmed = true

	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## Gắn bake_tex cho material overlay mới (overlay có 3 material rain/sunny/night, đổi theo preset).
func _bind(mat: ShaderMaterial) -> void:
	_bound_mat = mat
	_confirmed = false
	_uniforms.clear()
	for u in mat.shader.get_shader_uniform_list():
		_uniforms[String(u["name"])] = true
	if not (_uniforms.has("bake_tex") and _uniforms.has("use_bake")):
		_mode = -1  # không phải shader *_baked
		return
	_mode = Mode.RAIN if _uniforms.has("rain_amount") else Mode.CLOUDS
	mat.set_shader_parameter("bake_tex", _vp.get_texture())
	mat.set_shader_parameter("use_bake", false)
	if not _touched.has(mat):
		_touched.append(mat)


## Hiệu ứng đang tắt hẳn thì khỏi bake.
func _is_idle(mat: ShaderMaterial) -> bool:
	if _mode == Mode.RAIN:
		return float(_param(mat, "rain_amount")) <= 0.001
	if _uniforms.has("night_amount"):
		return float(_param(mat, "night_amount")) <= 0.001
	return float(_param(mat, "cloud_shadow_amount")) <= 0.001 \
		and float(_param(mat, "cloud_visible")) <= 0.001


## get_shader_parameter trả null nếu chưa từng set -> lấy giá trị mặc định khai báo trong shader.
func _param(mat: ShaderMaterial, n: String) -> Variant:
	var v = mat.get_shader_parameter(n)
	if v == null:
		v = RenderingServer.shader_get_parameter_default(mat.shader.get_rid(), StringName(n))
	return v


## Hướng bóng mây: y hệt công thức trong shader overlay: normalize((0.5 - light_pos) * aspect).
func _light_dir(mat: ShaderMaterial) -> Vector2:
	var lp := Vector2(0.5, 0.0)
	for n in LIGHT_PARAMS:
		if _uniforms.has(n):
			var v = _param(mat, n)
			if v is Vector2:
				lp = v
	var res := overlay.get_viewport().get_visible_rect().size
	var aspect := Vector2(res.x / maxf(res.y, 1.0), 1.0)
	return ((Vector2(0.5, 0.5) - lp) * aspect).normalized()


## Tắt bake: gỡ texture khỏi mọi material đã chạm tới.
func _disable_bake() -> void:
	for m in _touched:
		if is_instance_valid(m):
			m.set_shader_parameter("use_bake", false)
	_confirmed = false


## Hiện/ẩn texture bake ở góc trên-trái để kiểm tra.
func _update_debug() -> void:
	if _vp == null:
		return
	if debug_preview and _dbg_layer == null:
		var sh := Shader.new()
		sh.code = "shader_type canvas_item;\nvoid fragment() { COLOR = vec4(texture(TEXTURE, UV).rgb, 1.0); }"
		var mm := ShaderMaterial.new()
		mm.shader = sh
		var tex_rect := TextureRect.new()
		tex_rect.texture = _vp.get_texture()
		tex_rect.material = mm
		tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tex_rect.position = Vector2(8, 8)
		_dbg_layer = CanvasLayer.new()
		_dbg_layer.layer = 100
		_dbg_layer.add_child(tex_rect)
		add_child(_dbg_layer)
	elif not debug_preview and _dbg_layer != null:
		_dbg_layer.queue_free()
		_dbg_layer = null
