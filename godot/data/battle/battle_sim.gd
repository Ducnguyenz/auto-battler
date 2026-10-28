class_name BattleSim
extends RefCounted
## Tick tran o muc DU LIEU: chon target, chon slot dung danh, di chuyen, doi anim.
##
## KHONG tao node cho unit. Moi thu nam trong BattleUnitData; BattleField chi
## doc lai pos/anim de ve MultiMesh.
##
## Ep5 (data-only): thay FiniteStateMachine + State node cua khoa hoc bang field
## `state` tren BattleUnitData voi 4 trang thai IDLE / CHASE / STUCK /
## AUTO_ATTACK. Chuyen trang thai do sim quyet dinh, moi lan doi deu ghi action
## "state" vao log. AUTO_ATTACK moi la placeholder: dem + log "attack", CHUA tru
## HP (damage se lam o episode sau).
##
## Ep6 (data-only): bo chi so tran cua UnitStats (max_health / max_mana /
## starting_mana / attack_damage / attack_speed / attack_range) duoc dua vao sim:
##   - DetectRange (Area2D ban kinh = attack_range) -> attack_range_of(): tam
##     danh tinh theo O, BattleNavigation dung no de chon slot dung danh.
##   - TargetFinder (chon target gan nhat trong group doi phuong) -> plan BFS
##     chon target gan nhat theo chi phi duong di; _enemy_in_range() chon target
##     gan nhat trong tam danh.
##   - attack_speed -> attack_interval_of(): thoi gian giua 2 don.
##   - attack_damage -> di kem action "attack" (HitBox.damage cua khoa hoc).
##   - HitBox/HurtBox: apply_damage() la dau nhan sat thuong (BattleUnitData.
##     take_damage), ghi action "hurt"/"death". Ep6 CHUA noi don danh vao
##     apply_damage (ep7 moi noi), nen HP chua bi tru khi danh.
##
## Cac action (move / target / arrive / state / attack) duoc gom vao
## pending_actions de BattleLog ghi ra JSONL. Khi log tat, mang nay van duoc day
## nhung khong ghi file.
##
## CHONG DI LOAN (di tien-lui, doi huong lien tuc):
##   - Moi unit "cam" 1 plan: (target, slot, path). Chi tim lai khi plan hong
##     (slot bi nguoi khac chiem, target di xa, bi chan lau), khong tim moi tick.
##   - Slot duoc CLAIM: 2 unit khong cung chay toi 1 o; het slot -> doi target.
##   - Target STICKY (xem BattleNavigation.STICKY_COST).
##   - Khong quay lai o vua roi, tru khi khong con duong nao khac.
##   - Bi chan thi DOI 0.25s roi moi tim duong vong, khong lach qua lach lai.
##   - Thu tu cap nhat unit xoay vong moi tick -> khong phe/hang nao luon duoc di truoc.

const MOVE_TILES_PER_SEC := 3.0
## Bi unit khac chan lien tuc bao lau thi moi tim duong vong.
const BLOCKED_REPLAN_SECONDS := 0.25
## Khong co duong toi ai: bao lau thu lai.
const NO_PATH_RETRY_SECONDS := 0.4
## Tam danh mac dinh (so o) khi unit khong co stats. Unit binh thuong lay tu
## UnitStats.attack_range (xem attack_range_of()).
const ATTACK_RANGE := 1
## Nhip danh mac dinh (giay) khi unit khong co stats. Unit binh thuong lay tu
## UnitStats.attack_speed (xem attack_interval_of()).
const ATTACK_INTERVAL := 0.8
## Ten animation danh (ten goi tat; UnitSkin.ALIASES doi ra anim that cua sheet).
const ATTACK_ANIM := "attack"

## false = di 4 huong; true = di 8 huong (khong cat goc).
const MOVE_DIAGONAL := false
## false = chi danh o ke (tren/duoi/trai/phai), cheo KHONG danh; true = ca 8 o.
const ATTACK_DIAGONAL := false

var grid: BattleGrid
var nav := BattleNavigation.new()
var units: Array[BattleUnitData] = []
var running := false
var time := 0.0
## Cac action phat sinh tu lan consume_actions() truoc.
var pending_actions: Array[Dictionary] = []

## o -> unit dang chiem (gom o hien tai + o dang di toi). Dung lai moi tick.
var _occ: Dictionary = {}
## slot dung danh -> unit dang chay toi / dung o do.
var _claims: Dictionary = {}
## unit -> slot dich hien tai.
var _goal: Dictionary = {}
## unit -> o vua roi (de khong quay dau).
var _last_tile: Dictionary = {}
## unit -> thoi diem bat dau bi chan.
var _blocked_since: Dictionary = {}
## unit -> khong tim lai truoc thoi diem nay (khi khong co duong).
var _retry_at: Dictionary = {}
## Tap unit hop le (tra cuu nhanh thay cho units.has()).
var _alive: Dictionary = {}
var _rr := 0


func setup(p_grid: BattleGrid, p_units: Array[BattleUnitData]) -> void:
	grid = p_grid
	nav.setup(grid, MOVE_DIAGONAL, ATTACK_DIAGONAL)
	units.clear()
	units.append_array(p_units)
	time = 0.0
	pending_actions.clear()
	_clear_plans()
	if grid == null or not grid.is_valid():
		running = false
		return
	for data: BattleUnitData in units:
		if data == null:
			continue
		if not grid.is_in_bounds(data.tile):
			data.tile = grid.to_tile(data.pos)
		data.home_tile = data.tile
		data.pos = grid.to_world(data.tile)
		data.moving = false
		data.move_tile = data.tile
		data.move_t = 0.0
		data.move_duration = 0.0
		data.path.clear()
		data.target = null
		data.anim = "idle"
		data.state = BattleUnitData.State.IDLE
		data.state_time = 0.0
		data.attack_cooldown = 0.0
		data.attack_count = 0
		data.attack_anim_left = 0.0
		if data.speed_tiles <= 0.0:
			data.speed_tiles = MOVE_TILES_PER_SEC
	_rebuild_alive()
	running = true


## Cap nhat danh sach khi 1 phe bi xoa / khi tran ket thuc. Khong snap lai vi
## unit dang o giua 2 o.
func set_units(p_units: Array[BattleUnitData]) -> void:
	units.clear()
	units.append_array(p_units)
	_clear_plans()
	if grid == null or not grid.is_valid():
		running = false
		return
	for data: BattleUnitData in units:
		if data == null:
			continue
		if not grid.is_in_bounds(data.tile):
			data.tile = grid.to_tile(data.pos)
		data.target = null
		data.path.clear()
		if data.moving:
			data.moving = false
			data.pos = grid.to_world(data.tile)
			data.anim = "idle"
	_rebuild_alive()
	running = true


func stop() -> void:
	running = false
	for data: BattleUnitData in units:
		if data != null:
			data.moving = false
			data.anim = "idle"
			data.attack_anim_left = 0.0


func tick(delta: float) -> void:
	if not running or grid == null or not grid.is_valid():
		return
	time += delta

	# 0) Dong ho trang thai + cooldown danh + animation danh (attack placeholder).
	for data: BattleUnitData in units:
		if data == null:
			continue
		data.state_time += delta
		if data.attack_cooldown > 0.0:
			data.attack_cooldown = maxf(0.0, data.attack_cooldown - delta)
		if data.attack_anim_left > 0.0:
			data.attack_anim_left = maxf(0.0, data.attack_anim_left - delta)
			if data.attack_anim_left <= 0.0 and data.anim == ATTACK_ANIM:
				data.anim = "idle"

	# 1) Tien cac unit dang di. Chi doi tile khi toi noi.
	for data: BattleUnitData in units:
		if data == null or not data.moving:
			continue
		if data.tick_move(delta):
			_last_tile[data] = data.move_from_tile
			# path[0] la o vua roi -> bo, path[0] moi = o hien tai.
			if not data.path.is_empty() and data.path[0] == data.move_from_tile:
				data.path.remove_at(0)
			data.anim = "idle"
			_add_action("arrive", data, data.move_from_tile, data.move_tile)

	# 2) Chiem cho lai tu dau tick (unit vua toi noi da doi o).
	_rebuild_occupancy()

	# 3) Unit dung yen: giu / theo plan / tim plan moi. Xoay vong thu tu cho cong bang.
	var n := units.size()
	if n == 0:
		return
	_rr = (_rr + 1) % n
	for i in n:
		var data := units[(i + _rr) % n]
		if data == null or data.moving:
			continue
		_update_idle_unit(data)


func consume_actions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append_array(pending_actions)
	pending_actions.clear()
	return out


## Ep6: dau nhan sat thuong (HitBox -> HurtBox, data-only). Tru HP target qua
## BattleUnitData.take_damage() va ghi action "hurt" / "death" ra log.
##
## Don danh ep6 CHUA goi ham nay (ep7 moi noi HitBox vao attack), nhung API da
## san de episode sau chi phai them 1 dong trong _hold().
func apply_damage(source: BattleUnitData, target: BattleUnitData,
		amount: float) -> float:
	if target == null or not _alive.has(target) or target.is_dead():
		return 0.0
	var dealt := target.take_damage(amount)
	if dealt <= 0.0:
		return 0.0
	pending_actions.append({
		"type": "hurt",
		"t": snappedf(time, 0.001),
		"unit": source.id if source != null else -1,
		"target": target.id,
		"damage": snappedf(dealt, 0.01),
		"hp": snappedf(target.hp, 0.01),
		"hp_max": target.hp_max,
	})
	if target.is_dead():
		pending_actions.append({
			"type": "death",
			"t": snappedf(time, 0.001),
			"unit": target.id,
			"target": target.id,
			"tile": [target.tile.x, target.tile.y],
		})
	return dealt


# ---------------------------------------------------------------------------
# Quyet dinh cua 1 unit dang dung yen
# ---------------------------------------------------------------------------
func _update_idle_unit(data: BattleUnitData) -> void:
	var rng := attack_range_of(data)

	# 1) Da trong tam danh cua target hien tai -> dung lai va danh.
	if _is_valid_target(data, data.target) \
			and nav.in_attack_range(data.tile, data.target.tile, rng):
		_hold(data)
		return

	# 2) Co ke dich nao khac dang o trong tam danh -> danh luon, khong can di.
	var adjacent := _enemy_in_range(data, rng)
	if adjacent != null:
		_set_target(data, adjacent)
		_hold(data)
		return

	# 3) Dang co plan hop le -> di tiep.
	if _follow_plan(data, rng):
		return

	# 4) Plan hong / chua co -> tim lai (co gian cach khi khong co duong).
	if time < float(_retry_at.get(data, 0.0)):
		_enter_state(data, BattleUnitData.State.IDLE)
		data.anim = "idle"
		return
	_replan(data, rng)


## Tim (target, slot, path) moi.
func _replan(data: BattleUnitData, rng: int) -> void:
	_release(data)
	nav.rebuild(_occ, data)
	var avoid: Vector2i = _last_tile.get(data, Vector2i(-1, -1))
	var plan := nav.plan(data, units, _claims, Callable(self, "_anchor_of"),
		data.target, rng, avoid)
	if plan.is_empty():
		data.path.clear()
		data.anim = "idle"
		_enter_state(data, BattleUnitData.State.IDLE)
		_retry_at[data] = time + NO_PATH_RETRY_SECONDS
		return

	_retry_at.erase(data)
	_blocked_since.erase(data)
	_set_target(data, plan["target"])
	var slot: Vector2i = plan["slot"]
	_claims[slot] = data
	_goal[data] = slot
	data.path = plan["path"]
	_enter_state(data, BattleUnitData.State.CHASE)
	if not _follow_plan(data, rng):
		if data.state == BattleUnitData.State.CHASE:
			_enter_state(data, BattleUnitData.State.IDLE)
		data.anim = "idle"


## Di tiep theo path da cam. Tra ve false khi plan khong con dung (can tim lai).
func _follow_plan(data: BattleUnitData, rng: int) -> bool:
	if not _goal.has(data):
		return false
	var slot: Vector2i = _goal[data]
	var target := data.target
	if not _is_valid_target(data, target) or _claims.get(slot) != data:
		return false
	# Target da di xa khoi slot -> slot khong con danh duoc target nua.
	if not nav.in_attack_range(slot, _anchor_of(target), rng):
		return false
	if data.path.size() < 2:
		# Dang dung ngay tai slot, doi target toi (target co the dang di toi o
		# do). Khong coi la plan hong de khoi BFS lai moi tick.
		data.anim = "idle"
		return not data.path.is_empty() and data.path[0] == data.tile
	if data.path[0] != data.tile:
		return false

	var next_tile := data.path[1]
	if _step_blocked(data, next_tile):
		if not _blocked_since.has(data):
			_blocked_since[data] = time
		if time - float(_blocked_since[data]) >= BLOCKED_REPLAN_SECONDS:
			_blocked_since.erase(data)
			_enter_state(data, BattleUnitData.State.STUCK)
			return false
		_enter_state(data, BattleUnitData.State.STUCK)
		data.anim = "idle"
		return true   # doi 1 chut, chua tim duong vong

	_blocked_since.erase(data)
	_start_move(data, next_tile)
	return true


## O ke tiep dang co unit khac (hoac di cheo bi ket goc).
func _step_blocked(data: BattleUnitData, next_tile: Vector2i) -> bool:
	if not grid.is_in_bounds(next_tile):
		return true
	var holder: Variant = _occ.get(next_tile)
	if holder != null and holder != data:
		return true
	var step := next_tile - data.tile
	if step.x != 0 and step.y != 0:
		for side: Vector2i in [Vector2i(next_tile.x, data.tile.y), Vector2i(data.tile.x, next_tile.y)]:
			var h: Variant = _occ.get(side)
			if h != null and h != data:
				return true
	return false


func _start_move(data: BattleUnitData, next_tile: Vector2i) -> void:
	var speed := maxf(data.speed_tiles, 0.1)
	data.attack_anim_left = 0.0
	data.start_move(next_tile, grid.to_world(next_tile), 1.0 / speed)
	_face_move(data, next_tile)
	data.anim = "run"
	_enter_state(data, BattleUnitData.State.CHASE)
	_occ[next_tile] = data
	_add_action("move", data, data.tile, next_tile)


## Huong mat: uu tien quay ve phia target de khong quay lung khi phai vong
## duong; khong co target thi quay theo huong buoc di.
func _face_move(data: BattleUnitData, next_tile: Vector2i) -> void:
	if data.target != null and data.target.tile.x != data.tile.x:
		data.flip = data.target.tile.x < data.tile.x
		return
	if next_tile.x < data.tile.x:
		data.flip = true
	elif next_tile.x > data.tile.x:
		data.flip = false


## Dung yen o cho hien tai de danh: nha slot da claim, bo path, danh neu het
## cooldown. Ep6: nhip danh + damage lay tu UnitStats; damage chi nam trong
## action "attack" (HitBox.damage), CHUA tru HP target (ep7 moi noi HurtBox).
func _hold(data: BattleUnitData) -> void:
	_release(data)
	_blocked_since.erase(data)
	_last_tile.erase(data)
	data.path.clear()
	# Dang giua don danh thi giu nguyen anim "attack"; con lai thi ve idle.
	if data.attack_anim_left <= 0.0:
		data.anim = "idle"
	_enter_state(data, BattleUnitData.State.AUTO_ATTACK)
	if data.attack_cooldown > 0.0:
		return
	data.attack_cooldown = attack_interval_of(data)
	data.attack_count += 1
	data.attack_anim_left = attack_anim_seconds()
	data.anim = ATTACK_ANIM
	_add_action("attack", data, data.tile,
		data.target.tile if data.target != null else data.tile, {
			"damage": attack_damage_of(data),
			"range": attack_range_of(data),
		})


## Do dai animation danh (giay): so frame cua anim trong sheet / fps mac dinh.
## Dung de biet khi nao tra unit ve "idle" (nen animation danh la one-shot).
static func attack_anim_seconds() -> float:
	var anim := UnitSkin.resolve_anim(ATTACK_ANIM)
	if not UnitSkin.ANIMS.has(anim):
		return 0.0
	return float(UnitSkin.ANIMS[anim][1]) / UnitSkin.DEFAULT_FPS


# ---------------------------------------------------------------------------
# Target / claim
# ---------------------------------------------------------------------------
func _set_target(data: BattleUnitData, target: BattleUnitData) -> void:
	if data.target == target:
		return
	data.target = target
	if target != null:
		_add_action("target", data, data.tile, target.tile)


## Doi trang thai AI (data-only). Moi lan doi ghi 1 action "state" de debug /
## train tu log, thay cho FiniteStateMachine node cua khoa hoc ep5.
func _enter_state(data: BattleUnitData, new_state: int) -> void:
	if data == null or data.state == new_state:
		return
	var from_name := data.state_name()
	data.state = new_state
	data.state_time = 0.0
	pending_actions.append({
		"type": "state",
		"t": snappedf(time, 0.001),
		"unit": data.id,
		"from": from_name,
		"to": data.state_name(),
		"target": data.target.id if data.target != null else -1,
	})


func _is_valid_target(data: BattleUnitData, target: BattleUnitData) -> bool:
	return target != null and _alive.has(target) and target.team != data.team


## Target gan nhat (theo so o) dang o trong tam danh. Tuong duong
## TargetFinder._set_target cua khoa hoc (nearest), nhung tinh tren luoi va
## khong can group/Area2D. Hoa thi lay id nho hon de on dinh.
func _enemy_in_range(data: BattleUnitData, rng: int) -> BattleUnitData:
	var best: BattleUnitData = null
	var best_dist := 0
	for other: BattleUnitData in units:
		if other == null or other == data or other.team == data.team:
			continue
		if not nav.in_attack_range(data.tile, other.tile, rng):
			continue
		var d := _tile_distance(data.tile, other.tile)
		if best == null or d < best_dist \
				or (d == best_dist and other.id < best.id):
			best = other
			best_dist = d
	return best


## Khoang cach tren luoi theo cung cach BattleNavigation.in_attack_range do.
func _tile_distance(a: Vector2i, b: Vector2i) -> int:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	if ATTACK_DIAGONAL:
		return maxi(dx, dy)
	return dx + dy


## O target dang huong toi: dang di thi la o dich, khong thi la o hien tai.
## Dung o dich (khong phai o hien tai) de 2 unit doi dau khong duoi vong tron
## quanh nhau; unit se don vao cho target sap toi.
func _anchor_of(unit: BattleUnitData) -> Vector2i:
	return unit.move_tile if unit.moving else unit.tile


func _release(data: BattleUnitData) -> void:
	if _goal.has(data):
		var slot: Vector2i = _goal[data]
		if _claims.get(slot) == data:
			_claims.erase(slot)
		_goal.erase(data)


# ---------------------------------------------------------------------------
# Chi so tran cua 1 unit (DetectRange / attack_speed / HitBox.damage = ep6)
# ---------------------------------------------------------------------------
## Tam danh theo so O (DetectRange cua khoa hoc co ban kinh
## base_range_size * stats.attack_range). Unit khong co stats -> ATTACK_RANGE.
func attack_range_of(data: BattleUnitData) -> int:
	if data == null or data.stats == null:
		return ATTACK_RANGE
	return clampi(data.stats.attack_range, 1, UnitStats.MAX_ATTACK_RANGE)


## Thoi gian giua 2 don (giay) = 1 / attack_speed. Unit khong co stats ->
## ATTACK_INTERVAL.
func attack_interval_of(data: BattleUnitData) -> float:
	if data == null or data.stats == null:
		return ATTACK_INTERVAL
	return maxf(data.stats.get_time_between_attacks(), 0.01)


## Sat thuong 1 don theo tier (HitBox.damage cua khoa hoc). 0 khi thieu stats.
func attack_damage_of(data: BattleUnitData) -> int:
	if data == null or data.stats == null:
		return 0
	return data.stats.get_attack_damage()


# ---------------------------------------------------------------------------
# Trang thai chung
# ---------------------------------------------------------------------------
func _rebuild_occupancy() -> void:
	_occ.clear()
	for data: BattleUnitData in units:
		if data == null:
			continue
		_occ[data.tile] = data
		if data.moving:
			_occ[data.move_tile] = data


func _rebuild_alive() -> void:
	_alive.clear()
	for data: BattleUnitData in units:
		if data != null:
			_alive[data] = true
	# Unit da bi go khoi tran (chet / doi phe) khong duoc giu slot nua, neu khong
	# cac unit khac se khong bao gio chon duoc slot do.
	for slot: Vector2i in _claims.keys():
		if not _alive.has(_claims[slot]):
			_claims.erase(slot)


func _clear_plans() -> void:
	_occ.clear()
	_claims.clear()
	_goal.clear()
	_last_tile.clear()
	_blocked_since.clear()
	_retry_at.clear()
	_alive.clear()
	_rr = 0


func _add_action(kind: String, data: BattleUnitData, from_tile: Vector2i,
		to_tile: Vector2i, extra: Dictionary = {}) -> void:
	if data == null:
		return
	var action := {
		"type": kind,
		"t": snappedf(time, 0.001),
		"unit": data.id,
		"from": [from_tile.x, from_tile.y],
		"to": [to_tile.x, to_tile.y],
		"target": data.target.id if data.target != null else -1,
	}
	action.merge(extra, true)
	pending_actions.append(action)
