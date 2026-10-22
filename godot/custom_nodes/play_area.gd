class_name PlayArea
extends Node2D
## Vung luoi dat unit tren arena (khong dung TileMapLayer).
##
## Ly do khong extends TileMapLayer: arena cua minh da DUOC BAKE thanh anh
## (arena_baked.png -> Sprite2D), runtime khong con node TileMapLayer nen
## local_to_map()/map_to_local() khong ton tai. Thay vao do dung toan hoc
## tile thu cong (cung cach Bench dang lam).
##
## Cau truc node "chuan" (dung cho arena):
##   Arena (Node2D)
##   ├─ ArenaUnitGrid (Node2D + unit_grid.gd)  -> theo doi o trong/day
##   └─ ArenaPlayArea (Node2D + play_area.gd)  -> vi tri = goc luoi (0,0 cua o dau)
##        grid = ArenaUnitGrid, tile_size = kich thuoc 1 o (pixel)
##
## PlayArea chi lo toan hoc vi tri + snap; con "o nao trong" thi hoi UnitGrid.

## Kich thuoc 1 o theo pixel. Anh arena cua minh moi o 32x32.
@export var tile_size := Vector2i(32, 32)

## Luoi de theo doi occupancy. Neu null van tinh toan duoc (snap thuan).
@export var grid: UnitGrid

## Vien sang cua vung nay. UnitMover bat khi bat dau keo va tat khi tha/huy
## — xem custom_nodes/unit_mover.gd. De trong cung duoc (khong co vien).
@export var tile_highlighter: TileHighlighter

## Vien bao quanh CA khu (de biet vung nao tha duoc). Cung do UnitMover bat/tat.
@export var area_border: AreaBorder

## Khi 2 vung chong nhau, vung co `priority` cao hon duoc uu tien nhan tha.
@export var priority := 0

## Dau hieu "khong co o" khi tra ve ket qua.
const NO_TILE := Vector2i(-9999, -9999)


func _ready() -> void:
	add_to_group("play_area")


## Goc luoi (o 0,0 goc tren-trai). Lay tu grid.neu co, khong thi lay vi tri cua minh.
## Nhu vay chi can dat `grid` dung vi tri, PlayArea o dau cung dung.
func _origin() -> Vector2:
	return grid.global_position if grid else global_position


## Toa do the gioi -> chi so o (floor vi tri tu goc luoi).
func get_tile_from_global(pos: Vector2) -> Vector2i:
	var o := _origin()
	return Vector2i(
		floori((pos.x - o.x) / float(tile_size.x)),
		floori((pos.y - o.y) / float(tile_size.y)))


## Chi so o -> tam o theo toa do the gioi.
func get_global_from_tile(tile: Vector2i) -> Vector2:
	return _origin() + Vector2(tile) * Vector2(tile_size) + Vector2(tile_size) * 0.5


## Diem dung de chon o — MOT nguon su that cho CA ve vien lan tha:
##   - dang keo 1 unit (group "dragging") -> lay TAM unit do, de o sang trung
##     voi cho unit se ha xuong (khong lech vi offset cho nam chuot).
##   - khong keo -> theo chuot.
func get_pointer_global() -> Vector2:
	if is_inside_tree():
		var dragged := get_tree().get_first_node_in_group("dragging")
		if dragged is Node2D:
			return (dragged as Node2D).global_position
	return get_global_mouse_position()


## O dang duoc tro (theo get_pointer_global).
func get_hovered_tile() -> Vector2i:
	return get_tile_from_global(get_pointer_global())


## O co nam trong luoi khong.
func is_tile_in_bounds(tile: Vector2i) -> bool:
	if grid:
		return tile.x >= 0 and tile.x < grid.size.x \
			and tile.y >= 0 and tile.y < grid.size.y
	return tile.x >= 0 and tile.y >= 0


## Vung chu nhat cua luoi theo toa do the gioi (de biet diem tha co thuoc vung khong).
func get_area_rect() -> Rect2:
	var cells := Vector2(grid.size) if grid else Vector2.ONE
	return Rect2(_origin(), cells * Vector2(tile_size))


## O nay da co unit chua.
func is_tile_occupied(tile: Vector2i) -> bool:
	return grid != null and grid.is_tile_occupied(tile)


## Unit (record) dang o 1 o cua vung nay (null neu trong). Dung de DOI CHO.
func get_unit_at(tile: Vector2i) -> UnitRec:
	if grid:
		return grid.get_unit_at(tile)
	return null


## Dang ky bat dau keo / thu hoi: bo record khoi luoi de tim o moi.
func free_slot_for(rec: UnitRec) -> void:
	_detach(rec)


## Tam go TOAN BO record khoi luoi (van giu record + vi tri) de cat hoan toan
## khoi field / combiner trong luc danh. Dung cho arena khi vao tran.
func detach_units() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if grid == null:
		return out
	for rec: UnitRec in grid.get_all_units():
		if rec == null:
			continue
		out.append({"rec": rec, "tile": rec.tile, "pos": rec.pos})
		grid.remove_unit(rec)
	return out


## Gan lai cac record da tam go. Uu tien dung o cu; neu o da bi chiem (khong
## nen xay ra vi arena bi khoa trong tran) thi lay o trong dau tien.
func restore_units(snapshot: Array[Dictionary]) -> void:
	if grid == null:
		return
	for entry: Dictionary in snapshot:
		var rec := entry.get("rec") as UnitRec
		if rec == null:
			continue
		var tile: Vector2i = entry.get("tile", Vector2i(-1, -1))
		if tile.x < 0 or tile.y < 0 or grid.is_tile_occupied(tile):
			tile = grid.get_first_empty_tile()
			if tile.x < 0:
				continue
		grid.add_unit(tile, rec)
		rec.area = self
		rec.pos = entry.get("pos", rec.pos)


## Yeu cua dat 1 record. Tra ve vi tri record PHAI dung.
##   - tha TRONG luoi    -> snap vao o (uu tien o trong gan nay)
##   - tha NGOAI luoi    -> giu nguyen vi tri thay (tu do)
##   - luoi day          -> tro ve `fallback` (vi tri cu khi keo)
func place_request(rec: UnitRec, drop_pos: Vector2, fallback: Vector2) -> Vector2:
	if rec == null:
		return drop_pos

	# 1) tha ngoai luoi: bo dang ky (neu co), dung tu do
	if not is_tile_in_bounds(get_tile_from_global(drop_pos)):
		_detach(rec)
		return drop_pos

	if grid == null:
		return drop_pos

	# 2) tha trong luoi: chon o trong gan nay
	var tile := get_tile_from_global(drop_pos)
	if grid.is_tile_occupied(tile):
		tile = _nearest_empty_tile(drop_pos)
		if tile == NO_TILE:
			_detach(rec)
			return fallback

	grid.remove_unit(rec)      # don o cu truoc (an toan ca khi goi lai lien tuc)
	grid.add_unit(tile, rec)
	rec.area = self
	return get_global_from_tile(tile)


## Bo record khoi luoi cua vung nay (khong dung toa do).
func _detach(rec: UnitRec) -> void:
	if rec == null:
		return
	if grid:
		grid.remove_unit(rec)
	if rec.area == self:
		rec.area = null
	rec.tile = Vector2i(-1, -1)


## O trong gan nhat voi 1 diem (khong tinh o hien tai cua unit).
func _nearest_empty_tile(near_pos: Vector2) -> Vector2i:
	var best := NO_TILE
	var best_d := INF
	for t: Vector2i in grid.units:
		if grid.is_tile_occupied(t):
			continue
		var d := get_global_from_tile(t).distance_squared_to(near_pos)
		if d < best_d:
			best_d = d
			best = t
	return best
