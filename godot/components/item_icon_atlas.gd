class_name ItemIconAtlas
extends RefCounted
## Ghep icon 8x8 cua MOI item trong ItemDB thanh 1 texture ngang.
##
## MultiMesh chi dung duoc 1 texture, nen ghep atlas giong UnitMeshAtlas:
## item thu `i` nam o cot `i`, shader item_icon.gdshader tu chon cot bang
## INSTANCE_CUSTOM.x. Icon nao thieu thi de trong (van giu index).

const ICON_PX := 8

var _tex: ImageTexture
var _count := 0


func _init(item_db: ItemDB) -> void:
	_build(item_db)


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


func texture() -> ImageTexture:
	return _tex


func count() -> int:
	return _count
