class_name BakedMapWatch
extends Node
## Canh giữ: nhắc "map đã sửa nhưng chưa bake lại".
## So sánh nội dung map (chuỗi tile_map_data của các TileMapLayer) chứ không so thời gian sửa file — như vậy mở scene lên Save mà không đụng map thì không báo nhầm.
## Dấu vết do bake_arena.gd ghi lại sau mỗi lần bake.

const EDIT_SCENE := "res://scenes/arena/arena_edit.tscn"
const STAMP_FILE := "res://scenes/arena/baked/arena_baked.stamp"

const KEY := "tile_map_data = PackedByteArray(\""


## Chữ ký của map = md5 của toàn bộ dữ liệu ô trong scene edit.
static func map_signature(scene_path: String) -> String:
	if not FileAccess.file_exists(scene_path):
		return ""
	var f := FileAccess.open(scene_path, FileAccess.READ)
	if f == null:
		return ""
	var text := f.get_as_text()
	f.close()
	var parts := PackedStringArray()
	var idx := 0
	while true:
		var i := text.find(KEY, idx)
		if i < 0:
			break
		var b := i + KEY.length()
		var e := text.find("\"", b)
		if e < 0:
			break
		parts.append(text.substr(b, e - b))
		idx = e
	return ";".join(parts).md5_text()


## Ghi dấu vết sau khi bake xong (gọi từ tools/bake_arena.gd).
static func write_stamp(scene_path: String, stamp_path: String) -> void:
	var sig := map_signature(scene_path)
	if sig == "":
		return
	var f := FileAccess.open(stamp_path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(sig)
	f.close()


## true nếu map đã đổi kể từ lần bake cuối (hoặc chưa từng bake).
static func is_outdated(scene_path: String, stamp_path: String) -> bool:
	var sig := map_signature(scene_path)
	if sig == "":
		return false
	if not FileAccess.file_exists(stamp_path):
		return true
	var f := FileAccess.open(stamp_path, FileAccess.READ)
	if f == null:
		return true
	var saved := f.get_as_text().strip_edges()
	f.close()
	return saved != sig


## Nếu map đã đổi từ lần bake cuối thì cảnh báo trong editor.
func _ready() -> void:
	if is_outdated(EDIT_SCENE, STAMP_FILE):
		push_warning(
			"Map trong arena_edit.tscn đã đổi so với lần bake cuối. "
			+ "Chạy bake_arena.cmd để cập nhật arena_baked.png, nếu không game vẫn chạy map cũ.")
