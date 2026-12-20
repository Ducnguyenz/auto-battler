class_name BattleUnitData
extends RefCounted
## Dữ liệu của một unit trong trận — không phải node, không có _process riêng.
## Unit trước trận là UnitRec; khi bắt đầu trận chỉ copy dữ liệu cần thiết sang đây. BattleSim tick tất cả cùng lúc, BattleField vẽ tất cả bằng MultiMesh/shader.
## Trạng thái AI: IDLE (chưa có target/đang chờ thử lại), CHASE (đang đi tới slot quanh target), STUCK (bước tiếp bị chắn), AUTO_ATTACK (đang đứng trong tầm đánh).
## Chuyển trạng thái do BattleSim quyết định; mỗi lần đổi state đều ghi một action "state" vào log để train/debug từ JSONL.
## Đòn đánh trừ HP qua BattleSim.apply_damage() đúng lúc animation đánh vừa trúng (`attack_hit_left` về 0); HP về 0 thì chết và bị gỡ khỏi trận. Mana cộng sau mỗi đòn (MANA_PER_ATTACK).
## Viên đạn không nằm trên BattleUnitData mà là BattleProjectile riêng trong BattleSim.projectiles.
## Kỹ năng: mana đầy -> State.CAST, `cast_left` đếm lùi animation cast, `cast_hit_left` là mốc phát hiệu ứng, `cast_fired` tránh phát hai lần.
signal hurt(dealt: float)
signal health_reached_zero
signal mana_bar_filled

## Thời gian unit chớp đỏ sau khi nhận sát thương (giây).
const HURT_FLASH_SECONDS := 0.18

enum State {
	IDLE,
	CHASE,
	STUCK,
	AUTO_ATTACK,
	## Đang đứng yên dùng kỹ năng. Mana bị trừ lúc bắt đầu; hết animation cast thì quay lại IDLE/CHASE.
	CAST,
}

var stats: UnitStats
var team: UnitStats.Team = UnitStats.Team.PLAYER
## UnitRec nguồn (null với enemy / khi build tay). Dùng để đổi trang bị giữa trận: sửa UnitRec xong thì cập nhật ngược lại BattleUnitData này.
var source_rec: UnitRec

## Trang bị đang mặc (copy từ UnitRec khi vào trận). Tối đa 3 (xem ItemBench).
var items: Array[ItemInstance] = []
## Source của từng item đã cộng vào `modifiers` (để gỡ ra khi đổi trang bị).
var applied_item_sources: Array[String] = []
## Modifier của item + trait bonus. Chỉ sống trong trận này.
var modifiers := UnitModifiers.new()
## Bonus chờ kích hoạt khi HP xuống dưới ngưỡng (Viking).
var pending_trait_bonuses: Array[TraitBonus] = []
## Source của các bonus đã kích hoạt (tránh cộng hai lần).
var activated_trait_bonuses: Array[String] = []
## Màu nhuộm (Viking). BattleField hiện chưa đọc, để sẵn cho UI sau.
var tint := Color.WHITE

## ID duy nhất trong trận (lấy từ UnitRec.id, enemy được cấp riêng).
var id := 0

## Vị trí thế giới (pixel). BattleField vẽ theo trường này mỗi frame.
var pos := Vector2.ZERO
## Ô trên lưới trận chung 16x14, không phải toạ độ local của một sân.
var tile := Vector2i(-1, -1)
## Ô lúc bắt đầu trận (dùng cho log/đối chiếu, không phải ô khôi phục).
var home_tile := Vector2i(-1, -1)

## Target hiện tại (data-only). Null = chưa có target.
var target: BattleUnitData
## Path BFS tới slot đang đứng để đánh (slot quanh target). Phần tử đầu là ô hiện tại. Chủ yếu để debug/log.
var path: Array[Vector2i] = []

## Trạng thái di chuyển nội suy giữa hai tâm ô.
var moving := false
var move_from := Vector2.ZERO
var move_to := Vector2.ZERO
var move_from_tile := Vector2i(-1, -1)
var move_tile := Vector2i(-1, -1)
var move_t := 0.0
var move_duration := 0.0
## Tốc độ di chuyển tính theo số ô/giây (BattleSim gán khi setup).
var speed_tiles := 3.0

## Trạng thái hiển thị ban đầu; BattleField sẽ đổi khi có logic.
var anim := "idle"
var anim_frame := 0
var flip := false
var phase := 0.0

## Thanh HP/mana/stamina (đơn vị thực: HP/mana từ UnitStats, stamina 0..100).
var hp := 67.0
var hp_max := 100.0
## Lớp "giáp/máu trắng" (item shield): ăn sát thương trước khi trừ HP. Chỉ tồn tại trong trận, reset về 0 mỗi trận.
var shield := 0.0
var shield_max := 0.0
## > 0 = unit đang chớp đỏ (BattleField đọc để tô màu).
var hurt_flash_left := 0.0
var mp := 45.0
var mp_max := 100.0
var stamina := 100.0
var stamina_max := 100.0
## HP đã về 0. BattleHandler gỡ unit khỏi trận ngay sau tick phát hiện dead; take_damage() không trừ thêm khi đã chết.
var dead := false

## Chỉ số instance trong mesh của BattleField (field cập nhật khi vẽ).
var slot := -1

## Trạng thái AI hiện tại + thời gian đã ở trạng thái đó (giây).
var state: State = State.IDLE
var state_time := 0.0

## Attack (đòn đánh thật). BattleSim trừ attack_cooldown mỗi tick; hết cooldown thì đánh một lần.
var attack_cooldown := 0.0
var attack_count := 0
## Thời gian còn lại của animation đánh (giây). > 0 = đang ở anim "attack".
var attack_anim_left := 0.0
## Thời gian còn lại tới lúc đòn đánh trúng (giây). Dùng mốc này để gọi apply_damage().
var attack_hit_left := 0.0

## Vết chém melee. BattleField vẽ bằng MultiMesh: > 0 = đang hiện, attack_fx_dir = hướng đánh theo pixel.
var attack_fx_left := 0.0
var attack_fx_duration := 0.0
var attack_fx_dir := Vector2.ZERO

## ---- Kỹ năng -------------------------------------------------------------
## Thời gian còn lại của animation dùng kỹ năng (giây). > 0 = đang CAST.
var cast_left := 0.0
## Thời gian còn lại tới lúc kỹ năng phát hiệu ứng (sát thương/đạn).
var cast_hit_left := 0.0
## Kỹ năng đã kích hoạt hiệu ứng chưa (tránh phát hai lần khi tick nhạy).
var cast_fired := false


## Tạo dữ liệu trận cho một unit với bản sao stats riêng để trận không sửa resource gốc.
func _init(p_stats: UnitStats = null, p_team: UnitStats.Team = UnitStats.Team.PLAYER) -> void:
	# Mỗi unit trong trận có bản sao stats riêng để trận không sửa resource gốc (cùng lý do UnitRec duplicate stats).
	stats = p_stats.duplicate() as UnitStats if p_stats != null else null
	team = p_team
	if stats != null:
		# Bắt đầu trận với HP/mana đầy đủ. Enemy cũng đi qua đây nên không cần đặt tay ở roster.
		hp_max = float(stats.get_max_health())
		hp = hp_max
		mp_max = float(stats.max_mana)
		mp = float(stats.starting_mana)


## Tỉ lệ HP hiện tại (0..1).
func hp_ratio() -> float:
	return clampf(hp / maxf(hp_max, 0.001), 0.0, 1.0)


## Tỉ lệ lớp giáp còn lại (0..1) — BattleField vẽ overlay trắng trên thanh HP.
func shield_ratio() -> float:
	return clampf(shield / maxf(shield_max, 0.001), 0.0, 1.0)


## Cộng thêm lớp giáp (item Shield). Gọi lúc gắn trang bị trước trận.
func add_shield(amount: float) -> void:
	if amount <= 0.0:
		return
	shield_max += amount
	shield += amount


## Bỏ toàn bộ lớp giáp (dùng khi áp lại item: shield chỉ đến từ item đang mặc).
func reset_shield() -> void:
	shield = 0.0
	shield_max = 0.0


## Áp (lại) toàn bộ item đang mặc: gỡ modifier của lần trước rồi cộng lại theo `items`.
## Nhờ vậy đổi/tháo item giữa trận chỉ cần gọi lại hàm này. Trait bonus không bị đụng tới vì chúng dùng source riêng.
func apply_item_loadout() -> void:
	for source: String in applied_item_sources:
		modifiers.remove_source(source)
	applied_item_sources.clear()
	reset_shield()
	for stack: ItemInstance in items:
		if stack == null or stack.item == null:
			continue
		var source := stack.source_id()
		stack.item.apply_modifiers(self, source)
		applied_item_sources.append(source)
	refresh_max_stats()


## Mana có sẵn lúc bắt đầu trận: starting_mana của UnitStats + item START_MANA.
func starting_mana_value() -> float:
	if stats == null:
		return 0.0
	var start := modifiers.get_modified_value(
		float(stats.starting_mana), Modifier.Type.UNIT_START_MANA)
	return clampf(start, 0.0, mp_max)


## Đặt mana về đúng "mana có sẵn" (gọi một lần lúc vào trận, sau khi đã áp item/trait và refresh_max_stats). Không gọi giữa trận để không nạp lại mana.
func apply_starting_mana() -> void:
	if stats == null:
		return
	mp = starting_mana_value()


## Độ chớp đỏ 0..1 để shader nhuộm màu khi vừa nhận đòn.
func hurt_flash_ratio() -> float:
	return clampf(hurt_flash_left / HURT_FLASH_SECONDS, 0.0, 1.0)


## Áp modifier vào HP/mana tối đa. Gọi sau khi copy item + trait bonus lúc vào trận; giữ nguyên tỉ lệ HP hiện tại (lúc bắt đầu trận luôn 100%).
func refresh_max_stats() -> void:
	if stats == null:
		return
	var old_hp_max := maxf(hp_max, 0.001)
	var old_mp_max := maxf(mp_max, 0.001)
	var hp_ratio_before := hp / old_hp_max
	var mp_ratio_before := mp / old_mp_max
	hp_max = maxf(1.0, modifiers.get_modified_value(
		float(stats.get_max_health()), Modifier.Type.UNIT_MAXHEALTH))
	mp_max = maxf(0.0, modifiers.get_modified_value(
		float(stats.max_mana), Modifier.Type.UNIT_MAXMANA))
	hp = clampf(hp_max * hp_ratio_before, 0.0, hp_max)
	mp = clampf(mp_max * mp_ratio_before, 0.0, mp_max)


## Kích hoạt các trait bonus theo ngưỡng HP (Viking). Gọi sau khi bị trừ HP.
func try_activate_trait_bonuses() -> void:
	if pending_trait_bonuses.is_empty():
		return
	var remain: Array[TraitBonus] = []
	for bonus: TraitBonus in pending_trait_bonuses:
		if bonus != null and bonus.should_activate(self):
			bonus.apply_now(self)
		elif bonus != null:
			remain.append(bonus)
	pending_trait_bonuses = remain


## Giáp hiện tại đã qua modifier (0 nếu chưa có stats).
func armor_value() -> float:
	if stats == null:
		return 0.0
	return modifiers.get_modified_value(float(stats.armor), Modifier.Type.UNIT_ARMOR)


## Kháng phép hiện tại đã qua modifier (0 nếu chưa có stats).
func magic_resist_value() -> float:
	if stats == null:
		return 0.0
	return modifiers.get_modified_value(float(stats.magic_resist),
		Modifier.Type.UNIT_MAGICRESIST)


## Tỉ lệ mana hiện tại (0..1).
func mp_ratio() -> float:
	return clampf(mp / maxf(mp_max, 0.001), 0.0, 1.0)


## Tỉ lệ stamina hiện tại (0..1).
func stamina_ratio() -> float:
	return clampf(stamina / maxf(stamina_max, 0.001), 0.0, 1.0)


## Tiến độ vết chém melee 0..1 (0 = vừa bắt đầu, 1 = xong/không vẽ).
func attack_fx_progress() -> float:
	if attack_fx_left <= 0.0 or attack_fx_duration <= 0.0:
		return 1.0
	return clampf(1.0 - attack_fx_left / attack_fx_duration, 0.0, 1.0)


## Đã chết (HP về 0) hay chưa. BattleHandler dùng để gỡ unit khỏi trận.
func is_dead() -> bool:
	return dead


## Nhận sát thương. Trả về lượng sát thương thực sự bị hấp thu (giáp + HP): 0 khi đã chết / damage <= 0.
## Lớp giáp (shield) ăn trước: còn giáp thì HP không đổi. Hết giáp mới trừ HP.
func take_damage(amount: float) -> float:
	if dead or amount <= 0.0:
		return 0.0
	var remaining := amount
	var absorbed := 0.0
	# 1) Ăn vào lớp giáp trước.
	if shield > 0.0:
		var blocked := minf(shield, remaining)
		shield -= blocked
		remaining -= blocked
		absorbed += blocked
	# 2) Còn lại mới trừ HP.
	if remaining > 0.0:
		var dealt := minf(hp, remaining)
		hp -= dealt
		absorbed += dealt
	if absorbed > 0.0:
		hurt_flash_left = HURT_FLASH_SECONDS
		hurt.emit(absorbed)
	if hp <= 0.0:
		hp = 0.0
		dead = true
		health_reached_zero.emit()
	else:
		# Viking: khi HP xuống ≤ ngưỡng thì cộng thưởng một lần.
		try_activate_trait_bonuses()
	return absorbed


## Cộng mana. Báo mana_bar_filled đúng một lần khi vừa đầy.
func add_mana(amount: int) -> void:
	if dead or amount == 0:
		return
	var before := mp
	mp = clampf(mp + float(amount), 0.0, mp_max)
	if before < mp_max and mp >= mp_max:
		mana_bar_filled.emit()


## Tên trạng thái để ghi log/hiện debug ("IDLE", "CHASE", ...).
func state_name() -> String:
	return State.keys()[state]


## Đang trong tầm đánh (đứng yên để đánh) hay không.
func is_attacking() -> bool:
	return state == State.AUTO_ATTACK


## Đang dùng kỹ năng không.
func is_casting() -> bool:
	return state == State.CAST or cast_left > 0.0


## Bắt đầu đi từ `pos` hiện tại tới tâm ô `next_tile`.
## Không đổi `tile` ngay: chỉ đổi khi tick_move() tới nơi, để occupancy/BFS vẫn thấy unit ở ô cũ trong lúc đang đi.
func start_move(next_tile: Vector2i, world_to: Vector2, duration: float) -> void:
	move_from = pos
	move_to = world_to
	move_from_tile = tile
	move_tile = next_tile
	move_t = 0.0
	move_duration = maxf(duration, 0.0001)
	moving = true


## Tick di chuyển. Trả về true khi vừa tới ô đích.
func tick_move(delta: float) -> bool:
	if not moving:
		return false
	move_t = minf(1.0, move_t + delta / move_duration)
	pos = move_from.lerp(move_to, move_t)
	if move_t >= 1.0:
		moving = false
		pos = move_to
		tile = move_tile
		return true
	return false
