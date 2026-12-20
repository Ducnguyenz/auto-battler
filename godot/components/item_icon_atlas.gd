class_name ItemIconAtlas
extends RefCounted
## Ghép icon 8x8 của mọi item trong ItemDB thành một texture ngang (một draw call cho cả sân).
## Item thứ `i` nằm ở cột `i`; shader tự chọn cột bằng INSTANCE_CUSTOM.x. Icon thiếu thì để trống (vẫn giữ index).

const ICON_PX := 8

var _tex: ImageTexture
var _count := 0


## Ghép atlas icon từ kho dữ liệu item.
func _init(item_db: ItemDB) -> void:
	_build(item_db)


## Dựng texture atlas từ danh sách item.
func _build(item_db: ItemDB) -> void:
	var items: Array[Item] = item_db.items if item_db != null else []
	_count = maxi(items.size(), 1)
	var img := Image.create_empty(_count * ICON_PX, ICON_PX, false,
		Image.FORMAT_RGBA8)
	for i in items.size():
		var item := items[i]
		if item == null or item.icon == null:
			continue
		var src := item.icon.get_image()
		if src == null:
			continue
		src = src.duplicate()
		if src.get_format() != Image.FORMAT_RGBA8:
			src.convert(Image.FORMAT_RGBA8)
		var w := mini(ICON_PX, src.get_width())
		var h := mini(ICON_PX, src.get_height())
		img.blit_rect(src, Rect2i(0, 0, w, h), Vector2i(i * ICON_PX, 0))
	_tex = ImageTexture.create_from_image(img)


## Texture atlas đã ghép.
func texture() -> ImageTexture:
	return _tex


## Số cột icon trong atlas.
func count() -> int:
	return _count
