@tool
extends EditorScript
## Bake toàn bộ TileMapLayer của arena.tscn thành 1 ảnh + scene runtime.
##
## CÁCH CHẠY: mở file này trong Script Editor -> File > Run (Ctrl+Shift+X).
## Mỗi lần sửa map trong arena.tscn xong, chạy lại 1 lần:
##   - arena_baked.png    : 1 ảnh gồm toàn bộ tile (đúng thứ tự vẽ)
##   - arena_runtime.tscn : scene để CHẠY GAME (không còn TileSet/atlas, chỉ 1 Sprite2D)
##
## arena.tscn vẫn là nơi vẽ map như cũ. File gốc không bị sửa.

const SCENE := "res://scenes/arena/arena_edit.tscn"                    # scene để EDIT
const TILESET := "res://scenes/arena/tileset.tres"
const PNG := "res://scenes/arena/baked/arena_baked.png"
const RUNTIME_SCENE := ""   # Scene chạy là arena.tscn, không cần scene phụ    # scene để CHẠY
const SHADER := "res://shader/arena_ground.gdshader"

# Layer còn cần API grid (local_to_map / map_to_local / get_cell_*): giữ dạng TileMapLayer rỗng.
const KEEP_GRID: Array[String] = ["GameArena", "ai", "Decor"]
# Layer chỉ để đánh dấu lúc edit, không vẽ vào ảnh (để trống nếu không có).
const SKIP_LAYERS: Array[String] = []

## Chạy bake toàn bộ arena (điểm vào khi Run trong Script Editor).
func _run() -> void:
	var baker := ArenaBaker.new()
	var msg: String = baker.bake(
		SCENE, TILESET, PNG, RUNTIME_SCENE, SHADER,
		PackedStringArray(KEEP_GRID), PackedStringArray(SKIP_LAYERS))
	print(msg)
	if msg.begins_with("OK"):
		# để Godot import PNG mới + nạp scene runtime
		EditorInterface.get_resource_filesystem().scan()
