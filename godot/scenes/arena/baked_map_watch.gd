extends Node2D
## Canh giữ: canh báo nếu bạn sửa map trong arena_edit.tscn mà CHƯA bake lại.
## Khi đó game vẫn chạy ảnh bake cũ -> rất dễ tưởng là sửa map không áp dụng.
##
## Cách sửa: chạy `bake_arena.cmd` (hoặc mở tools/bake_arena_tool.gd trong editor
## rồi Ctrl+Shift+X) để sinh lại `baked/arena_baked.png`.

const EDIT_SCENE := "res://scenes/arena/arena_edit.tscn"
const TILESET := "res://scenes/arena/tileset.tres"
const BAKED_PNG := "res://scenes/arena/baked/arena_baked.png"

func _ready() -> void:
	var baker := ArenaBaker.new()
	if baker.is_stale(EDIT_SCENE, TILESET, BAKED_PNG):
		push_warning(
			"Map trong arena_edit.tscn da sua sau lan bake cuoi. "
			+ "Chay bake_arena.cmd de cap nhat anh arena_baked.png, neu khong game van chay map cu.")