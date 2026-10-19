class_name UnitMeshAtlas
extends RefCounted
## Ghep 1 HANG (row) cua nhieu sheet unit vao 1 texture chung (atlas).
##
## Vi sao can: 1 MultiMesh chi ve duoc 1 mesh + 1 material (=> 1 texture) cho TAT
## CA instance. Neu moi loai unit dung 1 MultiMesh rieng thi thu tu ve giua cac
## node la co dinh -> mat xep lop (y-sort) dung GIUA cac loai (unit hang duoi phai
## de len unit hang tren, ke ca khac loai). Ghep chung 1 texture => moi unit nam
## trong CUNG 1 MultiMesh => instance ve sau de len instance ve truoc, nen chi can
## sap instance theo y la xong (xem components/unit_field.gd).
##
## Bo cuc atlas: COLS cot (11) x `capacity` hang. Moi "band" = 1 hang animation cua
## 1 sheet (vd idle cua knight), chiem dung 1 hang atlas. Vi moi frame deu 16x24
## nen UV khong doi theo band:
##   frame_size_uv = (1/COLS, 1/capacity)      # UV cua 1 frame
##   band b nam o y = b * frame_h / atlas_h    # = b / capacity
## Nho vay shader chi can (cot, band) cua tung instance la biet ve o nao.
##
## Dung:
##   var atlas := UnitMeshAtlas.new(UnitSkin.COLS, Vector2i(UnitSkin.FRAME_W, UnitSkin.FRAME_H))
##   var band := atlas.add_band(tex, row_trong_sheet, sheet_key + "|" + anim)
##   atlas.texture()          # gan vao uniform `atlas` cua shader

const COLS := 11

## So cot frame trong atlas (11 voi sheet 100 anims).
var cols := COLS
## Kich thuoc 1 frame (pixel sheet).
var frame := Vector2i(16, 24)

var _capacity := 0
var _used := 0
var _img: Image
var _tex: ImageTexture
## key -> chi so band (dd hang thu may trong atlas).
var _bands := {}
## duong dan sheet -> Image da decode (doc lai 25ms/1 lan, nen cache lai).
var _sheets := {}


func _init(p_cols := COLS, p_frame := Vector2i(16, 24), p_capacity := 16) -> void:
	cols = maxi(p_cols, 1)
	frame = p_frame
	# Cap phat san NHIEU hon so band dang dung: them band moi chi can blit + tao lai
	# texture, khong phai tang kich thuoc atlas -> UV cua cac band cu khong doi.
	_alloc(maxi(p_capacity, 1))


func _alloc(capacity: int) -> void:
	_capacity = capacity
	var img := Image.create_empty(cols * frame.x, _capacity * frame.y, false, Image.FORMAT_RGBA8)
	if _img != null:
		img.blit_rect(_img, Rect2i(Vector2i.ZERO, _img.get_size()), Vector2i.ZERO)
	_img = img
	_tex = ImageTexture.create_from_image(_img)


## Texture de gan vao uniform `atlas` cua shader.
func texture() -> ImageTexture:
	return _tex


## UV cua 1 frame trong atlas. Hang so cho moi frame (xem dau file).
func frame_uv_size() -> Vector2:
	return Vector2(1.0 / float(cols), 1.0 / float(_capacity))


## UV cua `pad_px` pixel sheet (dung de mo rong quad cho vien/glow).
func pad_uv(pad_px: float) -> Vector2:
	var s := frame_uv_size()
	return Vector2(s.x * pad_px / float(frame.x), s.y * pad_px / float(frame.y))


func band_count() -> int:
	return _used


func has_band(key: String) -> bool:
	return _bands.has(key)


func band_of(key: String) -> int:
	return int(_bands.get(key, -1))


## Ghep hang `row` cua `tex` thanh 1 band moi. Da co `key` thi tra ve band cu.
## `key` nen la "<sheet>|<anim>" de 2 anim khac nhau cua cung sheet la 2 band.
func add_band(tex: Texture2D, row: int, key: String) -> int:
	if _bands.has(key):
		return int(_bands[key])
	if _used >= _capacity:
		_alloc(_capacity * 2)
	var band := _used
	_used += 1
	var img := _sheet_image(tex)
	if img != null:
		# So hang nguyen trong sheet (chia lay nguyen la dung y do).
		var max_row := maxi(int(floor(float(img.get_height()) / float(frame.y))) - 1, 0)
		var sy := clampi(row, 0, max_row) * frame.y
		_img.blit_rect(img, Rect2i(0, sy, mini(cols * frame.x, img.get_width()), frame.y),
			Vector2i(0, band * frame.y))
		# Tao texture MOI thay vi update(): update() khong dang tin (dummy renderer
		# khong nhan, va mot so backend co the tre 1 frame). Band chi them vai lan
		# moi loai animation nen tao lai texture khong dang ke.
		_tex = ImageTexture.create_from_image(_img)
	else:
		push_warning("UnitMeshAtlas: khong doc duoc anh cua sheet '%s' -> band trong." % tex)
	_bands[key] = band
	return band


## Anh cua 1 sheet, decode 1 lan roi nho lai (cache theo duong dan).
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
