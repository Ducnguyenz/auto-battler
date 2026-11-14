@tool
class_name UnitSpawner
extends Node2D
## Sinh unit tu 1 UnitStats: uu tien xep vao bench, het cho thi xep vao arena.
## Dung cho shop / load tran / nut debug / XEP LEVEL BANG TAY.
##
## Sinh ra la 1 UnitRec (DU LIEU), khong phai node: components/unit_field.gd ve
## bang MultiMesh, custom_nodes/unit_mover.gd lo keo/tha. Xem components/unit_rec.gd.
## Du lieu TRAN DAU la BattleUnitData (data/battle/battle_unit_data.gd) — cung la
## RefCounted, khong tao node. `rec.unit` + UnitPool la duong cu, giu lai de test.
##
## [XEP LEVEL BANG TAY]
## Ban bai giang (season1_episode_06) dat unit bang cach keo PREFAB Unit vao scene
## roi chon `stats` trong Inspector (Unit la Area2D @tool). Du an nay khong co node
## Unit, nen tuong duong la: dien `initial_placements` — moi dong = 1 unit, chon
## duoc loai / vung / O / lat hinh / anim. Xem components/unit_placement.gd.
## Muon nhanh chi can "co san may con" thi dung `initial_units` (tu dong lay o
## trong dau tien cua bench, het thi sang arena).
##
## Node nay la @tool: trong EDITOR no ve khung luoi + dau tung con se duoc xep
## (xem _draw) nen nhin la biet minh vua xep gi, khong phai chay game moi thay.
## Ham nay KHONG chay khi o trong editor (xem _ready).
##
## Khac ban bai giang:
##   1. PlayArea extends Node2D + toan hoc tile, khong phai TileMapLayer.
##      Luoi theo doi o nam o `PlayArea.grid` (UnitGrid), KHONG phai `.unit_grid`.
##   2. get_global_from_tile() cua du an tra ve TAM o, nen KHONG tru
##      Arena.HALF_CELL_SIZE nua (tru nua o se lech dung nua o).
##   3. Dat unit qua PlayArea.place_request() — cung 1 cua ma UnitMover dung —
##      nen luoi va vi tri luon khop nhau, khong tu ghi luoi tay.
##
## Cach dung trong scene:
##   - Gan `bench` / `game_area` (PlayArea).
##   - Dien `initial_placements` (dat tay) va/hoac `initial_units` (xep nhanh).
##   - Goi: $UnitSpawner.spawn_unit(knight_stats)

signal unit_spawned(rec: UnitRec)

## Resource mac dinh de tao GameState runtime. Moi arena nhan 1 ban sao rieng,
## tranh 2 scene dung chung phase.
const DEFAULT_GAME_STATE := preload("res://data/battle/game_state.tres")

@export_group("Vung")
## Xep vao day truoc (bench).
@export var bench: PlayArea
## Bench het cho thi xep vao day (arena).
@export var game_area: PlayArea

@export_group("Xep unit co san")
## Bang xep TAY: moi dong 1 unit, chon duoc vung + O cu the (xem unit_placement.gd).
## Day la cach chinh de thiet ke man.
@export var initial_placements: Array[UnitPlacement] = []
## Xep NHANH: lan luot vao o trong dau tien (bench truoc, het cho thi arena).
## Thu tu trong mang = thu tu lay o trong. Dung khi chi can test.
@export var initial_units: Array[UnitStats] = []
## Animation luc moi sinh ("" = "idle"). Dong xep tay co the ghi de rieng.
@export var initial_anim := "idle"

@export_group("Spawn Motion")
## Thoi gian unit roi xuong o (giay). 0 = hien ngay (giong bai giang).
@export_range(0.0, 1.0, 0.01, "suffix:s") var spawn_duration := 0.0
## Do cao bat dau roi xuong (pixel), chi co tac dung khi spawn_duration > 0.
@export_range(0.0, 64.0, 1.0, "suffix:px") var spawn_drop_height := 12.0

@export_group("Tran dau")
## Phase dung chung voi UnitMover. De trong = UnitSpawner tu tao 1 ban sao luc
## chay va gan cho UnitMover (khong can sua arena.tscn).
@export var game_state: GameState
@export var mover: UnitMover
## Noi chua THUC THE that khi tran dau bat dau. De trong = cha cua node nay.

@export var unit_parent: Node
## Pool thuc the that (xem components/unit_pool.gd). Hien tai chua dung.
@export var pool: UnitPool

@export_group("Xem truoc trong editor")
## Ve khung luoi + dau cua tung unit se duoc xep (chi de NHIN, khong anh huong game).
@export var preview_in_editor := true
## Ve them duong ke tung o trong khung luoi.
@export var preview_tile_grid := true

## Vien khung cua 1 vung luoi (khop mau vien ArenaAreaBorder).
const PREVIEW_AREA_COLOR := Color(0.44038647, 0.79954743, 0.55750567, 0.45)
## Duong ke tung o trong khung luoi.
const PREVIEW_TILE_COLOR := Color(0.44038647, 0.79954743, 0.55750567, 0.16)
## Vung bam chuot cua 1 unit (giong UnitField.PICK_SIZE / PICK_OFFSET).
const PREVIEW_MARK_SIZE := Vector2(22, 36)
const PREVIEW_MARK_OFFSET := Vector2(0, -18)
## Mau cho unit "xep nhanh" (initial_units) — nhat hon de phan biet voi xep tay.
const PREVIEW_AUTO_ALPHA := 0.45

var _next_id := 1
## Ep ve xem truoc CA KHI khong o trong editor — chi de test rieng phan ve
## (xem _draw). Luc chay game binh thuong luon false.
var force_preview := false : set = _set_force_preview
## Occupancy GIA LAP cho preview trong editor: PlayArea -> { tile: true }.
## (Luoi that khong chay trong editor vi UnitGrid/PlayArea khong phai @tool.)
var _sim_occ := {}

## Bo gop 3 unit (ep11). Tao luc chay, khong can sua arena.tscn.
var _combiner: UnitCombiner


func _ready() -> void:
	if Engine.is_editor_hint():
		return  # trong editor: chi ve xem truoc, KHONG sinh unit
	_setup_game_state()
	if unit_parent == null:
		unit_parent = get_parent()
	_setup_combiner()
	for pl: UnitPlacement in initial_placements:
		spawn_placement(pl)
	for stats: UnitStats in initial_units:
		spawn_unit(stats)
	set_process(force_preview)


## Tao GameState neu scene chua gan, roi chia se cung resource cho UnitMover.
## Nho vay khong phai sua arena.tscn (scene dang duoc bao ve).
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



## Tao BattleHandler runtime (khong sua arena.tscn). Handler tu tao BattleField
## va lang nghe GameState; UnitSpawner chi noi day du cac tham chieu.
func _setup_battle_handler(parent: Node) -> void:
	if parent == null or get_node_or_null("BattleHandler") != null:
		return
	var handler := BattleHandler.new()
	handler.name = "BattleHandler"
	handler.game_state = game_state
	handler.arena = game_area
	handler.bench_area = bench
	handler.enemy_area = get_node_or_null("../../Fields/EnemyPlayArea") as PlayArea
	# Shop nam tren HUD cung scene; lay cung resource de gioi han unit khop level.
	var shop := get_node_or_null("../../HUD/Shop") as Shop
	if shop != null:
		handler.player_stats = shop.player_stats
		shop.game_state = game_state
		shop.connect_battle_handler(handler)
	# Gan vao chinh spawner: luc _ready, node cha (Units) dang ban them con nen
	# khong the add_child vao parent ngay duoc.
	add_child(handler)


func _is_battling() -> bool:
	return game_state != null and game_state.current_phase == GameState.Phase.BATTLE


## Bat `force_preview` tu test = bat luon _process de ve lai (xem _draw).
func _set_force_preview(value: bool) -> void:
	force_preview = value
	if not is_inside_tree():
		return
	if value:
		set_process(true)
	queue_redraw()


# ---------------------------------------------------------------------------
# Xep unit
# ---------------------------------------------------------------------------
## Sinh 1 unit theo 1 dong trong `initial_placements`.
## Tra ve record vua sinh, hoac null neu dong thieu du lieu / khong con cho.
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


## Sinh 1 unit tu `stats` (auto: bench truoc, het cho thi arena).
## Tra ve record vua sinh, hoac null neu het cho / du lieu sai.
func spawn_unit(stats: UnitStats, anim := "", tier := 1) -> UnitRec:
	if stats == null:
		push_warning("UnitSpawner: UnitStats = null, khong sinh duoc unit.")
		return null
	var pick := _resolve_placement(UnitPlacement.Area.AUTO, Vector2i(-1, -1), Callable(self, "_grid_occupied"))
	if pick.is_empty():
		# Ep14: thong bao cho nguoi choi (khong chi push_warning vao console).
		var tooltip_handler := get_node_or_null("/root/TooltipHandler")
		if tooltip_handler != null:
			tooltip_handler.show_timed_popup("No available space for units!",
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


## Mua tu shop. Bench day nhung mua con nay se du bo 3 -> gop ngay nhu TFT,
## khong can o trong. Cac truong hop khac giu nguyen spawn_unit().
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


## Thu hoi 1 record (ban, gop, bi giet...): bo khoi luoi -> khong con duoc ve.
## Co thuc the that (giai doan tran dau) thi tra node ve pool / xoa han.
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
# Chon o
# ---------------------------------------------------------------------------
## Chon [PlayArea, Vector2i] cho 1 unit. Rong = khong xep duoc.
## `occupied` la ham (area, tile) -> bool: runtime hoi luoi that, preview hoi bang
## gia lap (xem _simulate) — nho vay 2 duong luon giong nhau, sua 1 cho la du.
func _resolve_placement(area_mode: int, tile: Vector2i, occupied: Callable) -> Array:
	for area: PlayArea in _areas_for_mode(area_mode):
		# Dang danh thi khong sinh them unit vao arena. Bench van nhan (shop mua
		# trong tran se xep vao bench, giong bai giang).
		if _is_battling() and game_area != null and area == game_area:
			continue
		if not _has_grid(area):
			continue
		var t := tile
		if t.x < 0 or t.y < 0:
			# Khong chi dinh O -> lay O trong dau tien cua vung.
			t = _first_empty_tile(area, occupied)
			if t.x < 0:
				continue
		elif not _is_tile_free(area, t, occupied):
			# Co chi dinh O nhung O do khong dung duoc -> thu vung ke tiep (AUTO).
			continue
		return [area, t]
	return []


## Vung theo lua chon cua 1 dong xep tay (AUTO = bench truoc, het cho thi arena).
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


func _has_grid(area: PlayArea) -> bool:
	if area == null or area.grid == null:
		push_warning("UnitSpawner: co PlayArea chua gan grid -> bo qua.")
		return false
	if area.grid.size.x <= 0 or area.grid.size.y <= 0:
		push_warning("UnitSpawner: %s co grid size = 0 -> bo qua." % area.name)
		return false
	return true


## `tile` co nam trong luoi va dang trong khong.
func _is_tile_free(area: PlayArea, tile: Vector2i, occupied: Callable) -> bool:
	if tile.x < 0 or tile.x >= area.grid.size.x or tile.y < 0 or tile.y >= area.grid.size.y:
		return false
	return not bool(occupied.call(area, tile))


## O trong dau tien cua vung. Duyet CUNG THU TU voi UnitGrid._ready ((0,0), (0,1)...
## roi (1,0)) nen ket qua giong get_first_empty_tile() cua luoi that.
func _first_empty_tile(area: PlayArea, occupied: Callable) -> Vector2i:
	var size := area.grid.size
	for i in size.x:
		for j in size.y:
			var t := Vector2i(i, j)
			if not bool(occupied.call(area, t)):
				return t
	return Vector2i(-1, -1)


## Tao record + giao cho PlayArea dat vao O. `anim` rong = theo `initial_anim`.
func _place(stats: UnitStats, area: PlayArea, tile: Vector2i, anim: String, flip: bool) -> UnitRec:
	Trait.ensure_default_traits(stats)
	var rec := UnitRec.new(stats)
	rec.id = _next_id
	_next_id += 1
	rec.anim = anim if anim != "" else initial_anim
	rec.flip = flip
	# Lech pha ngau nhien cho hieu ung vien (giong OutlineHighlighter.randomize_phase).
	rec.phase = randf() * 10.0

	var target := area.get_global_from_tile(tile)
	# Vi tri: de PlayArea quyet dinh (ghi luoi + tra ve dung tam O).
	var placed := area.place_request(rec, target, target)

	if spawn_duration > 0.0:
		# Roi tu tren xuong: bat dau o tren cao roi truot xuong tam O.
		rec.pos = placed - Vector2(0.0, spawn_drop_height)
		rec.slide_to(placed, spawn_duration, 0.0)
	else:
		rec.pos = placed

	unit_spawned.emit(rec)
	return rec


# ---------------------------------------------------------------------------
# Gop unit (ep11)
# ---------------------------------------------------------------------------
## Tao UnitCombiner 1 lan luc chay. Khong dat node trong arena.tscn (scene duoc
## giu nguyen); combiner nghe `unit_spawned` va tu gom cac record hien co.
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


func get_combiner() -> UnitCombiner:
	return _combiner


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


## Toan bo record dang nam trong cac vung (bench + arena), khong gom con dang keo.
## Dung cho UnitCombiner; tra ve ban sao mang de ben goi sua cung khong anh huong luoi.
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
# Truy van luoi (runtime)
# ---------------------------------------------------------------------------
func _grid_occupied(area: PlayArea, tile: Vector2i) -> bool:
	return area.grid != null and area.grid.is_tile_occupied(tile)


## Cac vung record co the dang nam (dung khi thu hoi).
func _all_areas() -> Array[PlayArea]:
	return _areas_for_mode(UnitPlacement.Area.AUTO)


# ---------------------------------------------------------------------------
# Xem truoc trong editor
# ---------------------------------------------------------------------------
func _process(_delta: float) -> void:
	if not Engine.is_editor_hint() and not force_preview:
		return
	if preview_in_editor or force_preview:
		queue_redraw()  # de sua xong 1 dong la thay ngay (khong doi chay game)


func _draw() -> void:
	if not (Engine.is_editor_hint() or force_preview) or not preview_in_editor:
		return
	for area: PlayArea in _all_areas():
		if area == null or area.grid == null:
			continue
		_draw_area(area)
	for e: Dictionary in _simulate():
		_draw_marker(e["area"], e["tile"], e["stats"], e["explicit"])


## Khung luoi cua 1 vung (+ duong ke tung O).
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


## Dau 1 unit: khung = VUNG BAM CHUOT cua unit do, mau theo rarity.
func _draw_marker(area: PlayArea, tile: Vector2i, stats: UnitStats, explicit: bool) -> void:
	var center := to_local(_tile_center(area, tile))
	var color := _preview_color(stats)
	if not explicit:
		color.a *= PREVIEW_AUTO_ALPHA
	draw_rect(Rect2(center + PREVIEW_MARK_OFFSET - PREVIEW_MARK_SIZE * 0.5, PREVIEW_MARK_SIZE), color, false, 1.5)
	draw_circle(center, 2.5, color)


## Gia lap viec xep unit -> danh sach [{area, tile, stats, explicit}] theo DUNG thu
## tu `_ready` se xep (xep tay truoc, roi den xep nhanh). Dung cho _draw.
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


func _sim_occupied(area: PlayArea, tile: Vector2i) -> bool:
	var used: Dictionary = _sim_occ.get(area, {})
	return used.has(tile)


func _sim_mark(area: PlayArea, tile: Vector2i) -> void:
	var used: Dictionary = _sim_occ.get(area, {})
	used[tile] = true
	_sim_occ[area] = used


## Vung chu nhat cua luoi theo toa do THE GIOI (giong PlayArea.get_area_rect, nhung
## khong goi PlayArea vi script do khong chay trong editor).
func _area_rect(area: PlayArea) -> Rect2:
	return Rect2(area.grid.global_position, Vector2(area.grid.size) * Vector2(area.tile_size))


## Tam 1 O theo toa do THE GIOI (giong PlayArea.get_global_from_tile).
func _tile_center(area: PlayArea, tile: Vector2i) -> Vector2:
	return area.grid.global_position + Vector2(tile) * Vector2(area.tile_size) + Vector2(area.tile_size) * 0.5


## Mau dau unit theo rarity (lay tu bang PRESETS cua OutlineHighlighter cho khop
## mau vien luc hover).
func _preview_color(stats: UnitStats) -> Color:
	if stats == null:
		return Color.WHITE
	var preset: Variant = OutlineHighlighter.PRESETS.get(stats.rarity)
	if preset is Dictionary:
		return (preset as Dictionary).get("color_a", Color.WHITE)
	return Color.WHITE
