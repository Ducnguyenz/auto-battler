class_name BattleNavigation
extends RefCounted
## Tìm đường cho nhiều unit (2 phe) trên lưới chung — không node, không dùng A* có sẵn.
## Ý tưởng (như TFT chia chỗ đứng): mỗi ô quanh target trong tầm đánh là một slot, mỗi slot chỉ một unit được giữ.
## Mỗi lần tìm đường chỉ chạy một lần BFS từ unit ra toàn lưới rồi chọn cặp (target, slot) gần nhất.
## Slot được claim (claims: ô -> unit) nên hai unit không cùng chạy tới một ô; hết slot của target này thì chuyển target gần nhất.
## Sticky: đang có target thì chỉ đổi khi target mới gần hơn hẳn (STICKY_COST), tránh hai unit đổi target qua lại liên tục.
## `avoid` = ô vừa đi qua: không quay đầu ngay (chống đi tiến-lùi).
## Chế độ (đặt trước khi setup): move_diagonal false = chỉ đi 4 hướng, true = đi 8 hướng nhưng không cắt góc;
## attack_diagonal false = chỉ đánh ô kề 4 hướng, true = đánh cả 8 ô xung quanh.
## Quy ước path: phần tử đầu là ô hiện tại, cuối là slot đích.

const ORTHO: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const DIAG: Array[Vector2i] = [
	Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]

## Một bước khoảng cách = STEP_COST; đổi target phải tiết kiệm ≥ STICKY_COST.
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
## Ô bị cấm tạm thời trong một lần BFS (ô vừa đi qua), -1 = không có.
var _avoid_id := -1


## Gắn lưới chung và chế độ di chuyển/đánh chéo để bắt đầu tìm đường.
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
# Vật cản
# ---------------------------------------------------------------------------
## Nạp vật cản từ occupancy (ô -> unit). Unit `ignore` (chính nó) không tự chặn mình.
func rebuild(occupancy: Dictionary, ignore: BattleUnitData = null) -> void:
	if _w == 0:
		return
	_solid.fill(0)
	for tile: Vector2i in occupancy:
		if occupancy[tile] != ignore:
			_set_solid(tile)


## Ô có đang bị vật cản không (ngoài lưới cũng tính là bị chặn).
func is_solid(tile: Vector2i) -> bool:
	if not _in(tile):
		return true
	return _solid[_id(tile)] != 0


# ---------------------------------------------------------------------------
# Tầm đánh / slot
# ---------------------------------------------------------------------------
## `a` có đánh được `b` không (không tính a == b).
func in_attack_range(a: Vector2i, b: Vector2i, attack_range: int = 1) -> bool:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	if dx == 0 and dy == 0:
		return false
	if attack_diagonal:
		return maxi(dx, dy) <= attack_range
	return dx + dy <= attack_range


## Các ô mà một unit có thể đứng để đánh `center`, gần -> xa, thứ tự cố định.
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
# Chọn (target, slot) + đường
# ---------------------------------------------------------------------------
## Trả về {"target": BattleUnitData, "slot": Vector2i, "path": Array[Vector2i]}
## hoặc {} nếu không có đường tới bất kỳ target nào (unit đứng yên, không đi loạn).
## Gọi rebuild(occupancy, data) trước. `claims`: slot -> unit đang chạy tới đó.
## `anchor_of`: Callable(BattleUnitData) -> Vector2i, ô target đang hướng tới (target đang đi thì là ô đích của nó).
func plan(data: BattleUnitData, units: Array[BattleUnitData], claims: Dictionary,
		anchor_of: Callable, sticky: BattleUnitData = null, attack_range: int = 1,
		avoid: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	if _w == 0 or data == null or not _in(data.tile):
		return {}
	_avoid_id = _id(avoid) if _in(avoid) else -1
	var result := _plan_once(data, units, claims, anchor_of, sticky, attack_range)
	if result.is_empty() and _avoid_id >= 0:
		# Chỉ còn đường quay đầu -> vẫn cho đi (tốt hơn đứng yên mãi).
		_avoid_id = -1
		result = _plan_once(data, units, claims, anchor_of, sticky, attack_range)
	_avoid_id = -1
	return result


## Một lần lập kế hoạch không thử lại khi đường duy nhất bị `avoid` cấm.
func _plan_once(data: BattleUnitData, units: Array[BattleUnitData], claims: Dictionary,
		anchor_of: Callable, sticky: BattleUnitData, attack_range: int) -> Dictionary:
	_flood(data.tile)

	var best_cost := 0x7fffffff
	var best_target: BattleUnitData = null
	var best_slot := Vector2i(-1, -1)

	for other: BattleUnitData in units:
		if other == null or other == data or other.team == data.team:
			continue
		# Unit đã chết không còn là target (BattleHandler sẽ gỡ nó khỏi danh sách ngay sau tick, nhưng sim vẫn phải bỏ qua cho an toàn).
		if other.is_dead():
			continue
		var anchor: Vector2i = anchor_of.call(other)
		var penalty := 0 if other == sticky else STICKY_COST
		for slot: Vector2i in attack_slots(anchor, attack_range):
			var d := _dist[_id(slot)]
			if d < 0:
				continue
			# Slot đang bị unit khác giữ chỗ -> bỏ qua. (Slot có unit đứng đã là vật cản nên _flood không tới được -> d < 0.)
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
## Chạy BFS từ ô `from` ra toàn lưới, ghi khoảng cách vào `_dist`.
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
		var cy := int(cur / float(_w))
		for dir: Vector2i in _dirs:
			var nx := cx + dir.x
			var ny := cy + dir.y
			if nx < 0 or ny < 0 or nx >= _w or ny >= _h:
				continue
			var nid := ny * _w + nx
			if _dist[nid] >= 0 or _solid[nid] != 0 or nid == _avoid_id:
				continue
			# Đi chéo không cắt góc: hai ô kề phải trống.
			if dir.x != 0 and dir.y != 0:
				if _solid[cy * _w + nx] != 0 or _solid[ny * _w + cx] != 0:
					continue
			_dist[nid] = _dist[cur] + 1
			_prev[nid] = cur
			_queue[tail] = nid
			tail += 1


## Dựng đường đi từ ô bắt đầu BFS tới `tile` bằng cách lần ngược `_dist`.
func _path_to(tile: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var cur := _id(tile)
	while cur >= 0:
		out.append(Vector2i(cur % _w, int(cur / float(_w))))
		cur = _prev[cur]
	out.reverse()
	return out


## Ô có nằm trong lưới không.
func _in(tile: Vector2i) -> bool:
	return tile.x >= 0 and tile.y >= 0 and tile.x < _w and tile.y < _h


## Chỉ số mảng phẳng của ô trong lưới.
func _id(tile: Vector2i) -> int:
	return tile.y * _w + tile.x


## Đánh dấu một ô là vật cản (bỏ qua ô ngoài lưới).
func _set_solid(tile: Vector2i) -> void:
	if _in(tile):
		_solid[_id(tile)] = 1
