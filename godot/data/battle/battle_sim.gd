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
## "state" vao log. AUTO_ATTACK o ep5 moi la placeholder; ep7 danh that (tru HP).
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
## Ep7 (danh that, data-only): noi HitBox vao don danh.
##   - Don danh gio TRU HP: _hold() hen gio `attack_hit_left` (HitBox bat giua
##     animation), het gio thi _resolve_attack_hit() -> apply_damage().
##   - HP ve 0 -> dead + action "death"; BattleHandler go unit khoi tran.
##   - Mana cong sau moi don (MANA_PER_ATTACK, thay stats.mana += ...).
##   - Vet chan melee (attack_smear_effect.tscn cua khoa hoc) duoc mo ta bang
##     attack_fx_* tren BattleUnitData de BattleField ve bang MultiMesh, khong
##     spawn scene / Area2D nao.
##   - Danh xa: khoa hoc ep7 con TODO projectile; ep8 moi co dan bay.
##
## Ep8 (dan xa, data-only):
##   - Don danh xa KHONG hen moc trung nhu melee: ban ngay 1 vien dan
##     (BattleProjectile) tu `_spawn_projectile()`, sat thuong chi tinh khi dan
##     toi diem nham (`_resolve_projectile` -> apply_damage + add_mana).
##   - Projectile cua khoa hoc la Node2D + HitBox + VisibleOnScreenNotifier2D;
##     ban data-only giu nguyen du lieu (from/to/dir/speed/damage/texture) va de
##     BattleField ve bang MultiMesh. Khong co va cham: dan chi trung target da
##     nham, target chet truoc khi dan toi noi thi truot.
##   - attack_anim lay tu UnitStats (vd "shoot" cho cung, "cast" cho phep) nen
##     animation khop voi loai dan; sound moi don cung lay tu UnitStats.
##
## Ep9 (ky nang chu dong, data-only):
##   - Khoa hoc: UnitStats.ability (PackedScene UnitAbility) + UnitAI lang nghe
##     mana_bar_filled -> CastState. Ban data-only thay bang UnitStats.ability
##     (BattleAbility) + State.CAST trong sim: mana day -> dung yen, play
##     animation cast, het `cast_hit_left` thi _execute_ability().
##   - 3 kieu ky nang (BattleAbility.Style):
##       PIERCING_ARROW : 1 dan bay xuyen qua moi enemy tren duong, moi unit chi
##                        trung 1 lan (dan khong dung o target dau tien).
##       ORB_VOLLEY     : trieu hoi N vien bi xoay quanh nguoi ban roi ban ra
##                        (BattleProjectile.set_orbit), moi bi nham 1 enemy.
##       CLEAVE         : chem N o thang truoc mat, sat thuong + day lui 1 o.
##   - Hinh anh ky nang van la du lieu: projectile dung chung lop MultiMesh cua
##     ep8; vet chem la BattleAbilityFx (1 lop MultiMesh / texture, shader
##     battle_ability_fx.gdshader), khong spawn Node2D / Area2D.
##   - Action moi: "cast" (bat dau), "ability" (phat hieu ung), "ability_hit"
##     (1 enemy trung don), "knockback" (bi day lui).

## Cac action (move / target / arrive / state / attack / shoot / projectile_hit /
## projectile_miss / cast / ability / ability_hit / knockback / hurt / death)
## duoc gom vao pending_actions de BattleLog ghi ra JSONL. Khi log tat, mang nay
## van duoc day nhung khong ghi file.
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
## Don danh trung o moc nao cua animation (0..1). Khoa hoc bat HitBox khoang
## nua animation smear; o day animation danh cua sheet dai 0.6s -> trung ~0.3s.
const ATTACK_HIT_RATIO := 0.5
## Chan duoi / tran cho moc trung (giay), tranh delay = 0 hoac dai bat thuong.
const ATTACK_HIT_MIN := 0.05
const ATTACK_HIT_MAX := 0.4
## Do dai vet chan melee (giay) khi ve bang MultiMesh.
const ATTACK_FX_SECONDS := 0.22
## Vi tri ban dan so voi chan unit (pixel man hinh), giong AttackMarker cua khoa
## hoc (ngang nguc). Day them 1 doan ve phia truoc de dan khong bat dau trong nguoi.
const PROJECTILE_SPAWN_OFFSET := Vector2(0, -20)
const PROJECTILE_SPAWN_FORWARD := 10.0
## Ep9: ky nang kich hoat hieu ung o moc nao cua animation cast (0..1).
const CAST_HIT_RATIO := 0.45
## Chan duoi / tran cho thoi gian cast (giay) de tick khong bi 0.
const CAST_MIN := 0.25
const CAST_MAX := 1.2

## false = di 4 huong; true = di 8 huong (khong cat goc).
const MOVE_DIAGONAL := true
## false = chi danh o ke (tren/duoi/trai/phai), cheo KHONG danh; true = ca 8 o.
const ATTACK_DIAGONAL := true

var grid: BattleGrid
var nav := BattleNavigation.new()
var units: Array[BattleUnitData] = []
var running := false
var time := 0.0
## Cac action phat sinh tu lan consume_actions() truoc.
var pending_actions: Array[Dictionary] = []

## Ep8: vien dan dang bay (data-only). BattleField ve MultiMesh, BattleHandler
## truyen mang nay sang field moi frame. Dan da trung / truot bi go ngay.
var projectiles: Array[BattleProjectile] = []
var _projectile_seq := 0

## Ep9: hieu ung hinh anh cua ky nang (vet chem...). Cung data-only: sim tick,
## BattleField ve MultiMesh, het thoi gian thi go.
var ability_fx: Array[BattleAbilityFx] = []
var _fx_seq := 0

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


## Ep7: go cac unit da chet khoi danh sach sau khi BattleHandler xu ly.
## Khong dung set_units(): unit con song giu nguyen target / path / don danh dang
## do, chi unit chet bi bo va slot cua no duoc nha.
func prune_dead() -> void:
	for i in range(units.size() - 1, -1, -1):
		if units[i] == null or units[i].is_dead():
			units.remove_at(i)
	_rebuild_alive()


func tick(delta: float) -> void:
	if not running or grid == null or not grid.is_valid():
		return
	time += delta

	# 0) Dong ho trang thai + cooldown danh + animation danh + moc trung don +
	#    vet chan. Unit da chet dung yen cho BattleHandler go ra.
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

	# 1) Tien cac unit dang di. Chi doi tile khi toi noi.
	for data: BattleUnitData in units:
		if data == null or not data.moving or data.is_dead():
			continue
		if data.tick_move(delta):
			_last_tile[data] = data.move_from_tile
			# path[0] la o vua roi -> bo, path[0] moi = o hien tai.
			if not data.path.is_empty() and data.path[0] == data.move_from_tile:
				data.path.remove_at(0)
			data.anim = "idle"
			_add_action("arrive", data, data.move_from_tile, data.move_tile)

	# 1b) Vien dan (ep8): bay toi diem nham, toi noi thi tru HP target. Lam sau
	#     buoc di chuyen de vi tri unit trong tick nay da cap nhat.
	_tick_projectiles(delta)
	# 1c) Hieu ung ky nang (ep9): vet chem quet + mo dan, het thoi gian thi go.
	_tick_ability_fx(delta)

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


## Ep7: dau nhan sat thuong (HitBox -> HurtBox, data-only). Tru HP target qua
## BattleUnitData.take_damage() va ghi action "hurt" / "death" ra log.
##
## `magic = true` (ky nang / item phep): giam theo magic_resist; con lai giam
## theo armor. Cong thuc 100 / (100 + chi so) de +8 giap khong mien nhiem 100%.
## Sau khi giam, take_damage() an vao lop giap (shield) truoc roi moi tru HP.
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


## Ep13: goi hieu ung "vao tran" cua tung item dang mac. Item thuong khong lam
## gi; item co bonus thi override Item.apply_bonus_effect() (xem dagger_item.gd,
## ring_ring_item.gd) — them item moi khong phai sua ham nay.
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


## Ban 1 vien dan cua ITEM (bonus) vao enemy. Item quyet dinh khi nao ban va
## ban bao nhieu sat thuong; BattleSim chi lo chon target, tao projectile va ghi
## log. `pick_random` = chon enemy bat ky (Ring Ring) thay vi enemy gan nhat
## (Dagger). Chon theo chi so tat dinh, khong dung randi() -> log tai lap duoc.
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
# Quyet dinh cua 1 unit dang dung yen
# ---------------------------------------------------------------------------
func _update_idle_unit(data: BattleUnitData) -> void:
	if data == null or data.is_dead():
		return
	if data.state == BattleUnitData.State.CAST:
		return
	var rng := attack_range_of(data)

	# 1) Da trong tam danh cua target hien tai -> dung lai va danh.
	# Ep9: mana day + co ky nang -> dung ky nang truoc khi danh thuong.
	if _is_valid_target(data, data.target) \
			and nav.in_attack_range(data.tile, data.target.tile, rng):
		if _try_start_cast(data):
			return
		_hold(data)
		return

	# 2) Co ke dich nao khac dang o trong tam danh -> danh luon, khong can di.
	var adjacent := _enemy_in_range(data, rng)
	if adjacent != null:
		_set_target(data, adjacent)
		if _try_start_cast(data):
			return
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


func _start_move(data: BattleUnitData, next_tile: Vector2i,
		duration: float = 0.0) -> void:
	var speed := maxf(data.speed_tiles, 0.1)
	# Dang dung ky nang ma bi day / phai chay -> huy cast (giong roi khoi tam).
	_cancel_cast(data)
	data.attack_anim_left = 0.0
	# Dang giua animation ma phai chay -> don danh do bi huy (HitBox khong kip
	# cham), giong viec roi khoi tam danh giua animation cua khoa hoc.
	data.attack_hit_left = 0.0
	var seconds := duration if duration > 0.0 else 1.0 / speed
	data.start_move(next_tile, grid.to_world(next_tile), seconds)
	_face_move(data, next_tile)
	data.anim = "run"
	_enter_state(data, BattleUnitData.State.CHASE)
	_occ[next_tile] = data
	_add_action("move", data, data.tile, next_tile)


## Huong mat: uu tien quay ve phia target de khong quay lung khi phai vong
## duong; khong co target thi quay theo huong buoc di.
func _face_move(data: BattleUnitData, next_tile: Vector2i) -> void:
	if data.target != null and data.target.tile.x != data.tile.x:
		_face_tile(data, data.target.tile)
		return
	_face_tile(data, next_tile)


## Quay mat ve phia 1 o (flip = true la nhin sang trai). Cung o x thi giu
## nguyen huong, giong FlipSprite cua khoa hoc (sign(dx) == 0 -> khong doi).
func _face_tile(data: BattleUnitData, tile: Vector2i) -> void:
	var dx := tile.x - data.tile.x
	if dx != 0:
		data.flip = dx < 0


## Dung yen o cho hien tai de danh: nha slot da claim, bo path, danh neu het
## cooldown. Ep7: nhip danh + damage lay tu UnitStats; don danh hen gio trung
## (attack_hit_left) roi moi tru HP, va quay mat + ve vet chan ve target.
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
	var target := data.target
	var rng := attack_range_of(data)
	data.attack_cooldown = attack_interval_of(data)
	data.attack_count += 1
	data.attack_anim_left = attack_anim_seconds(data.stats)
	data.anim = attack_anim_of(data)
	if target != null:
		_face_tile(data, _anchor_of(target))
	if rng > 1:
		# Ep8: danh xa ban dan ngay dau animation (Attack.attack cua khoa hoc).
		# Sat thuong tinh khi dan toi noi, khong hen moc trung nhu melee.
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


## Moc don danh trung (HitBox bat giua animation cua khoa hoc).
func attack_hit_delay_of(data: BattleUnitData) -> float:
	if data == null:
		return ATTACK_HIT_MIN
	var seconds := attack_anim_seconds(data.stats)
	if seconds <= 0.0:
		return ATTACK_HIT_MIN
	return clampf(seconds * ATTACK_HIT_RATIO, ATTACK_HIT_MIN, ATTACK_HIT_MAX)


## Don danh trung: tru HP target neu van con trong tam, roi cong mana cho
## nguoi danh (khoa hoc cong mana khi animation danh ket thuc, ke ca khi truot).
func _resolve_attack_hit(data: BattleUnitData) -> void:
	if data == null or data.is_dead():
		return
	var target := data.target
	if _is_valid_target(data, target) \
			and nav.in_attack_range(data.tile, _anchor_of(target),
				attack_range_of(data)):
		apply_damage(data, target, float(attack_damage_of(data)))
	data.add_mana(UnitStats.MANA_PER_ATTACK)


## Bat vet chan melee ve phia target. Chi melee moi ve: danh xa ban
## BattleProjectile (xem _spawn_projectile) chu khong co vet chan.
func _start_attack_fx(data: BattleUnitData, target: BattleUnitData) -> void:
	if data == null or target == null or attack_range_of(data) > 1:
		return
	var dir := target.pos - data.pos
	if dir.length_squared() < 0.0001:
		dir = Vector2.LEFT if data.flip else Vector2.RIGHT
	data.attack_fx_dir = dir.normalized()
	data.attack_fx_duration = ATTACK_FX_SECONDS
	data.attack_fx_left = ATTACK_FX_SECONDS


## Ep8: ban 1 vien dan toi VI TRI target LUC BAN (khong homing), giong
## Projectile.direction = global_position.direction_to(target) cua khoa hoc.
## Hinh anh / goc xoay / toc do lay tu UnitStats de doi dan chi can doi .tres.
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


## Bay tat ca vien dan, go vien nao vua toi diem nham (sau khi resolve).
## Ep9: dan xuyen thau khong dung o target dau tien — moi tick kiem tra cac enemy
## tren doan bay vua roi, tru HP tung unit 1 lan, chi go khi het tam / du target.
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


## Ep9: 1 vien dan xuyen thau bay qua doan [prev_pos, pos], enemy nao nam trong
## ban kinh `hit_radius` quanh doan do thi trung (moi unit 1 lan). Dung hinh hoc
## doan thang de dan bay nhanh khong "nhay qua" unit giua 2 frame.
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
		# Vi tri pixel thuc te cua unit (dang di chuyen thi pos da noi suy, khac
		# voi _anchor_of = o dich) de dan khong "ban vao o dich" cua unit.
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


## Dan toi noi: trung target neu con song (HitBox cham HurtBox -> damage), cong
## mana cho nguoi ban; target chet / mat truoc do thi truot (khong mana), giong
## hitbox khong bao gio cham cua khoa hoc.
## Ep9: dan cua ky nang (p.skill) khong cong mana; action la "ability_hit".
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
# Ep9: ky nang chu dong (CastState + UnitAbility cua khoa hoc -> data-only)
# ---------------------------------------------------------------------------
## Mana day (hoac du mana_cost), co target, dang dung yen -> bat dau cast.
## Tra ve true khi da vao State.CAST (unit khong danh thuong tick nay).
func _try_start_cast(data: BattleUnitData) -> bool:
	if data == null or data.is_dead() or data.stats == null:
		return false
	var ability := data.stats.ability
	if ability == null or data.moving:
		return false
	# Ky nang can muc tieu (huong ban / huong chem), giong ability cua khoa hoc
	# duoc dung khi unit dang trong combat.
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


## Bat dau dung ky nang: tru mana, play animation cast, hen moc phat hieu ung.
## Khoa hoc: CastState.enter() dat mana = 0 va goi ability.use() sau 1 nhip.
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


## Tick 1 unit dang cast: dem lui animation + moc phat hieu ung, het thi ve IDLE.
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


## Huy cast khi phai di chuyen (bi day lui / mat vi tri).
func _cancel_cast(data: BattleUnitData) -> void:
	if data == null:
		return
	data.cast_left = 0.0
	data.cast_hit_left = 0.0
	data.cast_fired = false
	if data.state == BattleUnitData.State.CAST:
		_enter_state(data, BattleUnitData.State.IDLE)


## Phat hieu ung ky nang theo kieu (goi 1 lan giua animation cast).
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


## Sat thuong 1 lan trung cua ky nang. AD/AP da qua modifier cua item + trait.
func ability_damage_of(data: BattleUnitData) -> float:
	if data == null or data.stats == null or data.stats.ability == null:
		return 0.0
	var power := data.modifiers.get_modified_value(
		float(data.stats.ability_power), Modifier.Type.UNIT_AP)
	return data.stats.ability.damage_for_power(data.stats,
		float(attack_damage_of(data)), power)


## Huong ban theo pixel toi target (hoac huong mat neu khong co target).
func _aim_dir(data: BattleUnitData, target: BattleUnitData) -> Vector2:
	var to := data.pos
	if target != null:
		# Nham vao vi tri pixel hien tai cua target (khong phai o dich neu no dang
		# di chuyen), giong Projectile cua khoa hoc chot huong luc ban.
		to = target.pos + PROJECTILE_SPAWN_OFFSET
	var dir := (to - (data.pos + PROJECTILE_SPAWN_OFFSET)).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.LEFT if data.flip else Vector2.RIGHT
	return dir


## Huong theo O toi target (8 huong, gom ca cheo) — dung cho vet chem 3 o
## thang hang. Phai giu ca 2 truc de target dung cheo nam dung tren duong chem.
func _aim_tile_dir(data: BattleUnitData, target: BattleUnitData) -> Vector2i:
	if target == null:
		return Vector2i.LEFT if data.flip else Vector2i.RIGHT
	var delta := grid.to_tile(target.pos) - data.tile
	if delta == Vector2i.ZERO:
		return Vector2i.LEFT if data.flip else Vector2i.RIGHT
	return Vector2i(signi(delta.x), signi(delta.y))


## Tao 1 BattleProjectile cua ky nang (dung chung lop MultiMesh voi dan thuong).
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


## PIERCING_ARROW: 1 mui ten bay xuyen qua moi enemy tren duong, khong homing.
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


## ORB_VOLLEY: trieu hoi N vien bi dung yen quanh nguoi ban (chia deu 1 vong),
## giu `orbit_time` roi lan luot ban thang toi enemy gan nhat. Dan giu huong chot
## luc bay (khong homing), giong ep8.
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
		# Chia deu 1 vong quanh nguoi ban, bat dau tu ben phai de khong che dau.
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


## CLEAVE: chem N o thang truoc mat. Moi enemy trung don bi tru HP va day lui
## (khong xuyen tuong / khong de len unit khac).
func _cast_cleave(data: BattleUnitData, ability: BattleAbility) -> void:
	var dir := _aim_tile_dir(data, data.target)
	var damage := ability_damage_of(data)
	var hit: Array[BattleUnitData] = []
	# Kiem tra theo vi tri pixel: unit dang di chuyen van bi chem khi con trong
	# vung quet (khong phu thuoc o dich cua no).
	# 0.75 o: du de bat unit dang di chuyen giua 2 o (cheo ~0.71 o) nhung van
	# khong cham sang o ke ben (1 o).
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


## Day lui 1 unit theo huong `dir` (toi da ability.knockback_tiles o trong).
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


## Unit (khac `ignore`) dang dung / dang di toi 1 o. Kiem tra ca o hien tai lan o
## dich: unit dang roi o van chiem o do toi khi toi noi, nen khong duoc day vao.
func _unit_on_tile(tile: Vector2i, ignore: BattleUnitData) -> BattleUnitData:
	for other: BattleUnitData in units:
		if other == null or other == ignore or other.is_dead():
			continue
		if other.tile == tile or _anchor_of(other) == tile:
			return other
	return null


## Vet chem: thanh kiem nam trong tay (pivot = can kiem) va quet 1 vong cung
## huong target, khong bay / khong xoay quanh tam anh.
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


## AREA_BURST: No dien rong gay sat thuong + day lui cac enemy xung quanh tam.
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


## Tao hieu ung no dien rong (MultiMesh quad tai tam no + cac hat toa ra).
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


## SPREAD_SHOT: Ban mot chum dan toa ra theo hinh non (phi tieu, mua ten).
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


## Dem lui hieu ung ky nang, go cai nao het thoi gian.
func _tick_ability_fx(delta: float) -> void:
	if ability_fx.is_empty():
		return
	for i in range(ability_fx.size() - 1, -1, -1):
		var fx := ability_fx[i]
		if fx == null or fx.tick(delta):
			ability_fx.remove_at(i)


## Danh sach `count` enemy gan nhat trong `max_tiles` o (on dinh theo id).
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


## Action "ability_hit" cua 1 enemy trung don ky nang (khong phai dan thuong).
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


## Action khi dan (thuong hoac ky nang) trung 1 unit.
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


## Ten animation danh cua unit (ep8): lay tu UnitStats.attack_anim de cung thay
## bang "shoot", phep thay bang "cast"...; thieu stats thi dung ATTACK_ANIM.
func attack_anim_of(data: BattleUnitData) -> String:
	if data == null or data.stats == null or data.stats.attack_anim == "":
		return ATTACK_ANIM
	return data.stats.attack_anim


## Do dai animation danh (giay): so frame cua anim trong sheet / fps mac dinh.
## Dung de biet khi nao tra unit ve "idle" (nen animation danh la one-shot).
## Truyen `stats` de lay dung anim rieng cua unit (ep8); bo trong = ATTACK_ANIM.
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
func _set_target(data: BattleUnitData, target: BattleUnitData) -> void:
	if data.target == target:
		return
	data.target = target
	if target != null:
		_add_action("target", data, data.tile, target.tile)


## Doi trang thai AI (data-only). Moi lan doi ghi 1 action "state" de debug /
## train tu log, thay cho FiniteStateMachine node cua khoa hoc ep5.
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


func _is_valid_target(data: BattleUnitData, target: BattleUnitData) -> bool:
	return target != null and _alive.has(target) and not target.is_dead() \
		and target.team != data.team


## Target gan nhat (theo so o) dang o trong tam danh. Tuong duong
## TargetFinder._set_target cua khoa hoc (nearest), nhung tinh tren luoi va
## khong can group/Area2D. Hoa thi lay id nho hon de on dinh.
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


## Thoi gian giua 2 don (giay) = base_interval / attack_speed, da qua modifier.
## Item / trait cong attack speed (percent DUONG = danh nhanh hon).
## Vi du base 1.0 giay, +12% + 10% -> 1 / 1.22 = 0.82 giay.
func attack_interval_of(data: BattleUnitData) -> float:
	if data == null or data.stats == null:
		return ATTACK_INTERVAL
	var base := data.stats.get_time_between_attacks()
	# get_modified_value(1.0) = 1 + tong percent (+ flat neu co) -> he so toc do.
	var speed := maxf(data.modifiers.get_modified_value(
		1.0, Modifier.Type.UNIT_ATTACK_SPEED), 0.1)
	return maxf(base / speed, 0.05)


## Sat thuong 1 don theo tier + AD modifier. 0 khi thieu stats.
func attack_damage_of(data: BattleUnitData) -> int:
	if data == null or data.stats == null:
		return 0
	var base := float(data.stats.get_attack_damage())
	return maxi(0, roundi(data.modifiers.get_modified_value(
		base, Modifier.Type.UNIT_AD)))


# ---------------------------------------------------------------------------
# Trang thai chung
# ---------------------------------------------------------------------------
func _rebuild_occupancy() -> void:
	_occ.clear()
	for data: BattleUnitData in units:
		if data == null or data.is_dead():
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
