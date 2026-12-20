@tool
class_name UnitSpawner
extends Node2D
## Sinh unit từ một UnitStats: ưu tiên xếp vào bench, hết chỗ thì xếp vào arena.
## Sinh ra là một UnitRec (dữ liệu), không phải node: UnitField vẽ bằng MultiMesh, UnitMover lo kéo/thả. Dữ liệu trận đấu là BattleUnitData (cùng RefCounted, không tạo node).
## Xếp level bằng tay: điền `initial_placements` — mỗi dòng một unit, chọn được loại/vùng/ô/lật hình/anim. Muốn nhanh chỉ cần "có sẵn mấy con" thì dùng `initial_units` (tự động lấy ô trống đầu tiên của bench, hết thì sang arena).
## Node này là @tool: trong editor nó vẽ khung lưới + đầu từng con sẽ được xếp (xem _draw) nên nhìn là biết vừa xếp gì, không phải chạy game mới thấy. Hàm sinh unit không chạy trong editor (xem _ready).
## PlayArea extends Node2D + toàn học tile (không phải TileMapLayer); lưới theo dõi ô nằm ở `PlayArea.grid` (UnitGrid).
## get_global_from_tile() trả về tâm ô nên không trừ HALF_CELL_SIZE nữa. Đặt unit qua PlayArea.place_request() — cùng một cửa mà UnitMover dùng — nên lưới và vị trí luôn khớp nhau.
## Cách dùng trong scene: gán `bench`/`game_area` (PlayArea); điền `initial_placements` và/hoặc `initial_units`; gọi $UnitSpawner.spawn_unit(knight_stats).

signal unit_spawned(rec: UnitRec)

## Resource mặc định để tạo GameState lúc chạy. Mỗi arena nhận một bản sao riêng, tránh hai scene dùng chung phase.
const DEFAULT_GAME_STATE := preload("res://data/battle/game_state.tres")

@export_group("Areas")
## Xếp vào đây trước (bench).
@export var bench: PlayArea
## Bench hết chỗ thì xếp vào đây (arena).
@export var game_area: PlayArea

@export_group("Initial Units")
## Bảng xếp tay: mỗi dòng một unit, chọn được vùng + ô cụ thể (xem unit_placement.gd).
## Đây là cách chính để thiết kế màn.
@export var initial_placements: Array[UnitPlacement] = []
## Xếp nhanh: lần lượt vào ô trống đầu tiên (bench trước, hết chỗ thì arena).
## Thứ tự trong mảng = thứ tự lấy ô trống. Dùng khi chỉ cần test.
@export var initial_units: Array[UnitStats] = []
## Animation lúc mới sinh ("" = "idle"). Dòng xếp tay có thể ghi đè riêng.
@export var initial_anim := "idle"

@export_group("Spawn Motion")
## Thời gian unit rơi xuống ô (giây). 0 = hiện ngay.
@export_range(0.0, 1.0, 0.01, "suffix:s") var spawn_duration := 0.0
## Độ cao bắt đầu rơi xuống (pixel), chỉ có tác dụng khi spawn_duration > 0.
@export_range(0.0, 64.0, 1.0, "suffix:px") var spawn_drop_height := 12.0

@export_group("Battle")
## Phase dùng chung với UnitMover. Để trống = UnitSpawner tự tạo một bản sao lúc
## chạy và gắn cho UnitMover (không cần sửa arena.tscn).
@export var game_state: GameState
## Bộ kéo-thả unit dùng chung khi vào trận.
@export var mover: UnitMover
## Nơi chứa thực thể thật khi trận đấu bắt đầu. Để trống = cha của node này.
@export var unit_parent: Node
## Pool thực thể thật (xem components/unit_pool.gd). Hiện chưa dùng.
@export var pool: UnitPool

@export_group("Editor Preview")
## Vẽ khung lưới + đầu của từng unit sẽ được xếp (chỉ để nhìn, không ảnh hưởng game).
@export var preview_in_editor := true
## Vẽ thêm đường kẻ từng ô trong khung lưới.
@export var preview_tile_grid := true

## Viền khung của một vùng lưới (khớp màu viền ArenaAreaBorder).
const PREVIEW_AREA_COLOR := Color(0.44038647, 0.79954743, 0.55750567, 0.45)
## Đường kẻ từng ô trong khung lưới.
const PREVIEW_TILE_COLOR := Color(0.44038647, 0.79954743, 0.55750567, 0.16)
## Vùng bấm chuột của một unit (giống UnitField.PICK_SIZE/PICK_OFFSET).
const PREVIEW_MARK_SIZE := Vector2(22, 36)
const PREVIEW_MARK_OFFSET := Vector2(0, -18)
## Màu cho unit "xếp nhanh" (initial_units) — nhạt hơn để phân biệt với xếp tay.
const PREVIEW_AUTO_ALPHA := 0.45

var _next_id := 1
## Ép vẽ xem trước cả khi không ở trong editor — chỉ để test riêng phần vẽ. Lúc chạy game bình thường luôn false.
var force_preview := false : set = _set_force_preview
## Occupancy giả lập cho preview trong editor: PlayArea -> { tile: true }.
## (Lưới thật không chạy trong editor vì UnitGrid/PlayArea không phải @tool.)
var _sim_occ := {}

## Bộ gộp 3 unit. Tạo lúc chạy, không cần sửa arena.tscn.
var _combiner: UnitCombiner


## Ngoài editor mới sinh unit xếp sẵn; trong editor chỉ vẽ xem trước.
func _ready() -> void:
	if Engine.is_editor_hint():
		return  # trong editor: chỉ vẽ xem trước, không sinh unit
	_setup_game_state()
	if unit_parent == null:
		unit_parent = get_parent()
	_setup_combiner()
	for pl: UnitPlacement in initial_placements:
		spawn_placement(pl)
	for stats: UnitStats in initial_units:
		spawn_unit(stats)
	set_process(force_preview)


## Tạo GameState nếu scene chưa gán, rồi chia sẻ cùng resource cho UnitMover. Nhờ vậy không phải sửa arena.tscn (scene đang được bảo vệ).
func _setup_game_state() -> void:
	if game_state == null:
		game_state = DEFAULT_GAME_STATE.duplicate() as GameState
	var parent := get_parent()
	if parent == null:
		return
	if mover == null:
		mover = parent.get_node_or_null("UnitMover") as UnitMover
	if mover != null:
		mover.game_state = game_state
	_setup_battle_handler(parent)



## Tạo BattleHandler lúc chạy (không sửa arena.tscn). Handler tự tạo BattleField và lắng nghe GameState; UnitSpawner chỉ nối đầy đủ các tham chiếu.
func _setup_battle_handler(parent: Node) -> void:
	if parent == null or get_node_or_null("BattleHandler") != null:
		return
	var handler := BattleHandler.new()
	handler.name = "BattleHandler"
	handler.game_state = game_state
	handler.arena = game_area
	handler.bench_area = bench
	handler.enemy_area = get_node_or_null("../../Fields/EnemyPlayArea") as PlayArea
	# Shop nằm trên HUD cùng scene; lấy cùng resource để giới hạn unit khớp level.
	var shop := get_node_or_null("../../HUD/Shop") as Shop
	if shop != null:
		handler.player_stats = shop.player_stats
		shop.game_state = game_state
		shop.connect_battle_handler(handler)
	# Gán vào chính spawner: lúc _ready, node cha (Units) đang bán thêm con nên không thể add_child vào parent ngay được.
	add_child(handler)


## Đang ở phase trận đấu không.
func _is_battling() -> bool:
	return game_state != null and game_state.current_phase == GameState.Phase.BATTLE


## Bật `force_preview` từ test = bật luôn _process để vẽ lại (xem _draw).
func _set_force_preview(value: bool) -> void:
	force_preview = value
	if not is_inside_tree():
		return
	if value:
		set_process(true)
	queue_redraw()


# ---------------------------------------------------------------------------
# Xếp unit
# ---------------------------------------------------------------------------
## Sinh một unit theo một dòng trong `initial_placements`. Trả về record vừa sinh, hoặc null nếu dòng thiếu dữ liệu/không còn chỗ.
func spawn_placement(pl: UnitPlacement) -> UnitRec:
	if pl == null or pl.stats == null:
		push_warning("UnitSpawner: 1 dong `initial_placements` thieu `stats` -> bo qua.")
		return null
	var pick := _resolve_placement(pl.area, pl.tile, Callable(self, "_grid_occupied"))
	if pick.is_empty():
		push_warning("UnitSpawner: khong xep duoc %s (het cho / O ngoai luoi)." % pl.stats.resource_name)
		return null
	var rec := _place(pl.stats, pick[0], pick[1], pl.anim, pl.flip)
	if rec != null and pl.tier > 1 and rec.stats != null:
		rec.stats.tier = pl.tier
		rec.reset_battle_stats()
	return rec


## Sinh một unit từ `stats` (auto: bench trước, hết chỗ thì arena). Trả về record vừa sinh, hoặc null nếu hết chỗ/dữ liệu sai.
func spawn_unit(stats: UnitStats, anim := "", tier := 1) -> UnitRec:
	if stats == null:
		push_warning("UnitSpawner: UnitStats = null, khong sinh duoc unit.")
		return null
	var pick := _resolve_placement(UnitPlacement.Area.AUTO, Vector2i(-1, -1), Callable(self, "_grid_occupied"))
	if pick.is_empty():
		# Thông báo cho người chơi (không chỉ push_warning vào console).
		var tooltip_handler := get_node_or_null("/root/TooltipHandler")
		if tooltip_handler != null:
			tooltip_handler.show_timed_popup("Không còn chỗ cho tướng!",
				2.0)
		if _is_battling():
			push_warning("UnitSpawner: bench day, arena dang khoa trong tran -> khong sinh unit.")
		else:
			push_warning("UnitSpawner: het cho (bench lan arena deu day) -> khong sinh unit.")
		return null
	var rec := _place(stats, pick[0], pick[1], anim, false)
	if rec != null and tier > 1 and rec.stats != null:
		rec.stats.tier = tier
		rec.reset_battle_stats()
	return rec


## Mua từ shop. Bench đầy nhưng mua con này sẽ đủ bộ 3 -> gộp ngay như TFT, không cần ô trống. Các trường hợp khác giữ nguyên spawn_unit().
func buy_unit(stats: UnitStats) -> UnitRec:
	if stats == null:
		push_warning("UnitSpawner: UnitStats = null, khong mua duoc unit.")
		return null
	if bench != null and bench.grid != null and bench.grid.is_grid_full() \
			and _combiner != null and _combiner.can_purchase_combine(stats):
		var merged := _combiner.purchase_combine(stats)
		if merged != null:
			return merged
	return spawn_unit(stats)


## Thu hồi một record (bán, gộp, bị giết...): bỏ khỏi lưới -> không còn được vẽ. Có thực thể thật (giai đoạn trận đấu) thì trả node về pool/xoá hẳn.
func despawn(rec: UnitRec) -> void:
	if rec == null:
		return
	for area: PlayArea in _all_areas():
		area.free_slot_for(rec)
	if rec.unit != null:
		if pool:
			pool.release(rec.unit)
		else:
			rec.unit.queue_free()
		rec.unit = null


# ---------------------------------------------------------------------------
# Chọn ô
# ---------------------------------------------------------------------------
## Chọn [PlayArea, Vector2i] cho một unit. Rỗng = không xếp được.
## `occupied` là hàm (area, tile) -> bool: runtime hỏi lưới thật, preview hỏi bản giả lập — nhờ vậy hai đường luôn giống nhau, sửa một chỗ là đủ.
func _resolve_placement(area_mode: int, tile: Vector2i, occupied: Callable) -> Array:
	for area: PlayArea in _areas_for_mode(area_mode):
		# Đang đánh thì không sinh thêm unit vào arena. Bench vẫn nhận (shop mua trong trận sẽ xếp vào bench).
		if _is_battling() and game_area != null and area == game_area:
			continue
		if not _has_grid(area):
			continue
		var t := tile
		if t.x < 0 or t.y < 0:
			# Không chỉ định ô -> lấy ô trống đầu tiên của vùng.
			t = _first_empty_tile(area, occupied)
			if t.x < 0:
				continue
		elif not _is_tile_free(area, t, occupied):
			# Có chỉ định ô nhưng ô đó không dùng được -> thử vùng kế tiếp (AUTO).
			continue
		return [area, t]
	return []


## Vùng theo lựa chọn của một dòng xếp tay (AUTO = bench trước, hết chỗ thì arena).
func _areas_for_mode(mode: int) -> Array[PlayArea]:
	var wanted: Array[PlayArea] = []
	match mode:
		UnitPlacement.Area.BENCH:
			wanted = [bench]
		UnitPlacement.Area.ARENA:
			wanted = [game_area]
		_:
			wanted = [bench, game_area]
	var out: Array[PlayArea] = []
	for area: PlayArea in wanted:
		if area != null and not out.has(area):
			out.append(area)
	return out


## Vùng có lưới hợp lệ không (cảnh báo nếu chưa gán grid).
func _has_grid(area: PlayArea) -> bool:
	if area == null or area.grid == null:
		push_warning("UnitSpawner: co PlayArea chua gan grid -> bo qua.")
		return false
	if area.grid.size.x <= 0 or area.grid.size.y <= 0:
		push_warning("UnitSpawner: %s co grid size = 0 -> bo qua." % area.name)
		return false
	return true


## `tile` có nằm trong lưới và đang trống không.
func _is_tile_free(area: PlayArea, tile: Vector2i, occupied: Callable) -> bool:
	if tile.x < 0 or tile.x >= area.grid.size.x or tile.y < 0 or tile.y >= area.grid.size.y:
		return false
	return not bool(occupied.call(area, tile))


## Ô trống đầu tiên của vùng. Duyệt cùng thứ tự với UnitGrid._ready ((0,0), (0,1)… rồi (1,0)) nên kết quả giống get_first_empty_tile() của lưới thật.
func _first_empty_tile(area: PlayArea, occupied: Callable) -> Vector2i:
	var size := area.grid.size
	for i in size.x:
		for j in size.y:
			var t := Vector2i(i, j)
			if not bool(occupied.call(area, t)):
				return t
	return Vector2i(-1, -1)


## Tạo record + giao cho PlayArea đặt vào ô. `anim` rỗng = theo `initial_anim`.
func _place(stats: UnitStats, area: PlayArea, tile: Vector2i, anim: String, flip: bool) -> UnitRec:
	Trait.ensure_default_traits(stats)
	var rec := UnitRec.new(stats)
	rec.id = _next_id
	_next_id += 1
	rec.anim = anim if anim != "" else initial_anim
	rec.flip = flip
	# Lệch pha ngẫu nhiên cho hiệu ứng viền (giống OutlineHighlighter.randomize_phase).
	rec.phase = randf() * 10.0

	var target := area.get_global_from_tile(tile)
	# Vị trí: để PlayArea quyết định (ghi lưới + trả về đúng tâm ô).
	var placed := area.place_request(rec, target, target)

	if spawn_duration > 0.0:
		# Rơi từ trên xuống: bắt đầu ở trên cao rồi trượt xuống tâm ô.
		rec.pos = placed - Vector2(0.0, spawn_drop_height)
		rec.slide_to(placed, spawn_duration, 0.0)
	else:
		rec.pos = placed

	unit_spawned.emit(rec)
	return rec


# ---------------------------------------------------------------------------
# Gộp unit
# ---------------------------------------------------------------------------
## Tạo UnitCombiner một lần lúc chạy. Không đặt node trong arena.tscn (scene được giữ nguyên); combiner nghe `unit_spawned` và tự gom các record hiện có.
func _setup_combiner() -> void:
	if _combiner != null:
		return
	var field: UnitField = null
	var parent := get_parent()
	if parent != null:
		field = parent.find_child("UnitField", true, false) as UnitField
	_combiner = UnitCombiner.new()
	_combiner.name = "UnitCombiner"
	add_child(_combiner)
	_combiner.setup(self, field)
	_connect_combiner_to_item_shop()


## Bộ gộp unit đang dùng; null nếu chưa tạo.
func get_combiner() -> UnitCombiner:
	return _combiner


## Nối combiner với ItemShopUI để trả trang bị về túi khi gộp.
func _connect_combiner_to_item_shop() -> void:
	if _combiner == null:
		return
	var parent := get_parent()
	var arena := parent.get_parent() if parent != null else null
	var item_shop: ItemShopUI = null
	if arena != null:
		item_shop = arena.find_child("ItemShopUI", true, false) as ItemShopUI
	if item_shop == null and is_inside_tree() and get_tree().current_scene != null:
		item_shop = get_tree().current_scene.find_child("ItemShopUI", true, false) as ItemShopUI
	if item_shop != null:
		_combiner.item_shop_ui = item_shop
		if not _combiner.combined.is_connected(item_shop.on_unit_combined):
			_combiner.combined.connect(item_shop.on_unit_combined)


## Toàn bộ record đang nằm trong các vùng (bench + arena), không gồm con đang kéo. Dùng cho UnitCombiner; trả về bản sao mảng để bên gọi sửa cũng không ảnh hưởng lưới.
func get_all_records() -> Array[UnitRec]:
	var out: Array[UnitRec] = []
	for area: PlayArea in _all_areas():
		if area == null or area.grid == null:
			continue
		for rec: UnitRec in area.grid.get_all_units():
			if rec != null:
				out.append(rec)
	return out


# ---------------------------------------------------------------------------
# Truy vấn lưới (runtime)
# ---------------------------------------------------------------------------
## Ô trong lưới thật đã có unit chưa.
func _grid_occupied(area: PlayArea, tile: Vector2i) -> bool:
	return area.grid != null and area.grid.is_tile_occupied(tile)


## Các vùng record có thể đang nằm (dùng khi thu hồi).
func _all_areas() -> Array[PlayArea]:
	return _areas_for_mode(UnitPlacement.Area.AUTO)


# ---------------------------------------------------------------------------
# Xem trước trong editor
# ---------------------------------------------------------------------------
## Chỉ trong editor/preview: vẽ lại khung lưới và đầu unit xếp sẵn.
func _process(_delta: float) -> void:
	if not Engine.is_editor_hint() and not force_preview:
		return
	if preview_in_editor or force_preview:
		queue_redraw()  # de sua xong 1 dong la thay ngay (khong doi chay game)


## Vẽ khung lưới và đầu từng unit sẽ được xếp (chỉ editor/preview).
func _draw() -> void:
	if not (Engine.is_editor_hint() or force_preview) or not preview_in_editor:
		return
	for area: PlayArea in _all_areas():
		if area == null or area.grid == null:
			continue
		_draw_area(area)
	for e: Dictionary in _simulate():
		_draw_marker(e["area"], e["tile"], e["stats"], e["explicit"])


## Khung lưới của một vùng (+ đường kẻ từng ô).
func _draw_area(area: PlayArea) -> void:
	var rect := _area_rect(area)
	draw_rect(Rect2(to_local(rect.position), rect.size), PREVIEW_AREA_COLOR, false, 1.0)
	if not preview_tile_grid:
		return
	for i in area.grid.size.x + 1:
		var x := rect.position.x + float(i * area.tile_size.x)
		draw_line(to_local(Vector2(x, rect.position.y)), to_local(Vector2(x, rect.end.y)), PREVIEW_TILE_COLOR, 1.0)
	for j in area.grid.size.y + 1:
		var y := rect.position.y + float(j * area.tile_size.y)
		draw_line(to_local(Vector2(rect.position.x, y)), to_local(Vector2(rect.end.x, y)), PREVIEW_TILE_COLOR, 1.0)


## Đầu một unit: khung = vùng bấm chuột của unit đó, màu theo rarity.
func _draw_marker(area: PlayArea, tile: Vector2i, stats: UnitStats, explicit: bool) -> void:
	var center := to_local(_tile_center(area, tile))
	var color := _preview_color(stats)
	if not explicit:
		color.a *= PREVIEW_AUTO_ALPHA
	draw_rect(Rect2(center + PREVIEW_MARK_OFFSET - PREVIEW_MARK_SIZE * 0.5, PREVIEW_MARK_SIZE), color, false, 1.5)
	draw_circle(center, 2.5, color)


## Giả lập việc xếp unit -> danh sách [{area, tile, stats, explicit}] theo đúng thứ tự `_ready` sẽ xếp (xếp tay trước, rồi đến xếp nhanh). Dùng cho _draw.
func _simulate() -> Array:
	_sim_occ = {}
	var rows: Array = []
	for pl: UnitPlacement in initial_placements:
		if pl != null and pl.stats != null:
			rows.append([pl.stats, pl.area, pl.tile, true])
	for stats: UnitStats in initial_units:
		if stats != null:
			rows.append([stats, UnitPlacement.Area.AUTO, Vector2i(-1, -1), false])

	var out: Array = []
	for row: Array in rows:
		var pick := _resolve_placement(row[1], row[2], Callable(self, "_sim_occupied"))
		if pick.is_empty():
			continue
		var area: PlayArea = pick[0]
		var tile: Vector2i = pick[1]
		_sim_mark(area, tile)
		out.append({"area": area, "tile": tile, "stats": row[0], "explicit": row[3]})
	return out


## Ô trong bản giả lập preview đã có unit chưa.
func _sim_occupied(area: PlayArea, tile: Vector2i) -> bool:
	var used: Dictionary = _sim_occ.get(area, {})
	return used.has(tile)


## Đánh dấu một ô đã có unit trong bản giả lập preview.
func _sim_mark(area: PlayArea, tile: Vector2i) -> void:
	var used: Dictionary = _sim_occ.get(area, {})
	used[tile] = true
	_sim_occ[area] = used


## Vùng chữ nhật của lưới theo toạ độ thế giới (giống PlayArea.get_area_rect, nhưng không gọi PlayArea vì script đó không chạy trong editor).
func _area_rect(area: PlayArea) -> Rect2:
	return Rect2(area.grid.global_position, Vector2(area.grid.size) * Vector2(area.tile_size))


## Tâm một ô theo toạ độ thế giới (giống PlayArea.get_global_from_tile).
func _tile_center(area: PlayArea, tile: Vector2i) -> Vector2:
	return area.grid.global_position + Vector2(tile) * Vector2(area.tile_size) + Vector2(area.tile_size) * 0.5


## Màu đầu unit theo rarity (lấy từ bảng PRESETS của OutlineHighlighter cho khớp màu viền lúc hover).
func _preview_color(stats: UnitStats) -> Color:
	if stats == null:
		return Color.WHITE
	var preset: Variant = OutlineHighlighter.PRESETS.get(stats.rarity)
	if preset is Dictionary:
		return (preset as Dictionary).get("color_a", Color.WHITE)
	return Color.WHITE
