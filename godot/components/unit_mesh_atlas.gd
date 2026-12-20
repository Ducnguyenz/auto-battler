class_name UnitMeshAtlas
extends RefCounted
## Ghép một hàng (row) của nhiều sheet unit vào một texture chung (atlas).
## Một MultiMesh chỉ vẽ được một mesh + một material (một texture) cho mọi instance, mà thứ tự vẽ giữa các node là cố định nên y-sort giữa các loại sẽ sai.
## Ghép chung một texture -> mọi unit nằm trong cùng một MultiMesh -> instance vẽ sau đè lên instance trước, chỉ cần sắp instance theo y (xem unit_field.gd).
## Bố cục atlas: COLS cột (11) × `capacity` hàng. Mỗi "band" = một hàng animation của một sheet, chiếm đúng một hàng atlas. Mọi frame đều 16x24 nên UV không đổi theo band: frame_uv_size = (1/COLS, 1/capacity), band b ở y = b / capacity.
## Dùng: var atlas := UnitMeshAtlas.new(...); var band := atlas.add_band(tex, row, key); atlas.texture() gán vào uniform `atlas` của shader.

const COLS := 11

## Số cột frame trong atlas (11 với sheet 100 anims).
var cols := COLS
## Kích thước một frame (pixel sheet).
var frame := Vector2i(16, 24)

var _capacity := 0
var _used := 0
var _img: Image
var _tex: ImageTexture
## key -> chỉ số band (hàng thứ mấy trong atlas).
var _bands := {}
## đường dẫn sheet -> Image đã decode (đọc lại tốn 25ms/lần nên cache lại).
var _sheets := {}


## Tạo atlas rỗng với số cột/kích thước frame/sức chứa cho trước.
func _init(p_cols := COLS, p_frame := Vector2i(16, 24), p_capacity := 16) -> void:
	cols = maxi(p_cols, 1)
	frame = p_frame
	# Cấp phát sẵn nhiều hơn số band đang dùng: thêm band mới chỉ cần blit + tạo lại texture, không phải tăng kích thước atlas -> UV của các band cũ không đổi.
	_alloc(maxi(p_capacity, 1))


## Cấp phát ảnh atlas với sức chứa mới (giữ nguyên UV các band cũ).
func _alloc(capacity: int) -> void:
	_capacity = capacity
	var img := Image.create_empty(cols * frame.x, _capacity * frame.y, false, Image.FORMAT_RGBA8)
	if _img != null:
		img.blit_rect(_img, Rect2i(Vector2i.ZERO, _img.get_size()), Vector2i.ZERO)
	_img = img
	_tex = ImageTexture.create_from_image(_img)


## Texture để gán vào uniform `atlas` của shader.
func texture() -> ImageTexture:
	return _tex


## UV của một frame trong atlas. Hằng số cho mọi frame (xem đầu file).
func frame_uv_size() -> Vector2:
	return Vector2(1.0 / float(cols), 1.0 / float(_capacity))


## UV của `pad_px` pixel sheet (dùng để mở rộng quad cho viền/glow).
func pad_uv(pad_px: float) -> Vector2:
	var s := frame_uv_size()
	return Vector2(s.x * pad_px / float(frame.x), s.y * pad_px / float(frame.y))


## Số band đã dùng.
func band_count() -> int:
	return _used


## Đã có band cho khoá này chưa.
func has_band(key: String) -> bool:
	return _bands.has(key)


## Chỉ số band của khoá; -1 nếu chưa có.
func band_of(key: String) -> int:
	return int(_bands.get(key, -1))


## Ghép hàng `row` của `tex` thành một band mới. Đã có `key` thì trả về band cũ.
## `key` nên là "<sheet>|<anim>" để hai anim khác nhau của cùng sheet là hai band.
func add_band(tex: Texture2D, row: int, key: String) -> int:
	if _bands.has(key):
		return int(_bands[key])
	if _used >= _capacity:
		_alloc(_capacity * 2)
	var band := _used
	_used += 1
	var img := _sheet_image(tex)
	if img != null:
		# Số hàng nguyên trong sheet (chia lấy nguyên là đúng ý đồ).
		var max_row := maxi(int(floor(float(img.get_height()) / float(frame.y))) - 1, 0)
		var sy := clampi(row, 0, max_row) * frame.y
		_img.blit_rect(img, Rect2i(0, sy, mini(cols * frame.x, img.get_width()), frame.y),
			Vector2i(0, band * frame.y))
		# Tạo texture mới thay vì update(): update() không đáng tin (dummy renderer không nhận, vài backend có thể trễ một frame).
		# Band chỉ thêm vài lần mỗi loại animation nên tạo lại texture không đáng kể.
		_tex = ImageTexture.create_from_image(_img)
	else:
		push_warning("UnitMeshAtlas: khong doc duoc anh cua sheet '%s' -> band trong." % tex)
	_bands[key] = band
	return band


## Ảnh của một sheet, decode một lần rồi nhớ lại (cache theo đường dẫn).
func _sheet_image(tex: Texture2D) -> Image:
	if tex == null:
		return null
	var path := tex.resource_path
	if path != "" and _sheets.has(path):
		return _sheets[path]
	var img := tex.get_image()
	if img != null:
		img = img.duplicate()  # khong sua anh goc cua ResourceLoader
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
	if path != "":
		_sheets[path] = img
	return img
