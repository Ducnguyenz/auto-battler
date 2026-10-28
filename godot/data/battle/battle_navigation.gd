class_name BattleNavigation
extends RefCounted
## Tim duong cho NHIEU unit (2 phe) tren luoi chung. Khong node, khong A* built-in.
##
## Y TUONG (giong cach TFT chia cho: moi unit chiem 1 "o dung danh" quanh target):
##   1. Moi o quanh target trong tam danh la 1 SLOT. Moi slot chi 1 unit duoc giu.
##   2. Moi lan tim duong: 1 lan BFS tu unit ra toan luoi (224 o -> re), roi chon
##      cap (target, slot) co khoang cach nho nhat. Khong phai chay 1 A* cho moi
##      cap nen so luong unit tang van re.
##   3. Slot duoc CLAIM (claims: o -> unit) nen 2 unit khong cung chay toi 1 o.
##      Het slot cua target nay -> tu dong chuyen sang target khac gan nhat.
##   4. STICKY: dang co target thi chi doi khi target moi gan hon han (STICKY_COST)
##      -> het kieu 2 unit doi target qua lai moi 0.35s.
##   5. `avoid` = o vua di qua: khong quay dau ngay (chong di tien-lui).
##
## Che do (dat truoc khi setup):
##   move_diagonal   : false = chi di 4 huong (mac dinh). true = di 8 huong,
##                     KHONG cat goc (ca 2 o ke phai trong).
##   attack_diagonal : false = chi danh o ke tren/duoi/trai/phai (cheo KHONG danh).
##                     true  = danh ca 8 o xung quanh.
##
## Quy uoc path: phan tu dau la o hien tai, cuoi la slot dich.

const ORTHO: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const DIAG: Array[Vector2i] = [
	Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]

## 1 buoc khoang cach = STEP_COST; doi target phai tiet kiem >= STICKY_COST.
const STEP_COST := 4
const STICKY_COST := 6

var grid: BattleGrid
var move_diagonal := false
var attack_diagonal := false

var _w := 0
var _h := 0
var _solid := PackedByteArray()
var _dist := PackedInt32Array()
var _prev := PackedInt32Array()
var _queue := PackedInt32Array()
var _dirs: Array[Vector2i] = []
## O bi cam tam thoi trong 1 lan BFS (o vua di qua), -1 = khong co.
var _avoid_id := -1


func setup(p_grid: BattleGrid, p_move_diagonal := false, p_attack_diagonal := false) -> void:
	grid = p_grid
	move_diagonal = p_move_diagonal
	attack_diagonal = p_attack_diagonal
	if grid == null or not grid.is_valid():
		_w = 0
		_h = 0
		return
	_w = grid.size.x
	_h = grid.size.y
	_solid.resize(_w * _h)
	_dist.resize(_w * _h)
	_prev.resize(_w * _h)
	_queue.resize(_w * _h)
	_dirs = ORTHO.duplicate()
	if move_diagonal:
		_dirs.append_array(DIAG)


# ---------------------------------------------------------------------------
# Vat can
# ---------------------------------------------------------------------------
## Nap vat can tu occupancy (o -> unit). Unit `ignore` (chinh no) khong tu chan minh.
func rebuild(occupancy: Dictionary, ignore: BattleUnitData = null) -> void:
	if _w == 0:
		return
	_solid.fill(0)
	for tile: Vector2i in occupancy:
		if occupancy[tile] != ignore:
			_set_solid(tile)


func is_solid(tile: Vector2i) -> bool:
	if not _in(tile):
		return true
	return _solid[_id(tile)] != 0


# ---------------------------------------------------------------------------
# Tam danh / slot
# ---------------------------------------------------------------------------
## `a` co danh duoc `b` khong (khong tinh a == b).
func in_attack_range(a: Vector2i, b: Vector2i, attack_range: int = 1) -> bool:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	if dx == 0 and dy == 0:
		return false
	if attack_diagonal:
		return maxi(dx, dy) <= attack_range
	return dx + dy <= attack_range


## Cac o ma 1 unit co the dung de danh `center`, gan -> xa, thu tu co dinh.
func attack_slots(center: Vector2i, attack_range: int = 1) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for r in range(1, attack_range + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var d := maxi(absi(dx), absi(dy)) if attack_diagonal else absi(dx) + absi(dy)
				if d != r:
					continue
				var t := center + Vector2i(dx, dy)
				if _in(t):
					out.append(t)
	return out


# ---------------------------------------------------------------------------
# Chon (target, slot) + duong
# ---------------------------------------------------------------------------
## Tra ve {"target": BattleUnitData, "slot": Vector2i, "path": Array[Vector2i]}
## hoac {} neu khong co duong toi bat ky target nao (unit dung yen, khong di loan).
##
## Goi rebuild(occupancy, data) TRUOC. `claims`: slot -> unit dang chay toi do.
## `anchor_of`: Callable(BattleUnitData) -> Vector2i, o target dang huong toi
## (target dang di thi la o dich cua no).
func plan(data: BattleUnitData, units: Array[BattleUnitData], claims: Dictionary,
		anchor_of: Callable, sticky: BattleUnitData = null, attack_range: int = 1,
		avoid: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	if _w == 0 or data == null or not _in(data.tile):
		return {}
	_avoid_id = _id(avoid) if _in(avoid) else -1
	var result := _plan_once(data, units, claims, anchor_of, sticky, attack_range)
	if result.is_empty() and _avoid_id >= 0:
		# Chi con duong quay dau -> van cho di (tot hon dung yen mai).
		_avoid_id = -1
		result = _plan_once(data, units, claims, anchor_of, sticky, attack_range)
	_avoid_id = -1
	return result


func _plan_once(data: BattleUnitData, units: Array[BattleUnitData], claims: Dictionary,
		anchor_of: Callable, sticky: BattleUnitData, attack_range: int) -> Dictionary:
	_flood(data.tile)

	var best_cost := 0x7fffffff
	var best_target: BattleUnitData = null
	var best_slot := Vector2i(-1, -1)

	for other: BattleUnitData in units:
		if other == null or other == data or other.team == data.team:
			continue
		# Ep7: unit da chet khong con la target (BattleHandler se go no khoi
		# danh sach ngay sau tick, nhung sim van phai bo qua cho an toan).
		if other.is_dead():
			continue
		var anchor: Vector2i = anchor_of.call(other)
		var penalty := 0 if other == sticky else STICKY_COST
		for slot: Vector2i in attack_slots(anchor, attack_range):
			var d := _dist[_id(slot)]
			if d < 0:
				continue
			# Slot dang bi unit khac giu cho -> bo qua. (Slot co unit dung da la
			# vat can nen _flood khong toi duoc -> d < 0.)
			if slot != data.tile and claims.has(slot) and claims[slot] != data:
				continue
			var cost := d * STEP_COST + penalty
			if cost < best_cost or (cost == best_cost and best_target != null
					and other.id < best_target.id):
				best_cost = cost
				best_target = other
				best_slot = slot

	if best_target == null:
		return {}
	return {"target": best_target, "slot": best_slot, "path": _path_to(best_slot)}


# ---------------------------------------------------------------------------
# BFS
# ---------------------------------------------------------------------------
@warning_ignore("integer_division")
func _flood(from: Vector2i) -> void:
	_dist.fill(-1)
	var head := 0
	var tail := 0
	var start := _id(from)
	_dist[start] = 0
	_prev[start] = -1
	_queue[tail] = start
	tail += 1
	while head < tail:
		var cur := _queue[head]
		head += 1
		var cx := cur % _w
		var cy := cur / _w
		for dir: Vector2i in _dirs:
			var nx := cx + dir.x
			var ny := cy + dir.y
			if nx < 0 or ny < 0 or nx >= _w or ny >= _h:
				continue
			var nid := ny * _w + nx
			if _dist[nid] >= 0 or _solid[nid] != 0 or nid == _avoid_id:
				continue
			# Di cheo khong cat goc: 2 o ke phai trong.
			if dir.x != 0 and dir.y != 0:
				if _solid[cy * _w + nx] != 0 or _solid[ny * _w + cx] != 0:
					continue
			_dist[nid] = _dist[cur] + 1
			_prev[nid] = cur
			_queue[tail] = nid
			tail += 1


@warning_ignore("integer_division")
func _path_to(tile: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var cur := _id(tile)
	while cur >= 0:
		out.append(Vector2i(cur % _w, cur / _w))
		cur = _prev[cur]
	out.reverse()
	return out


func _in(tile: Vector2i) -> bool:
	return tile.x >= 0 and tile.y >= 0 and tile.x < _w and tile.y < _h


func _id(tile: Vector2i) -> int:
	return tile.y * _w + tile.x


func _set_solid(tile: Vector2i) -> void:
	if _in(tile):
		_solid[_id(tile)] = 1
