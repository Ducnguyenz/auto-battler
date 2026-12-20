class_name BattleSim
extends RefCounted
## Tick trận ở mức dữ liệu: chọn target, chọn slot đứng đánh, di chuyển, đổi anim.
## Không tạo node cho unit. Mọi thứ nằm trong BattleUnitData; BattleField chỉ đọc lại pos/anim để vẽ MultiMesh.
## Trạng thái AI (`state` trên BattleUnitData): IDLE (chưa có target/đang chờ thử lại), CHASE (đang đi tới slot quanh target), STUCK (bước tiếp bị chắn), AUTO_ATTACK (đang đứng trong tầm đánh). Mỗi lần đổi state đều ghi action "state" vào log.
## Chỉ số trận lấy từ UnitStats (max_health/mana/attack_damage/attack_speed/attack_range): tầm đánh tính theo ô, target chọn theo chi phí đường đi BFS; địch gần nhất trong tầm thì đánh ngay không cần đi.
##
## Đòn đánh cận chiến hẹn giờ trúng qua `attack_hit_left` (hitbox bắt giữa animation) rồi mới trừ HP qua apply_damage(); HP về 0 thì chết và ghi action "death". Mana cộng sau mỗi đòn trúng (MANA_PER_ATTACK).
## Vết chém melee mô tả bằng `attack_fx_*` trên BattleUnitData để BattleField vẽ bằng MultiMesh, không spawn scene/Area2D.
##
## Đòn đánh xa bắn ngay một viên đạn (BattleProjectile) từ `_spawn_projectile()`, sát thương + mana chỉ tính khi đạn tới điểm nhắm; đạn không va chạm vật lý nên chỉ trúng target đã nhắm, target chết trước khi đạn tới nơi thì trượt.
## Animation đánh (`attack_anim`) và âm thanh mỗi đòn lấy từ UnitStats nên khớp với loại đạn.
##
## Kỹ năng chủ động: mana đầy -> State.CAST trong sim, dùng animation cast rồi hết `cast_hit_left` thì _execute_ability(), với 3 kiểu PIERCING_ARROW (đạn xuyên mọi địch trên đường, mỗi unit một lần), ORB_VOLLEY (triệu hồi N cầu xoay quanh người bắn rồi bắn ra, mỗi cầu nhắm một địch), CLEAVE (chém N ô thẳng trước mặt, sát thương + đẩy lùi 1 ô).
## Hình ảnh kỹ năng vẫn là dữ liệu: đạn dùng chung lớp MultiMesh; vết chém là BattleAbilityFx (1 lớp MultiMesh/texture), không spawn Node2D/Area2D.
## Action mới: "cast" (bắt đầu), "ability" (phát hiệu ứng), "ability_hit" (một địch trúng đòn), "knockback" (bị đẩy lùi).

## Các action (move/target/arrive/state/attack/shoot/projectile_hit/projectile_miss/cast/ability/ability_hit/knockback/hurt/death) được gom vào pending_actions để BattleLog ghi ra JSONL. Khi log tắt mảng này vẫn được đẩy nhưng không ghi file.
## Chống đi loạn (đi tiến-lùi, đổi hướng liên tục):
##   - Mỗi unit "cầm" 1 plan: (target, slot, path). Chỉ tìm lại khi plan hỏng (slot bị người khác chiếm, target đi xa, bị chặn lâu), không tìm mỗi tick.
##   - Slot được CLAIM: 2 unit không cùng chạy tới 1 ô; hết slot -> đổi target.
##   - Target dính (sticky, xem BattleNavigation.STICKY_COST).
##   - Không quay lại ô vừa rồi, trừ khi không còn đường nào khác.
##   - Bị chặn thì đợi 0.25s rồi mới tìm đường vòng, không lách qua lách lại.
##   - Thứ tự cập nhật unit xoay vòng mỗi tick -> không phe/hàng nào luôn được đi trước.

const MOVE_TILES_PER_SEC := 3.0
## Bị unit khác chặn liên tục bao lâu thì mới tìm đường vòng.
const BLOCKED_REPLAN_SECONDS := 0.25
## Không có đường tới ai: bao lâu thử lại.
const NO_PATH_RETRY_SECONDS := 0.4
## Tầm đánh mặc định (số ô) khi unit không có stats. Unit bình thường lấy từ UnitStats.attack_range (xem attack_range_of()).
const ATTACK_RANGE := 1
## Nhịp đánh mặc định (giây) khi unit không có stats. Unit bình thường lấy từ UnitStats.attack_speed (xem attack_interval_of()).
const ATTACK_INTERVAL := 0.8
## Tên animation đánh (tên gọi tắt; UnitSkin.ALIASES đổi ra anim thật của sheet).
const ATTACK_ANIM := "attack"
## Đòn đánh trúng ở mốc nào của animation (0..1). Ở đây animation đánh của sheet dài 0.6s -> trúng ~0.3s.
const ATTACK_HIT_RATIO := 0.5
## Chặn dưới/trần cho mốc trúng (giây), tránh delay = 0 hoặc dài bất thường.
const ATTACK_HIT_MIN := 0.05
const ATTACK_HIT_MAX := 0.4
## Độ dài vết chém melee (giây) khi vẽ bằng MultiMesh.
const ATTACK_FX_SECONDS := 0.22
## Vị trí bắn đạn so với chân unit (pixel màn hình), ngang ngực. Đẩy thêm một đoạn về phía trước để đạn không bắt đầu trong người.
const PROJECTILE_SPAWN_OFFSET := Vector2(0, -20)
const PROJECTILE_SPAWN_FORWARD := 10.0
## Kỹ năng kích hoạt hiệu ứng ở mốc nào của animation cast (0..1).
const CAST_HIT_RATIO := 0.45
## Chặn dưới/trần cho thời gian cast (giây) để tick không bị 0.
const CAST_MIN := 0.25
const CAST_MAX := 1.2

## false = đi 4 hướng; true = đi 8 hướng (không cắt góc).
const MOVE_DIAGONAL := true
## false = chỉ đánh ô kề (trên/dưới/trái/phải), chéo không đánh; true = cả 8 ô.
const ATTACK_DIAGONAL := true

var grid: BattleGrid
var nav := BattleNavigation.new()
var units: Array[BattleUnitData] = []
var running := false
var time := 0.0
## Các action phát sinh từ lần consume_actions() trước.
var pending_actions: Array[Dictionary] = []

## Viên đạn đang bay (data-only). BattleField vẽ MultiMesh, BattleHandler truyền mảng này sang field mỗi frame. Đạn đã trúng/trượt bị gỡ ngay.
var projectiles: Array[BattleProjectile] = []
var _projectile_seq := 0

## Hiệu ứng hình ảnh của kỹ năng (vết chém...). Cùng data-only: sim tick, BattleField vẽ MultiMesh, hết thời gian thì gỡ.
var ability_fx: Array[BattleAbilityFx] = []
var _fx_seq := 0

## ô -> unit đang chiếm (gồm ô hiện tại + ô đang đi tới). Dựng lại mỗi tick.
var _occ: Dictionary = {}
## slot đứng đánh -> unit đang chạy tới / đứng ở đó.
var _claims: Dictionary = {}
## unit -> slot đích hiện tại.
var _goal: Dictionary = {}
## unit -> ô vừa rời (để không quay đầu).
var _last_tile: Dictionary = {}
## unit -> thời điểm bắt đầu bị chặn.
var _blocked_since: Dictionary = {}
## unit -> không tìm lại trước thời điểm này (khi không có đường).
var _retry_at: Dictionary = {}
## Tập unit hợp lệ (tra cứu nhanh thay cho units.has()).
var _alive: Dictionary = {}
var _rr := 0


## Gắn lưới và danh sách unit cho trận; dựng điều hướng và chiếm chỗ ban đầu.
func setup(p_grid: BattleGrid, p_units: Array[BattleUnitData]) -> void:
	grid = p_grid
	nav.setup(grid, MOVE_DIAGONAL, ATTACK_DIAGONAL)
	units.clear()
	units.append_array(p_units)
	time = 0.0
	pending_actions.clear()
	projectiles.clear()
	_projectile_seq = 0
	ability_fx.clear()
	_fx_seq = 0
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
		data.attack_hit_left = 0.0
		data.attack_fx_left = 0.0
		data.attack_fx_duration = 0.0
		data.attack_fx_dir = Vector2.ZERO
		data.cast_left = 0.0
		data.cast_hit_left = 0.0
		data.cast_fired = false
		data.hurt_flash_left = 0.0
		if data.speed_tiles <= 0.0:
			data.speed_tiles = MOVE_TILES_PER_SEC
	_rebuild_alive()
	running = true


## Cập nhật danh sách khi một phe bị xoá/khi trận kết thúc. Không snap lại vì unit đang ở giữa hai ô.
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


## Dừng trận: xoá mọi kế hoạch di chuyển và hiệu ứng bay.
func stop() -> void:
	running = false
	for data: BattleUnitData in units:
		if data != null:
			data.moving = false
			data.anim = "idle"
			data.attack_anim_left = 0.0


## Gỡ các unit đã chết khỏi danh sách sau khi BattleHandler xử lý.
## Không dùng set_units(): unit còn sống giữ nguyên target/path/đòn đánh đang dở, chỉ unit chết bị bỏ và slot của nó được nhả.
func prune_dead() -> void:
	for i in range(units.size() - 1, -1, -1):
		if units[i] == null or units[i].is_dead():
			units.remove_at(i)
	_rebuild_alive()


## Tiến một tick trận: cooldown/animation, di chuyển, đạn, hiệu ứng kỹ năng, rồi quyết định cho unit đứng yên.
func tick(delta: float) -> void:
	if not running or grid == null or not grid.is_valid():
		return
	time += delta

	# 0) Đồng hồ trạng thái + cooldown đánh + animation đánh + mốc trúng đòn +
	#    vết chém. Unit đã chết đứng yên chờ BattleHandler gỡ ra.
	for data: BattleUnitData in units:
		if data == null or data.is_dead():
			continue
		data.state_time += delta
		if data.attack_cooldown > 0.0:
			data.attack_cooldown = maxf(0.0, data.attack_cooldown - delta)
		if data.attack_anim_left > 0.0:
			data.attack_anim_left = maxf(0.0, data.attack_anim_left - delta)
			if data.attack_anim_left <= 0.0 and data.anim == ATTACK_ANIM:
				data.anim = "idle"
		if data.attack_hit_left > 0.0:
			data.attack_hit_left = maxf(0.0, data.attack_hit_left - delta)
			if data.attack_hit_left <= 0.0:
				_resolve_attack_hit(data)
		if data.attack_fx_left > 0.0:
			data.attack_fx_left = maxf(0.0, data.attack_fx_left - delta)
		if data.hurt_flash_left > 0.0:
			data.hurt_flash_left = maxf(0.0, data.hurt_flash_left - delta)
		if data.cast_left > 0.0:
			_tick_cast(data, delta)

	# 1) Tiến các unit đang đi. Chỉ đổi tile khi tới nơi.
	for data: BattleUnitData in units:
		if data == null or not data.moving or data.is_dead():
			continue
		if data.tick_move(delta):
			_last_tile[data] = data.move_from_tile
			# path[0] là ô vừa rời -> bỏ, path[0] mới = ô hiện tại.
			if not data.path.is_empty() and data.path[0] == data.move_from_tile:
				data.path.remove_at(0)
			data.anim = "idle"
			_add_action("arrive", data, data.move_from_tile, data.move_tile)

	# 1b) Viên đạn: bay tới điểm nhắm, tới nơi thì trừ HP target. Làm sau
	#     bước di chuyển để vị trí unit trong tick này đã cập nhật.
	_tick_projectiles(delta)
	# 1c) Hiệu ứng kỹ năng: vết chém quét + mờ dần, hết thời gian thì gỡ.
	_tick_ability_fx(delta)

	# 2) Chiếm chỗ lại từ đầu tick (unit vừa tới nơi đã đổi ô).
	_rebuild_occupancy()

	# 3) Unit đứng yên: giữ/theo plan/tìm plan mới. Xoay vòng thứ tự cho công bằng.
	var n := units.size()
	if n == 0:
		return
	_rr = (_rr + 1) % n
	for i in n:
		var data := units[(i + _rr) % n]
		if data == null or data.moving:
			continue
		_update_idle_unit(data)


## Lấy các action tích lũy từ tick trước (move/attack/hurt...) để BattleHandler ghi log/phát âm.
func consume_actions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append_array(pending_actions)
	pending_actions.clear()
	return out


## Đầu nhận sát thương. Trừ HP target qua BattleUnitData.take_damage() và ghi action "hurt"/"death" ra log.
## `magic = true` (kỹ năng/item phép): giảm theo magic_resist; còn lại giảm theo armor. Công thức 100 / (100 + chỉ số) để +8 giáp không miễn nhiễm 100%.
## Sau khi giảm, take_damage() ăn vào lớp giáp (shield) trước rồi mới trừ HP.
func apply_damage(source: BattleUnitData, target: BattleUnitData,
		amount: float, magic := false) -> float:
	if target == null or not _alive.has(target) or target.is_dead():
		return 0.0
	var mitigation := target.magic_resist_value() if magic else target.armor_value()
	if mitigation > -99.0:
		amount *= 100.0 / (100.0 + mitigation)
	if amount <= 0.0:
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
		"shield": snappedf(target.shield, 0.01),
		"shield_max": target.shield_max,
		"magic": magic,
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


## Gọi hiệu ứng "vào trận" của từng item đang mặc. Item thường không làm gì; item có bonus thì override Item.apply_bonus_effect() (xem dagger_item.gd, ring_ring_item.gd) — thêm item mới không phải sửa hàm này.
func trigger_battle_start_items() -> void:
	if not running or grid == null or not grid.is_valid():
		return
	for data: BattleUnitData in units:
		if data == null or data.is_dead():
			continue
		for stack: ItemInstance in data.items:
			if stack == null or stack.item == null:
				continue
			stack.item.apply_bonus_effect(data, self)


## Bắn một viên đạn của item (bonus) vào địch. Item quyết định khi nào bắn và bao nhiêu sát thương; BattleSim chỉ lo chọn target, tạo projectile và ghi log.
## `pick_random` = chọn địch bất kỳ (Nhẫn Lửa) thay vì địch gần nhất (Dao Găm). Chọn theo chỉ số tất định, không dùng randi() -> log tái lập được.
func launch_item_projectile(data: BattleUnitData, item: Item, damage: float,
		texture: Texture2D = null, pick_random := false) -> BattleProjectile:
	if not running or grid == null or not grid.is_valid():
		return null
	if data == null or data.is_dead() or item == null or damage <= 0.0:
		return null
	var targets := _nearest_enemies(data, 99, 99)
	if targets.is_empty():
		return null
	var target := targets[0]
	if pick_random and targets.size() > 1:
		var index := absi(data.id * 31 + _projectile_seq + data.attack_count) \
			% targets.size()
		target = targets[index]
	var from := data.pos + PROJECTILE_SPAWN_OFFSET
	var to := target.pos + PROJECTILE_SPAWN_OFFSET
	_projectile_seq += 1
	var p := BattleProjectile.new()
	p.setup(_projectile_seq, data, target, data.team, from, to,
		12.0 * grid.cell_size.x, damage)
	p.skill = true
	p.style_name = "ITEM"
	p.texture = texture if texture != null else item.icon
	p.angle_offset = 0.0
	p.rotates = false
	p.visual_scale = 1.5
	projectiles.append(p)
	_add_action("item", data, data.tile, _anchor_of(target), {
		"item": String(item.id),
		"projectile": p.id,
		"damage": damage,
	})
	return p

# ---------------------------------------------------------------------------
# Quyết định của một unit đang đứng yên
# ---------------------------------------------------------------------------
## Quyết định cho một unit đang đứng yên: đánh/kỹ năng tại chỗ, đi tiếp theo plan, hoặc tìm plan mới.
func _update_idle_unit(data: BattleUnitData) -> void:
	if data == null or data.is_dead():
		return
	if data.state == BattleUnitData.State.CAST:
		return
	var rng := attack_range_of(data)

	# 1) Đã trong tầm đánh của target hiện tại -> đứng lại và đánh.
	# Mana đầy + có kỹ năng -> dùng kỹ năng trước khi đánh thường.
	if _is_valid_target(data, data.target) \
			and nav.in_attack_range(data.tile, data.target.tile, rng):
		if _try_start_cast(data):
			return
		_hold(data)
		return

	# 2) Có kẻ địch nào khác đang ở trong tầm đánh -> đánh luôn, không cần đi.
	var adjacent := _enemy_in_range(data, rng)
	if adjacent != null:
		_set_target(data, adjacent)
		if _try_start_cast(data):
			return
		_hold(data)
		return

	# 3) Đang có plan hợp lệ -> đi tiếp.
	if _follow_plan(data, rng):
		return

	# 4) Plan hỏng/chưa có -> tìm lại (có giãn cách khi không có đường).
	if time < float(_retry_at.get(data, 0.0)):
		_enter_state(data, BattleUnitData.State.IDLE)
		data.anim = "idle"
		return
	_replan(data, rng)


## Tìm (target, slot, path) mới.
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


## Đi tiếp theo path đã cầm. Trả về false khi plan không còn đúng (cần tìm lại).
func _follow_plan(data: BattleUnitData, rng: int) -> bool:
	if not _goal.has(data):
		return false
	var slot: Vector2i = _goal[data]
	var target := data.target
	if not _is_valid_target(data, target) or _claims.get(slot) != data:
		return false
	# Target đã đi xa khỏi slot -> slot không còn đánh được target nữa.
	if not nav.in_attack_range(slot, _anchor_of(target), rng):
		return false
	if data.path.size() < 2:
		# Đang đứng ngay tại slot, đợi target tới (target có thể đang đi tới ô đó). Không coi là plan hỏng để khỏi BFS lại mỗi tick.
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


## Ô kế tiếp đang có unit khác (hoặc đi chéo bị kẹt góc).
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


## Bắt đầu di chuyển tới ô kề (huỷ cast/đòn đang dở nếu phải chạy).
func _start_move(data: BattleUnitData, next_tile: Vector2i,
		duration: float = 0.0) -> void:
	var speed := maxf(data.speed_tiles, 0.1)
	# Đang dùng kỹ năng mà bị đẩy/phải chạy -> huỷ cast.
	_cancel_cast(data)
	data.attack_anim_left = 0.0
	# Đang giữa animation mà phải chạy -> đòn đánh đó bị huỷ (hitbox không kịp chạm).
	data.attack_hit_left = 0.0
	var seconds := duration if duration > 0.0 else 1.0 / speed
	data.start_move(next_tile, grid.to_world(next_tile), seconds)
	_face_move(data, next_tile)
	data.anim = "run"
	_enter_state(data, BattleUnitData.State.CHASE)
	_occ[next_tile] = data
	_add_action("move", data, data.tile, next_tile)


## Hướng mặt: ưu tiên quay về phía target để không quay lưng khi phải vòng đường; không có target thì quay theo hướng bước đi.
func _face_move(data: BattleUnitData, next_tile: Vector2i) -> void:
	if data.target != null and data.target.tile.x != data.tile.x:
		_face_tile(data, data.target.tile)
		return
	_face_tile(data, next_tile)


## Quay mặt về phía một ô (flip = true là nhìn sang trái). Cùng ô x thì giữ nguyên hướng.
func _face_tile(data: BattleUnitData, tile: Vector2i) -> void:
	var dx := tile.x - data.tile.x
	if dx != 0:
		data.flip = dx < 0


## Đứng yên ở chỗ hiện tại để đánh: nhả slot đã claim, bỏ path, đánh nếu hết cooldown.
## Nhịp đánh + damage lấy từ UnitStats; đòn đánh hẹn giờ trúng (attack_hit_left) rồi mới trừ HP, và quay mặt + vẽ vết chém về target.
func _hold(data: BattleUnitData) -> void:
	_release(data)
	_blocked_since.erase(data)
	_last_tile.erase(data)
	data.path.clear()
	# Đang giữa đòn đánh thì giữ nguyên anim "attack"; còn lại thì về idle.
	if data.attack_anim_left <= 0.0:
		data.anim = "idle"
	_enter_state(data, BattleUnitData.State.AUTO_ATTACK)
	if data.attack_cooldown > 0.0:
		return
	var target := data.target
	var rng := attack_range_of(data)
	data.attack_cooldown = attack_interval_of(data)
	data.attack_count += 1
	data.attack_anim_left = attack_anim_seconds(data.stats)
	data.anim = attack_anim_of(data)
	if target != null:
		_face_tile(data, _anchor_of(target))
	if rng > 1:
		# Đánh xa bắn đạn ngay đầu animation.
		# Sát thương tính khi đạn tới nơi, không hẹn mốc trúng như cận chiến.
		data.attack_hit_left = 0.0
		_spawn_projectile(data, target)
	else:
		data.attack_hit_left = attack_hit_delay_of(data)
		_start_attack_fx(data, target)
	_add_action("attack", data, data.tile,
		target.tile if target != null else data.tile, {
			"damage": attack_damage_of(data),
			"range": rng,
			"anim": data.anim,
		})


## Mốc đòn đánh trúng (hitbox bắt giữa animation).
func attack_hit_delay_of(data: BattleUnitData) -> float:
	if data == null:
		return ATTACK_HIT_MIN
	var seconds := attack_anim_seconds(data.stats)
	if seconds <= 0.0:
		return ATTACK_HIT_MIN
	return clampf(seconds * ATTACK_HIT_RATIO, ATTACK_HIT_MIN, ATTACK_HIT_MAX)


## Đòn đánh trúng: trừ HP target nếu vẫn còn trong tầm, rồi cộng mana cho người đánh (cộng mana khi animation đánh kết thúc, kể cả khi trượt).
func _resolve_attack_hit(data: BattleUnitData) -> void:
	if data == null or data.is_dead():
		return
	var target := data.target
	if _is_valid_target(data, target) \
			and nav.in_attack_range(data.tile, _anchor_of(target),
				attack_range_of(data)):
		apply_damage(data, target, float(attack_damage_of(data)))
	data.add_mana(UnitStats.MANA_PER_ATTACK)


## Bật vết chém melee về phía target. Chỉ cận chiến mới vẽ: đánh xa bắn BattleProjectile (xem _spawn_projectile) chứ không có vết chém.
func _start_attack_fx(data: BattleUnitData, target: BattleUnitData) -> void:
	if data == null or target == null or attack_range_of(data) > 1:
		return
	var dir := target.pos - data.pos
	if dir.length_squared() < 0.0001:
		dir = Vector2.LEFT if data.flip else Vector2.RIGHT
	data.attack_fx_dir = dir.normalized()
	data.attack_fx_duration = ATTACK_FX_SECONDS
	data.attack_fx_left = ATTACK_FX_SECONDS


## Bắn một viên đạn tới vị trí target lúc bắn (không homing).
## Hình ảnh / góc xoay / tốc độ lấy từ UnitStats để đổi đạn chỉ cần đổi .tres.
func _spawn_projectile(data: BattleUnitData, target: BattleUnitData) -> BattleProjectile:
	if data == null or target == null or data.stats == null:
		return null
	var aim := grid.to_world(_anchor_of(target)) + PROJECTILE_SPAWN_OFFSET
	var from := data.pos + PROJECTILE_SPAWN_OFFSET
	var dir := (aim - from).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.LEFT if data.flip else Vector2.RIGHT
	from += dir * PROJECTILE_SPAWN_FORWARD

	_projectile_seq += 1
	var p := BattleProjectile.new()
	p.setup(_projectile_seq, data, target, data.team, from, aim,
		data.stats.get_projectile_speed_tiles() * grid.cell_size.x,
		float(attack_damage_of(data)))
	p.texture = data.stats.get_projectile_texture()
	p.angle_offset = data.stats.get_projectile_angle()
	p.rotates = data.stats.get_projectile_rotates()
	p.visual_scale = data.stats.projectile_scale
	projectiles.append(p)

	_add_action("shoot", data, data.tile, _anchor_of(target), {
		"damage": attack_damage_of(data),
		"range": attack_range_of(data),
		"projectile": p.id,
		"style": data.stats.get_projectile_style_name(),
		"speed": snappedf(p.speed, 0.1),
	})
	return p


## Bay tất cả viên đạn, gỡ viên nào vừa tới điểm nhắm (sau khi resolve).
## Đạn xuyên thấu không dừng ở target đầu tiên — mỗi tick kiểm tra các địch trên đoạn bay vừa rồi, trừ HP từng unit một lần, chỉ gỡ khi hết tầm/đủ target.
func _tick_projectiles(delta: float) -> void:
	if projectiles.is_empty():
		return
	for i in range(projectiles.size() - 1, -1, -1):
		var p := projectiles[i]
		if p == null:
			projectiles.remove_at(i)
			continue
		if p.pierce:
			var finished := p.tick(delta)
			_pierce_hits(p)
			var reached_limit := p.max_targets > 0 \
				and p.hit_ids.size() >= p.max_targets
			if finished or reached_limit:
				projectiles.remove_at(i)
			continue
		if p.tick(delta):
			_resolve_projectile(p)
			projectiles.remove_at(i)


## Một viên đạn xuyên thấu bay qua đoạn [prev_pos, pos], địch nào nằm trong bán kính `hit_radius` quanh đoạn đó thì trúng (mỗi unit một lần).
## Dùng hình học đoạn thẳng để đạn bay nhanh không "nhảy qua" unit giữa hai frame.
func _pierce_hits(p: BattleProjectile) -> void:
	if p == null or p.source == null:
		return
	for other: BattleUnitData in units:
		if other == null or other == p.source:
			continue
		if p.max_targets > 0 and p.hit_ids.size() >= p.max_targets:
			return
		if p.hit_ids.has(other.id) or not _is_valid_target(p.source, other):
			continue
		# Vị trí pixel thực tế của unit (đang di chuyển thì pos đã nội suy, khác với _anchor_of = ô đích) để đạn không "bắn vào ô đích" của unit.
		var center := other.pos + PROJECTILE_SPAWN_OFFSET
		var closest := Geometry2D.get_closest_point_to_segment(
			center, p.prev_pos, p.pos)
		if closest.distance_to(center) > p.hit_radius:
			continue
		var dealt := apply_damage(p.source, other, p.damage, p.skill)
		if dealt <= 0.0:
			continue
		p.hit_ids[other.id] = true
		_add_projectile_hit(p.source, other, dealt, p)


## Đạn tới nơi: trúng target nếu còn sống (trừ HP qua đầu nhận sát thương), cộng mana cho người bắn; target chết/mất trước đó thì trượt (không mana).
## Đạn của kỹ năng (p.skill) không cộng mana; action là "ability_hit".
func _resolve_projectile(p: BattleProjectile) -> void:
	if p == null:
		return
	var target := p.target
	var source := p.source
	if target != null and source != null and _is_valid_target(source, target):
		var dealt := apply_damage(source, target, p.damage, p.skill)
		if dealt > 0.0:
			p.hit = true
			if not p.skill:
				source.add_mana(UnitStats.MANA_PER_ATTACK)
			_add_projectile_hit(source, target, dealt, p)
			return
	pending_actions.append({
		"type": "projectile_miss",
		"t": snappedf(time, 0.001),
		"unit": source.id if source != null else -1,
		"target": p.target.id if p.target != null else -1,
		"projectile": p.id,
	})


# ---------------------------------------------------------------------------
# Kỹ năng chủ động
# ---------------------------------------------------------------------------
## Mana đầy (hoặc đủ mana_cost), có target, đang đứng yên -> bắt đầu cast.
## Trả về true khi đã vào State.CAST (unit không đánh thường tick này).
func _try_start_cast(data: BattleUnitData) -> bool:
	if data == null or data.is_dead() or data.stats == null:
		return false
	var ability := data.stats.ability
	if ability == null or data.moving:
		return false
	# Kỹ năng cần mục tiêu (hướng bắn/hướng chém), chỉ dùng khi unit đang trong combat.
	if not _is_valid_target(data, data.target):
		return false
	if data.mp_max <= 0.0:
		return false
	if ability.mana_cost > 0:
		if data.mp < float(ability.mana_cost):
			return false
	elif data.mp < data.mp_max:
		return false
	_begin_cast(data, ability)
	return true


## Bắt đầu dùng kỹ năng: trừ mana, play animation cast, hẹn mốc phát hiệu ứng.
func _begin_cast(data: BattleUnitData, ability: BattleAbility) -> void:
	_release(data)
	data.path.clear()
	data.attack_hit_left = 0.0
	data.attack_anim_left = 0.0
	data.attack_fx_left = 0.0
	if ability.mana_cost > 0:
		data.mp = maxf(0.0, data.mp - float(ability.mana_cost))
	else:
		data.mp = 0.0
	var seconds := clampf(ability.cast_seconds(), CAST_MIN, CAST_MAX)
	data.cast_left = seconds
	data.cast_hit_left = seconds * CAST_HIT_RATIO
	data.cast_fired = false
	data.anim = ability.cast_anim
	if not UnitSkin.ANIMS.has(UnitSkin.resolve_anim(data.anim)):
		data.anim = "cast"
	if data.target != null:
		_face_tile(data, _anchor_of(data.target))
	_enter_state(data, BattleUnitData.State.CAST)
	_add_action("cast", data, data.tile,
		_anchor_of(data.target) if data.target != null else data.tile, {
			"ability": ability.name,
			"style": ability.style_name(),
			"mana_max": data.mp_max,
		})


## Tick một unit đang cast: đếm lùi animation + mốc phát hiệu ứng, hết thì về IDLE.
func _tick_cast(data: BattleUnitData, delta: float) -> void:
	data.cast_left = maxf(0.0, data.cast_left - delta)
	if not data.cast_fired:
		data.cast_hit_left = maxf(0.0, data.cast_hit_left - delta)
		if data.cast_hit_left <= 0.0:
			data.cast_fired = true
			_execute_ability(data)
	if data.cast_left > 0.0:
		return
	data.cast_left = 0.0
	data.cast_hit_left = 0.0
	data.cast_fired = false
	var cast_anim := "cast"
	if data.stats != null and data.stats.ability != null:
		cast_anim = data.stats.ability.cast_anim
	if data.anim == cast_anim:
		data.anim = "idle"
	_enter_state(data, BattleUnitData.State.IDLE)


## Huỷ cast khi phải di chuyển (bị đẩy lùi/mất vị trí).
func _cancel_cast(data: BattleUnitData) -> void:
	if data == null:
		return
	data.cast_left = 0.0
	data.cast_hit_left = 0.0
	data.cast_fired = false
	if data.state == BattleUnitData.State.CAST:
		_enter_state(data, BattleUnitData.State.IDLE)


## Phát hiệu ứng kỹ năng theo kiểu (gọi một lần giữa animation cast).
func _execute_ability(data: BattleUnitData) -> void:
	if data == null or data.is_dead() or data.stats == null:
		return
	var ability := data.stats.ability
	if ability == null:
		return
	if ability.self_shield > 0.0:
		var power := data.modifiers.get_modified_value(
			float(data.stats.ability_power), Modifier.Type.UNIT_AP)
		var shield_amount := ability.shield_for_power(data.stats, power)
		if shield_amount > 0.0:
			data.add_shield(shield_amount)
			_add_action("shield", data, data.tile, data.tile, {
				"amount": shield_amount,
				"total": data.shield,
			})
	match ability.style:
		BattleAbility.Style.PIERCING_ARROW:
			_cast_piercing_arrow(data, ability)
		BattleAbility.Style.ORB_VOLLEY:
			_cast_orb_volley(data, ability)
		BattleAbility.Style.CLEAVE:
			_cast_cleave(data, ability)
		BattleAbility.Style.AREA_BURST:
			_cast_area_burst(data, ability)
		BattleAbility.Style.SPREAD_SHOT:
			_cast_spread_shot(data, ability)


## Sát thương một lần trúng của kỹ năng. AD/AP đã qua modifier của item + trait.
func ability_damage_of(data: BattleUnitData) -> float:
	if data == null or data.stats == null or data.stats.ability == null:
		return 0.0
	var power := data.modifiers.get_modified_value(
		float(data.stats.ability_power), Modifier.Type.UNIT_AP)
	return data.stats.ability.damage_for_power(data.stats,
		float(attack_damage_of(data)), power)


## Hướng bắn theo pixel tới target (hoặc hướng mặt nếu không có target).
func _aim_dir(data: BattleUnitData, target: BattleUnitData) -> Vector2:
	var to := data.pos
	if target != null:
		# Nhắm vào vị trí pixel hiện tại của target (không phải ô đích nếu nó đang di chuyển).
		to = target.pos + PROJECTILE_SPAWN_OFFSET
	var dir := (to - (data.pos + PROJECTILE_SPAWN_OFFSET)).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.LEFT if data.flip else Vector2.RIGHT
	return dir


## Hướng theo ô tới target (8 hướng, gồm cả chéo) — dùng cho vết chém 3 ô thẳng hàng.
## Phải giữ cả hai trục để target đứng chéo nằm đúng trên đường chém.
func _aim_tile_dir(data: BattleUnitData, target: BattleUnitData) -> Vector2i:
	if target == null:
		return Vector2i.LEFT if data.flip else Vector2i.RIGHT
	var delta := grid.to_tile(target.pos) - data.tile
	if delta == Vector2i.ZERO:
		return Vector2i.LEFT if data.flip else Vector2i.RIGHT
	return Vector2i(signi(delta.x), signi(delta.y))


## Tạo một BattleProjectile của kỹ năng (dùng chung lớp MultiMesh với đạn thường).
func _make_skill_projectile(data: BattleUnitData, ability: BattleAbility,
		target: BattleUnitData, from: Vector2, to: Vector2,
		damage: float) -> BattleProjectile:
	_projectile_seq += 1
	var p := BattleProjectile.new()
	p.setup(_projectile_seq, data, target, data.team, from, to,
		ability.speed * grid.cell_size.x, damage)
	p.skill = true
	p.style_name = ability.style_name()
	p.texture = ability.texture
	p.angle_offset = deg_to_rad(ability.texture_angle)
	p.rotates = ability.rotate
	p.visual_scale = ability.scale
	p.spin_speed = ability.spin_speed
	return p


## PIERCING_ARROW: một mũi tên bay xuyên qua mọi địch trên đường, không homing.
func _cast_piercing_arrow(data: BattleUnitData, ability: BattleAbility) -> void:
	var target := data.target
	var dir := _aim_dir(data, target)
	var from := data.pos + PROJECTILE_SPAWN_OFFSET \
		+ dir * PROJECTILE_SPAWN_FORWARD
	var to := from + dir * (float(ability.range_tiles) * grid.cell_size.x)
	var damage := ability_damage_of(data)
	var p := _make_skill_projectile(data, ability, target, from, to, damage)
	p.pierce = true
	p.max_targets = ability.max_targets
	p.hit_radius = ability.hit_radius
	projectiles.append(p)
	_add_action("ability", data, data.tile,
		_anchor_of(target) if target != null else data.tile, {
			"style": ability.style_name(),
			"projectile": p.id,
			"damage": snappedf(damage, 0.01),
			"range": ability.range_tiles,
		})


## ORB_VOLLEY: triệu hồi N viên cầu đứng yên quanh người bắn (chia đều một vòng), giữ `orbit_time` rồi lần lượt bắn thẳng tới địch gần nhất.
## Đạn giữ hướng chốt lúc bay (không homing).
func _cast_orb_volley(data: BattleUnitData, ability: BattleAbility) -> void:
	var targets := _nearest_enemies(data, ability.orb_count,
		ability.range_tiles)
	if targets.is_empty():
		return
	var damage := ability_damage_of(data)
	var center := data.pos + PROJECTILE_SPAWN_OFFSET
	for i in ability.orb_count:
		var other: BattleUnitData = targets[i % targets.size()]
		var to := other.pos + PROJECTILE_SPAWN_OFFSET
		# Chia đều một vòng quanh người bắn, bắt đầu từ bên phải để không che đầu.
		var angle := TAU * float(i) / float(ability.orb_count)
		var p := _make_skill_projectile(data, ability, other, center, to,
			damage)
		p.set_hold(center, ability.orbit_radius, angle,
			ability.orbit_time + float(i) * ability.orb_interval)
		projectiles.append(p)
	_add_action("ability", data, data.tile,
		_anchor_of(data.target) if data.target != null else data.tile, {
			"style": ability.style_name(),
			"count": ability.orb_count,
			"damage": snappedf(damage, 0.01),
		})


## CLEAVE: chém N ô thẳng trước mặt. Mỗi địch trúng đòn bị trừ HP và đẩy lùi (không xuyên tường / không đè lên unit khác).
func _cast_cleave(data: BattleUnitData, ability: BattleAbility) -> void:
	var dir := _aim_tile_dir(data, data.target)
	var damage := ability_damage_of(data)
	var hit: Array[BattleUnitData] = []
	# Kiểm tra theo vị trí pixel: unit đang di chuyển vẫn bị chém khi còn trong
	# vùng quét (không phụ thuộc ô đích của nó).
	# 0.75 ô: đủ để bắt unit đang di chuyển giữa 2 ô (chéo ~0.71 ô) nhưng vẫn
	# không chạm sang ô kế bên (1 ô).
	var reach := maxf(grid.cell_size.x, grid.cell_size.y) * 0.75
	for step in range(1, ability.cleave_tiles + 1):
		var center := grid.to_world(data.tile + dir * step)
		for other: BattleUnitData in units:
			if other == null or hit.has(other):
				continue
			if not _is_valid_target(data, other):
				continue
			if other.pos.distance_to(center) <= reach:
				hit.append(other)
	for other: BattleUnitData in hit:
		var dealt := apply_damage(data, other, damage)
		if dealt <= 0.0:
			continue
		_add_ability_hit(data, other, dealt, ability.style_name())
		if not other.is_dead():
			_knockback(data, other, dir, ability)
	_spawn_cleave_fx(data, ability, dir)
	_add_action("ability", data, data.tile, data.tile + dir * ability.cleave_tiles, {
		"style": ability.style_name(),
		"damage": snappedf(damage, 0.01),
		"hits": hit.size(),
	})


## Đẩy lùi một unit theo hướng `dir` (tối đa ability.knockback_tiles ô trống).
func _knockback(source: BattleUnitData, target: BattleUnitData,
		dir: Vector2i, ability: BattleAbility) -> void:
	if target == null or target.is_dead() or ability.knockback_tiles <= 0:
		return
	var last := target.tile
	var pushed := 0
	for _i in ability.knockback_tiles:
		var next := last + dir
		if not grid.is_in_bounds(next):
			break
		if _unit_on_tile(next, target) != null:
			break
		last = next
		pushed += 1
	if pushed <= 0:
		return
	var from := target.tile
	_release(target)
	target.path.clear()
	_start_move(target, last, ability.knockback_seconds * float(pushed))
	target.anim = "hurt"
	_add_action("knockback", source, from, last, {
		"target": target.id,
		"tiles": pushed,
	})


## Unit (khác `ignore`) đang đứng / đang đi tới một ô. Kiểm tra cả ô hiện tại lẫn ô đích: unit đang rời ô vẫn chiếm ô đó tới khi tới nơi, nên không được đẩy vào.
func _unit_on_tile(tile: Vector2i, ignore: BattleUnitData) -> BattleUnitData:
	for other: BattleUnitData in units:
		if other == null or other == ignore or other.is_dead():
			continue
		if other.tile == tile or _anchor_of(other) == tile:
			return other
	return null


## Vết chém: thanh kiếm nằm trong tay (pivot = cán kiếm) và quét một vòng cung hướng target, không bay / không xoay quanh tâm ảnh.
func _spawn_cleave_fx(data: BattleUnitData, ability: BattleAbility,
		dir: Vector2i) -> void:
	if ability.texture == null:
		return
	_fx_seq += 1
	var hand := data.pos + PROJECTILE_SPAWN_OFFSET \
		+ Vector2(dir) * 4.0
	var base := Vector2(dir).angle() - deg_to_rad(ability.texture_angle)
	var half := deg_to_rad(ability.cleave_sweep) * 0.5
	var fx := BattleAbilityFx.new()
	fx.setup(_fx_seq, data, ability.texture, hand, base - half, base + half,
		ability.scale, ability.fx_duration)
	fx.pivot = ability.texture_pivot
	ability_fx.append(fx)


## AREA_BURST: nổ diện rộng gây sát thương + đẩy lùi các địch xung quanh tâm.
func _cast_area_burst(data: BattleUnitData, ability: BattleAbility) -> void:
	var center := data.pos
	if ability.burst_on_target and data.target != null and is_instance_valid(data.target):
		center = data.target.pos
	var radius_px := float(ability.burst_radius_tiles) * maxf(grid.cell_size.x, grid.cell_size.y)
	var damage := ability_damage_of(data)
	var hit: Array[BattleUnitData] = []
	for other: BattleUnitData in units:
		if other == null or other == data or other.is_dead():
			continue
		if not _is_valid_target(data, other):
			continue
		if other.pos.distance_to(center) <= radius_px:
			hit.append(other)
	for other: BattleUnitData in hit:
		var dealt := apply_damage(data, other, damage)
		if dealt <= 0.0:
			continue
		_add_ability_hit(data, other, dealt, ability.style_name())
		if not other.is_dead() and ability.burst_knockback > 0:
			var dir_v := other.pos - center
			var push_dir: Vector2i
			if dir_v.length_squared() < 0.01:
				push_dir = Vector2i.LEFT if data.flip else Vector2i.RIGHT
			else:
				push_dir = Vector2i(signi(roundi(dir_v.x)), signi(roundi(dir_v.y)))
			if push_dir == Vector2i.ZERO:
				push_dir = Vector2i.LEFT if data.flip else Vector2i.RIGHT
			_knockback(data, other, push_dir, ability)
	_spawn_area_burst_fx(data, ability, center)
	_add_action("ability", data, data.tile, grid.to_tile(center), {
		"style": ability.style_name(),
		"damage": snappedf(damage, 0.01),
		"hits": hit.size(),
		"radius": ability.burst_radius_tiles,
	})


## Tạo hiệu ứng nổ diện rộng (MultiMesh quad tại tâm nổ + các hạt toả ra).
func _spawn_area_burst_fx(data: BattleUnitData, ability: BattleAbility, center: Vector2) -> void:
	if ability.texture == null:
		return
	_fx_seq += 1
	var fx := BattleAbilityFx.new()
	var fx_pos := center + Vector2(0, -12)
	fx.setup(_fx_seq, data, ability.texture, fx_pos, 0.0, 0.0,
		ability.scale, ability.fx_duration)
	fx.pivot = ability.texture_pivot
	ability_fx.append(fx)

	if ability.burst_ring_count > 0:
		var count := ability.burst_ring_count
		var speed := ability.burst_ring_speed
		for i in count:
			_fx_seq += 1
			var angle := TAU * float(i) / float(count)
			var ring_fx := BattleAbilityFx.new()
			var rot := angle if ability.rotate else 0.0
			ring_fx.setup(_fx_seq, data, ability.texture, fx_pos, rot, rot,
				ability.scale * 0.75, ability.fx_duration)
			ring_fx.velocity = Vector2.from_angle(angle) * speed
			ring_fx.pivot = ability.texture_pivot
			ability_fx.append(ring_fx)


## SPREAD_SHOT: bắn một chùm đạn toả ra theo hình nón (phi tiêu, mưa tên).
func _cast_spread_shot(data: BattleUnitData, ability: BattleAbility) -> void:
	var target := data.target
	var center_dir := _aim_dir(data, target)
	var base_angle := center_dir.angle()
	var count := maxi(ability.projectile_count, 1)
	var spread_rad := deg_to_rad(ability.spread_angle)
	var half_spread := spread_rad * 0.5
	var damage := ability_damage_of(data)

	for i in count:
		var angle := base_angle
		if count > 1:
			angle = base_angle - half_spread + (float(i) / float(count - 1)) * spread_rad
		var dir_i := Vector2.from_angle(angle)
		var from_pos := data.pos + PROJECTILE_SPAWN_OFFSET + dir_i * PROJECTILE_SPAWN_FORWARD
		var to_pos := from_pos + dir_i * (float(ability.range_tiles) * grid.cell_size.x)
		var p := _make_skill_projectile(data, ability, target, from_pos, to_pos, damage)
		p.pierce = true
		p.max_targets = ability.max_targets
		p.hit_radius = ability.hit_radius
		projectiles.append(p)

	_add_action("ability", data, data.tile,
		_anchor_of(target) if target != null else data.tile, {
			"style": ability.style_name(),
			"count": count,
			"damage": snappedf(damage, 0.01),
			"range": ability.range_tiles,
		})


## Đếm lùi hiệu ứng kỹ năng, gỡ cái nào hết thời gian.
func _tick_ability_fx(delta: float) -> void:
	if ability_fx.is_empty():
		return
	for i in range(ability_fx.size() - 1, -1, -1):
		var fx := ability_fx[i]
		if fx == null or fx.tick(delta):
			ability_fx.remove_at(i)


## Danh sách `count` địch gần nhất trong `max_tiles` ô (ổn định theo id).
func _nearest_enemies(data: BattleUnitData, count: int,
		max_tiles: int) -> Array[BattleUnitData]:
	var found: Array[BattleUnitData] = []
	for other: BattleUnitData in units:
		if not _is_valid_target(data, other):
			continue
		if _tile_distance(data.tile, _anchor_of(other)) > max_tiles:
			continue
		found.append(other)
	found.sort_custom(func(a: BattleUnitData, b: BattleUnitData) -> bool:
		var da := _tile_distance(data.tile, _anchor_of(a))
		var db := _tile_distance(data.tile, _anchor_of(b))
		if da == db:
			return a.id < b.id
		return da < db)
	if found.size() > count:
		found.resize(count)
	return found


## Action "ability_hit" của một địch trúng đòn kỹ năng (không phải đạn thường).
func _add_ability_hit(source: BattleUnitData, target: BattleUnitData,
		dealt: float, style_name: String) -> void:
	pending_actions.append({
		"type": "ability_hit",
		"t": snappedf(time, 0.001),
		"unit": source.id if source != null else -1,
		"target": target.id if target != null else -1,
		"damage": snappedf(dealt, 0.01),
		"style": style_name,
	})


## Action khi đạn (thường hoặc kỹ năng) trúng một unit.
func _add_projectile_hit(source: BattleUnitData, target: BattleUnitData,
		dealt: float, p: BattleProjectile) -> void:
	var action := {
		"type": "ability_hit" if p.skill else "projectile_hit",
		"t": snappedf(time, 0.001),
		"unit": source.id if source != null else -1,
		"target": target.id if target != null else -1,
		"projectile": p.id,
		"damage": snappedf(dealt, 0.01),
	}
	if p.skill:
		action["style"] = p.style_name
	pending_actions.append(action)


## Tên animation đánh của unit: lấy từ UnitStats.attack_anim để cung thay bằng "shoot", phép thay bằng "cast"...; thiếu stats thì dùng ATTACK_ANIM.
func attack_anim_of(data: BattleUnitData) -> String:
	if data == null or data.stats == null or data.stats.attack_anim == "":
		return ATTACK_ANIM
	return data.stats.attack_anim


## Độ dài animation đánh (giây): số frame của anim trong sheet / fps mặc định.
## Dùng để biết khi nào trả unit về "idle" (nền animation đánh là one-shot). `stats` để lấy đúng anim riêng của unit; để trống = ATTACK_ANIM.
static func attack_anim_seconds(stats: UnitStats = null) -> float:
	var anim_name := ATTACK_ANIM
	if stats != null and stats.attack_anim != "":
		anim_name = stats.attack_anim
	var anim := UnitSkin.resolve_anim(anim_name)
	if not UnitSkin.ANIMS.has(anim):
		return 0.0
	return float(UnitSkin.ANIMS[anim][1]) / UnitSkin.DEFAULT_FPS


# ---------------------------------------------------------------------------
# Target / claim
# ---------------------------------------------------------------------------
## Đặt target hiện tại cho unit (ghi action khi đổi).
func _set_target(data: BattleUnitData, target: BattleUnitData) -> void:
	if data.target == target:
		return
	data.target = target
	if target != null:
		_add_action("target", data, data.tile, target.tile)


## Đổi trạng thái AI. Mỗi lần đổi ghi một action "state" để debug/train từ log.
func _enter_state(data: BattleUnitData, new_state: BattleUnitData.State) -> void:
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


## Target còn hợp lệ để đánh không (sống, khác phe, còn trong trận).
func _is_valid_target(data: BattleUnitData, target: BattleUnitData) -> bool:
	return target != null and _alive.has(target) and not target.is_dead() \
		and target.team != data.team


## Target gần nhất (theo số ô) đang ở trong tầm đánh. Hoà thì lấy id nhỏ hơn để ổn định.
func _enemy_in_range(data: BattleUnitData, rng: int) -> BattleUnitData:
	var best: BattleUnitData = null
	var best_dist := 0
	for other: BattleUnitData in units:
		if other == null or other == data or other.team == data.team:
			continue
		if other.is_dead():
			continue
		if not nav.in_attack_range(data.tile, other.tile, rng):
			continue
		var d := _tile_distance(data.tile, other.tile)
		if best == null or d < best_dist \
				or (d == best_dist and other.id < best.id):
			best = other
			best_dist = d
	return best


## Khoảng cách trên lưới theo cùng cách BattleNavigation.in_attack_range đo.
func _tile_distance(a: Vector2i, b: Vector2i) -> int:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	if ATTACK_DIAGONAL:
		return maxi(dx, dy)
	return dx + dy


## Ô target đang hướng tới: đang đi thì là ô đích, không thì là ô hiện tại.
## Dùng ô đích (không phải ô hiện tại) để hai unit đối đầu không đuổi vòng tròn quanh nhau; unit sẽ dồn vào chỗ target sắp tới.
func _anchor_of(unit: BattleUnitData) -> Vector2i:
	return unit.move_tile if unit.moving else unit.tile


## Nhả slot và kế hoạch hiện tại của một unit.
func _release(data: BattleUnitData) -> void:
	if _goal.has(data):
		var slot: Vector2i = _goal[data]
		if _claims.get(slot) == data:
			_claims.erase(slot)
		_goal.erase(data)


# ---------------------------------------------------------------------------
# Chỉ số trận của một unit
# ---------------------------------------------------------------------------
## Tầm đánh theo số ô. Unit không có stats -> ATTACK_RANGE.
func attack_range_of(data: BattleUnitData) -> int:
	if data == null or data.stats == null:
		return ATTACK_RANGE
	return clampi(data.stats.attack_range, 1, UnitStats.MAX_ATTACK_RANGE)


## Thời gian giữa hai đòn (giây) = base_interval / attack_speed, đã qua modifier.
## Item/trait cộng attack speed (phần trăm dương = đánh nhanh hơn). Ví dụ base 1.0 giây, +12% + 10% -> 1 / 1.22 = 0.82 giây.
func attack_interval_of(data: BattleUnitData) -> float:
	if data == null or data.stats == null:
		return ATTACK_INTERVAL
	var base := data.stats.get_time_between_attacks()
	# get_modified_value(1.0) = 1 + tổng percent (+ flat nếu có) -> hệ số tốc độ.
	var speed := maxf(data.modifiers.get_modified_value(
		1.0, Modifier.Type.UNIT_ATTACK_SPEED), 0.1)
	return maxf(base / speed, 0.05)


## Sát thương một đòn theo tier + AD modifier. 0 khi thiếu stats.
func attack_damage_of(data: BattleUnitData) -> int:
	if data == null or data.stats == null:
		return 0
	var base := float(data.stats.get_attack_damage())
	return maxi(0, roundi(data.modifiers.get_modified_value(
		base, Modifier.Type.UNIT_AD)))


# ---------------------------------------------------------------------------
# Trạng thái chung
# ---------------------------------------------------------------------------
## Dựng lại bản đồ chiếm ô từ mọi unit đang sống.
func _rebuild_occupancy() -> void:
	_occ.clear()
	for data: BattleUnitData in units:
		if data == null or data.is_dead():
			continue
		_occ[data.tile] = data
		if data.moving:
			_occ[data.move_tile] = data


## Dựng lại tập unit còn sống để tra cứu nhanh.
func _rebuild_alive() -> void:
	_alive.clear()
	for data: BattleUnitData in units:
		if data != null:
			_alive[data] = true
	# Unit đã bị gỡ khỏi trận (chết/đổi phe) không được giữ slot nữa, nếu không các unit khác sẽ không bao giờ chọn được slot đó.
	for slot: Vector2i in _claims.keys():
		if not _alive.has(_claims[slot]):
			_claims.erase(slot)


## Xoá toàn bộ chiếm ô/claim/kế hoạch (khi dừng hoặc dựng lại trận).
func _clear_plans() -> void:
	_occ.clear()
	_claims.clear()
	_goal.clear()
	_last_tile.clear()
	_blocked_since.clear()
	_retry_at.clear()
	_alive.clear()
	_rr = 0


## Thêm một action vào hàng đợi để BattleHandler ghi log/phát âm.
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
