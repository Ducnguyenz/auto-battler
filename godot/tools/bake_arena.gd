extends SceneTree
## Bake TileMapLayer -> 1 ảnh + scene runtime (chạy headless được).
##
## CHẠY:
##   Bấm đúp bake_arena.cmd ở thư mục gốc project
##   hoặc: godot --headless --path godot --script res://tools/bake_arena.gd
##
## Kết quả:
##   scenes/arena/baked/arena_baked.png   1 ảnh toàn bộ tile
##   scenes/arena/arena_runtime.tscn      scene để CHẠY GAME (không còn TileSet)
##
## arena.tscn vẫn là nơi EDIT map. Sửa map xong thì chạy lại tool.

const SCENE := "res://scenes/arena/arena_edit.tscn"
const TILESET := "res://scenes/arena/tileset.tres"
const PNG := "res://scenes/arena/baked/arena_baked.png"
const RUNTIME_SCENE := ""   # Scene chạy là arena.tscn, không cần scene phụ
const SHADER := "res://shader/arena_ground.gdshader"

# Layer còn cần API grid (local_to_map / map_to_local / get_cell_*): giữ dạng TileMapLayer rỗng.
const KEEP_GRID: Array[String] = ["GameArena", "ai", "Decor"]
const SKIP_LAYERS: Array[String] = []

## Chạy bake ngay khi script được nạp (đầu vào của lệnh headless).
func _init() -> void:
	var baker := ArenaBaker.new()
	var msg: String = baker.bake(
		SCENE, TILESET, PNG, RUNTIME_SCENE, SHADER,
		PackedStringArray(KEEP_GRID), PackedStringArray(SKIP_LAYERS))
	print(msg)
	if msg.begins_with("OK"):
		# Ghi dấu vết để baked_map_watch biết map đã được bake
		var watch := load("res://scenes/arena/baked_map_watch.gd")
		watch.write_stamp(watch.EDIT_SCENE, watch.STAMP_FILE)
		print("=== BAKE XONG ===")
		quit(0)
	else:
		push_error("=== BAKE LOI ===")
		quit(1)
