class_name UnitSpawner
extends Node
## Sinh unit tu 1 UnitStats: uu tien xep vao bench, het cho thi xep vao arena.
## Dung cho shop / load tran / nut debug.
##
## Khac ban bai giang (season1_episode_06) — vi du an nay KHONG dung TileMapLayer:
##   1. PlayArea extends Node2D + toan hoc tile, khong phai TileMapLayer.
##      Luoi theo doi o nam o `PlayArea.grid` (UnitGrid), KHONG phai `.unit_grid`.
##   2. Ban bai giang reparent unit vao chinh UnitGrid. Du an nay KHONG reparent:
##      unit o cung cho voi cac unit dat san trong scene (xem chu thich dau
##      components/unit_mover.gd) -> them vao `unit_parent`.
##   3. get_global_from_tile() cua du an da tra ve TAM o, nen KHONG tru
##      Arena.HALF_CELL_SIZE nua. Tru nua o se lech dung nua o (bench 64px
##      thi lech gap doi arena, va lech ca khi doi tile_size).
##   4. Dat unit qua PlayArea.place_request() — cung 1 cua ma UnitMover dung —
##      nen luoi va vi tri luon khop nhau, khong tu ghi luoi tay.
##
## Cach dung trong scene:
##   - Gan `bench` / `game_area` (PlayArea), `unit_mover` (UnitMover).
##   - Gan `pool` (UnitPool): unit mua ra duoc TAI SU DUNG node cu, khong
##     instantiate/queue_free moi lan. Ban/gop unit -> despawn_unit(unit).
##   - `unit_parent` de trong = cha cua node nay (thuong la goc arena).
##     Chi dung khi KHONG gan pool.
##   - Goi: $UnitSpawner.spawn_unit(knight_stats)

signal unit_spawned(unit: Unit)

const UNIT_SCENE := preload("res://scenes/unit/unit.tscn")

## Xep vao day truoc (bench).
@export var bench: PlayArea
## Bench het cho thi xep vao day (arena).
@export var game_area: PlayArea
## Noi chua unit sinh ra. De trong = cha cua node nay. Chi dung khi khong co pool.
@export var unit_parent: Node
## Can co de unit sinh ra keo/tha duoc nhu unit dat san. De trong = unit dung yen.
@export var unit_mover: UnitMover
## Pool unit: co pool thi unit lay ra tu pool (dung lai node cu + share tai nguyen
## theo loai). Xem components/unit_pool.gd.
@export var pool: UnitPool

@export_group("Spawn Motion")
## Thoi gian unit roi xuong o (giay). 0 = hien ngay (giong bai giang).
@export_range(0.0, 1.0, 0.01, "suffix:s") var spawn_duration := 0.0
## Do cao bat dau roi xuong (pixel), chi co tac dung khi spawn_duration > 0.
@export_range(0.0, 64.0, 1.0, "suffix:px") var spawn_drop_height := 12.0


func _ready() -> void:
	if unit_parent == null:
		unit_parent = get_parent()


## Sinh 1 unit tu `stats`. Tra ve unit vua sinh, hoac null neu het cho / du lieu sai.
func spawn_unit(stats: UnitStats) -> Unit:
	if stats == null:
		push_warning("UnitSpawner: UnitStats = null, khong sinh duoc unit.")
		return null

	var area := _get_first_available_area()
	if area == null:
		# TODO: thay bang popup bao nguoi choi het cho.
		push_warning("UnitSpawner: het cho (bench lan arena deu day) -> khong sinh unit.")
		return null

	var tile := area.grid.get_first_empty_tile()
	if tile.x < 0 or tile.y < 0:
		push_warning("UnitSpawner: %s khong con o trong -> khong sinh unit." % area.name)
		return null

	var target := area.get_global_from_tile(tile)
	var new_unit: Unit
	if pool:
		# Lay tu pool: node cu duoc dung lai, stats/skin/vien duoc gan lai san.
		new_unit = pool.acquire(stats)
	else:
		# Khong co pool: van chay, nhung moi lan sinh la 1 lan instantiate.
		new_unit = UNIT_SCENE.instantiate() as Unit
		unit_parent.add_child(new_unit)
		# Stats phai set SAU khi vao tree: set_stats() await `ready` nen unit ngoai
		# tree se treo, khong bao loi (stats khong duoc ap dung).
		new_unit.stats = stats
	if new_unit == null:
		push_warning("UnitSpawner: khong lay duoc unit (xem canh bao cua UnitPool).")
		return null

	# Vi tri: de PlayArea quyet dinh (ghi luoi + tra ve dung tam o).
	var placed := area.place_request(new_unit, target, target)

	if spawn_duration > 0.0:
		# Roi tu tren xuong: bat dau o tren cao roi truot xuong tam o.
		new_unit.global_position = placed - Vector2(0.0, spawn_drop_height)
		new_unit.glide_to(placed, spawn_duration, 0.0)
	else:
		# glide_to(duration 0) = dat ngay, va unit tu cap nhat lop ve theo hang.
		new_unit.glide_to(placed, 0.0, 0.0)

	if unit_mover:
		unit_mover.setup_unit(new_unit)

	unit_spawned.emit(new_unit)
	return new_unit


## Thu hoi 1 unit (ban, gop, bi giet...): tra o luoi lai + tra unit ve pool
## (co pool) hoac xoa han (khong co pool). Khong dung queue_free khi co pool.
func despawn_unit(unit: Unit) -> void:
	if unit == null:
		return
	if unit_mover:
		unit_mover.forget_unit(unit)
	if pool:
		pool.release(unit)
	else:
		unit.queue_free()


## Vung con o trong dau tien: bench truoc, roi den arena. null = het cho.
func _get_first_available_area() -> PlayArea:
	for area: PlayArea in [bench, game_area]:
		if area != null and _has_free_slot(area):
			return area
	return null


func _has_free_slot(area: PlayArea) -> bool:
	var grid := area.grid
	if grid == null or grid.size.x <= 0 or grid.size.y <= 0:
		push_warning("UnitSpawner: %s chua gan grid (hoac grid size = 0)." % area.name)
		return false
	return not grid.is_grid_full()
