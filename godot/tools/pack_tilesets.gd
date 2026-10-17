extends SceneTree
## Pack tileset: chỉ giữ tile ĐANG DÙNG của map, ghép thành 1 atlas nhỏ.
## Nhờ vậy Godot không nạp cả chục ảnh tileset lớn (mỗi ảnh chỉ dùng vài ô),
## VRAM giảm mạnh và tile batch được vào ít draw call.
##
## CHẠY:
##   Bấm đúp pack_tilesets.cmd ở thư mục gốc project  (khuyến nghị)
##   hoặc: godot --headless --path godot --script res://tools/pack_tilesets.gd
##
## Sau khi chạy, Godot cần IMPORT file mới (cmd đã tự làm).
## Thêm map/tileset mới thì thêm 1 mục vào JOBS bên dưới.
##
## LƯU Ý: file gốc không bị sửa. Tool sinh ra:
##   <out>/tileset_packed.png + .tres   (tileset đã cắt)
##   <scene>_packed.tscn                (bản scene trỏ tileset mới)
## Nên chạy lại mỗi khi sửa map (thêm/bớt tile) rồi F5.

const JOBS := [
	{
		"tileset": "res://scenes/arena/tileset.tres",
		"scenes": ["res://scenes/arena/arena.tscn"],
		"out": "res://scenes/arena/packed",
		"cols": 16,
	},
]

func _init() -> void:
	var proj := ProjectSettings.globalize_path("res://").simplify_path()
	var tp := TilesetPacker.new()
	var failed := 0

	for job in JOBS:
		var ts: String = job["tileset"]
		var list := PackedStringArray(job["scenes"])
		var out: String = job["out"]
		var cols: int = job.get("cols", 16)

		print("--- %s" % ts)
		var info: Dictionary = tp.analyze(proj, ts, list, cols)
		if not info.get("ok", false):
			push_error("analyze loi: %s" % info.get("error"))
			failed += 1
			continue

		print("  tile dung: %d / anh goc: %d / atlas: %dx%d" % [
			info["tiles"], info["src_images"], info["atlas_w"], info["atlas_h"]])
		print("  VRAM: %.2f MiB -> %.2f MiB" % [
			info["vram_before_mib"], info["vram_after_mib"]])

		var rep: Dictionary = tp.pack(proj, ts, list, out, cols)
		if not rep.get("ok", false):
			push_error("pack loi: %s" % rep.get("error"))
			failed += 1
			continue

		print("  -> %s" % rep["png"])
		print("  -> %s" % rep["tres"])
		for s in rep["scenes"]:
			print("  -> %s" % s)

	if failed == 0:
		print("=== PACK XONG ===")
	else:
		push_error("=== PACK LOI %d muc ===" % failed)
	quit(failed)
