class_name BattleUnitData
extends RefCounted
## Du lieu cua 1 unit TRONG TRAN. Khong phai node, khong co _process rieng.
##
## Unit truoc tran la UnitRec (components/unit_rec.gd). Khi bat dau tran chi
## copy du lieu can thiet sang day; BattleSim tick tat ca cung luc,
## con BattleField ve tat ca bang MultiMesh/shader.
##
## Trang thai AI (thay cho FiniteStateMachine + State node cua khoa hoc ep5):
##   IDLE        : chua co target / dang cho thu lai
##   CHASE       : dang co plan va dang di toi slot quanh target
##   STUCK       : co plan nhung buoc ke tiep bi unit khac chan
##   AUTO_ATTACK : dang dung trong tam danh (ep7: danh that, tru HP target)
##
## Chuyen trang thai do BattleSim quyet dinh. Moi lan doi state deu ghi 1 action
## "state" vao log nen sau nay co the train / debug tu JSONL.
##
## Ep6 (HitBox / HurtBox, data-only):
## Khoa hoc gan HitBox (Area2D, co `damage`) vao don danh va HurtBox (Area2D) vao
## tung unit:
##   HitBox.area_entered -> HurtBox.hurt(damage) -> stats.health -= damage
##   (stats.health ve 0 -> health_reached_zero -> unit bi xoa)
## Ban data-only thay cap Area2D do bang 2 dau:
##   - `damage` di kem action "attack" (BattleSim.attack_damage_of())
##   - take_damage() la dau nhan sat thuong (thay HurtBox.hurt), add_mana() thay
##     stats.mana += MANA_PER_ATTACK.
##
## Ep7 (danh that, data-only): don danh gio tru HP qua BattleSim.apply_damage()
## dung luc animation danh vua trung (`attack_hit_left` ve 0). HP ve 0 ->
## health_reached_zero -> BattleHandler go unit khoi tran. Mana cong sau moi
## don (MANA_PER_ATTACK). Vet chan melee duoc ve bang MultiMesh (xem
## `attack_fx_*`), khong spawn scene nhu attack_smear_effect.tscn cua khoa hoc.
##
## Ep8 (dan xa): vien dan KHONG nam tren BattleUnitData ma la BattleProjectile
## rieng trong BattleSim.projectiles (co the nhieu vien dang bay cua cung 1
## unit). Unit chi can `attack_anim` / projectile config tu UnitStats.
##
## Ep9 (ky nang): mana day -> State.CAST, `cast_left` dem lui animation cast,
## `cast_hit_left` la moc phat hieu ung (BattleSim._execute_ability), `cast_fired`
## tranh phat 2 lan. Ky nang nam trong UnitStats.ability (BattleAbility), khong
## phai node UnitAbility nhu khoa hoc.
signal hurt(dealt: float)
signal health_reached_zero
signal mana_bar_filled

## Thoi gian unit chop do sau khi nhan sat thuong (giay).
const HURT_FLASH_SECONDS := 0.18

enum State {
	IDLE,
	CHASE,
	STUCK,
	AUTO_ATTACK,
	## Ep9: dang dung yen dung ky nang (thay CastState cua khoa hoc). Mana bi tru
	## luc bat dau; het animation cast thi quay lai IDLE/CHASE.
	CAST,
}

var stats: UnitStats
var team: UnitStats.Team = UnitStats.Team.PLAYER
## UnitRec nguon (null voi enemy / khi build tay). Dung de doi trang bi giua
## tran: sua UnitRec xong thi cap nhat nguoc lai BattleUnitData nay.
var source_rec: UnitRec

## Trang bi dang mac (copy tu UnitRec khi vao tran). Toi da 3 (xem ItemBench).
var items: Array[ItemInstance] = []
## Source cua tung item da cong vao `modifiers` (de go ra khi doi trang bi).
var applied_item_sources: Array[String] = []
## Modifier cua item + trait bonus. Chi song trong tran nay.
var modifiers := UnitModifiers.new()
## Bonus cho kich hoat khi HP xuong duoi nguong (Viking).
var pending_trait_bonuses: Array[TraitBonus] = []
## Source cua cac bonus da kich hoat (tranh cong 2 lan).
var activated_trait_bonuses: Array[String] = []
## Mau nhuom (Viking). BattleField hien chua doc, de san cho UI sau.
var tint := Color.WHITE

## ID duy nhat trong tran (lay tu UnitRec.id, enemy duoc cap rieng).
var id := 0

## Vi tri the gioi (pixel). BattleField ve theo truong nay moi frame.
var pos := Vector2.ZERO
## O tren BATTLE GRID CHUNG 16x14, khong phai toa do local cua 1 san.
var tile := Vector2i(-1, -1)
## O luc bat dau tran (dung cho log / doi chieu, khong phai o restore).
var home_tile := Vector2i(-1, -1)

## Target hien tai (data-only). Null = chua co target.
var target: BattleUnitData
## Path BFS toi slot dang dung de danh (slot quanh target). Phan tu dau la o
## hien tai. Chu yeu de debug / log.
var path: Array[Vector2i] = []

## Trang thai di chuyen noi suy giua 2 tam o.
var moving := false
var move_from := Vector2.ZERO
var move_to := Vector2.ZERO
var move_from_tile := Vector2i(-1, -1)
var move_tile := Vector2i(-1, -1)
var move_t := 0.0
var move_duration := 0.0
## Toc do di chuyen tinh theo so o / giay (BattleSim gan khi setup).
var speed_tiles := 3.0

## Trang thai hien thi ban dau; BattleField se doi khi co logic.
var anim := "idle"
var anim_frame := 0
var flip := false
var phase := 0.0

## Thanh HP/mana/stamina (don vi thuc: HP/mana tu UnitStats, stamina 0..100).
var hp := 67.0
var hp_max := 100.0
## Lop "giap/mau trang" (item shield): an sat thuong TRUOC khi tru HP.
## Chi ton tai trong tran, reset ve 0 moi tran (BattleUnitData tao moi).
var shield := 0.0
var shield_max := 0.0
## > 0 = unit dang chop do (BattleField doc de to mau).
var hurt_flash_left := 0.0
var mp := 45.0
var mp_max := 100.0
var stamina := 100.0
var stamina_max := 100.0
## HP da ve 0. BattleHandler go unit khoi tran ngay sau tick phat hien dead;
## take_damage() khong tru them khi da chet.
var dead := false

## Chi so instance trong mesh cua BattleField (field cap nhat khi ve).
var slot := -1

## Trang thai AI hien tai + thoi gian da o trang thai do (giay).
var state: State = State.IDLE
var state_time := 0.0

## Attack (ep7: don danh that).
## BattleSim tru attack_cooldown moi tick; het cooldown thi danh 1 lan.
var attack_cooldown := 0.0
var attack_count := 0
## Thoi gian con lai cua animation danh (giay). > 0 = dang o anim "attack".
var attack_anim_left := 0.0
## Thoi gian con lai toi luc don danh TRUNG (giay). Khoa hoc bat HitBox giua
## animation; ban data-only dung moc nay de goi apply_damage().
var attack_hit_left := 0.0

## Vet chan melee (thay attack_smear_effect.tscn cua khoa hoc). BattleField ve
## bang MultiMesh: > 0 = dang hien, attack_fx_dir = huong danh theo pixel.
var attack_fx_left := 0.0
var attack_fx_duration := 0.0
var attack_fx_dir := Vector2.ZERO

## ---- Ep9: ky nang (thay CastState + UnitAbility cua khoa hoc) --------------
## Thoi gian con lai cua animation dung ky nang (giay). > 0 = dang CAST.
var cast_left := 0.0
## Thoi gian con lai toi luc ky nang phat hieu ung (sat thuong / dan).
var cast_hit_left := 0.0
## Ky nang da kich hoat hieu ung chua (tranh phat 2 lan khi tick nhay).
var cast_fired := false


func _init(p_stats: UnitStats = null, p_team: UnitStats.Team = UnitStats.Team.PLAYER) -> void:
	# Moi unit trong tran co ban sao stats rieng de tran khong sua resource goc
	# (cung ly do UnitRec duplicate stats).
	stats = p_stats.duplicate() as UnitStats if p_stats != null else null
	team = p_team
	if stats != null:
		# Bat dau tran voi HP/mana day du (giong reset_health/reset_mana cua
		# khoa hoc ep6). Enemy cung di qua day nen khong can set tay o roster.
		hp_max = float(stats.get_max_health())
		hp = hp_max
		mp_max = float(stats.max_mana)
		mp = float(stats.starting_mana)


func hp_ratio() -> float:
	return clampf(hp / maxf(hp_max, 0.001), 0.0, 1.0)


## Ti le lop giap con lai (0..1) - BattleField ve overlay trang tren thanh HP.
func shield_ratio() -> float:
	return clampf(shield / maxf(shield_max, 0.001), 0.0, 1.0)


## Cong them lop giap (item Shield). Goi luc gan trang bi truoc tran.
func add_shield(amount: float) -> void:
	if amount <= 0.0:
		return
	shield_max += amount
	shield += amount


## Bo toan bo lop giap (dung khi ap lai item: shield chi den tu item dang mac).
func reset_shield() -> void:
	shield = 0.0
	shield_max = 0.0


## Ap (lai) TOAN BO item dang mac: go modifier cua lan truoc roi cong lai theo
## `items`. Nho vay doi / thao item giua tran chi can goi lai ham nay.
## Trait bonus khong bi dung toi vi chung dung source rieng.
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


## Mana co san luc bat dau tran: starting_mana cua UnitStats + item START_MANA.
func starting_mana_value() -> float:
	if stats == null:
		return 0.0
	var start := modifiers.get_modified_value(
		float(stats.starting_mana), Modifier.Type.UNIT_START_MANA)
	return clampf(start, 0.0, mp_max)


## Dat mana ve dung "mana co san" (goi 1 lan luc vao tran, SAU khi da ap item /
## trait va refresh_max_stats). Khong goi giua tran de khong nap lai mana.
func apply_starting_mana() -> void:
	if stats == null:
		return
	mp = starting_mana_value()


## Do chop do 0..1 de shader nhuom mau khi vua nhan don.
func hurt_flash_ratio() -> float:
	return clampf(hurt_flash_left / HURT_FLASH_SECONDS, 0.0, 1.0)


## Ap modifier vao HP/mana toi da. Goi sau khi copy item + trait bonus luc vao
## tran; giu nguyen ti le HP hien tai (luc bat dau tran luon 100%).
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


## Kich hoat cac trait bonus theo nguong HP (Viking). Goi sau khi bi tru HP.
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


func armor_value() -> float:
	if stats == null:
		return 0.0
	return modifiers.get_modified_value(float(stats.armor), Modifier.Type.UNIT_ARMOR)


func magic_resist_value() -> float:
	if stats == null:
		return 0.0
	return modifiers.get_modified_value(float(stats.magic_resist),
		Modifier.Type.UNIT_MAGICRESIST)


func mp_ratio() -> float:
	return clampf(mp / maxf(mp_max, 0.001), 0.0, 1.0)


func stamina_ratio() -> float:
	return clampf(stamina / maxf(stamina_max, 0.001), 0.0, 1.0)


## Tien do vet chan melee 0..1 (0 = vua bat dau, 1 = xong / khong ve).
func attack_fx_progress() -> float:
	if attack_fx_left <= 0.0 or attack_fx_duration <= 0.0:
		return 1.0
	return clampf(1.0 - attack_fx_left / attack_fx_duration, 0.0, 1.0)


## Da chet (HP ve 0) hay chua. BattleHandler dung de go unit khoi tran.
func is_dead() -> bool:
	return dead


## Nhan sat thuong (thay HurtBox.hurt cua khoa hoc). Tra ve luong sat thuong
## thuc su bi hap thu (giap + HP): 0 khi da chet / damage <= 0.
##
## Lop giap (shield) an TRUOC: con giap thi HP khong doi. Het giap moi tru HP.
## Thanh HP tren man hinh doc thang hp_ratio() / shield_ratio() nen khong can
## signal de ve lai.
func take_damage(amount: float) -> float:
	if dead or amount <= 0.0:
		return 0.0
	var remaining := amount
	var absorbed := 0.0
	# 1) An vao lop giap truoc.
	if shield > 0.0:
		var blocked := minf(shield, remaining)
		shield -= blocked
		remaining -= blocked
		absorbed += blocked
	# 2) Con lai moi tru HP.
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
		# Viking: khi HP xuong <= nguong thi cong bonus 1 lan.
		try_activate_trait_bonuses()
	return absorbed


## Cong mana (thay stats.mana += MANA_PER_ATTACK cua khoa hoc). Bao
## mana_bar_filled dung 1 lan khi vua day, giong UnitStats._set_mana.
func add_mana(amount: int) -> void:
	if dead or amount == 0:
		return
	var before := mp
	mp = clampf(mp + float(amount), 0.0, mp_max)
	if before < mp_max and mp >= mp_max:
		mana_bar_filled.emit()


## Ten trang thai de ghi log / hien debug ("IDLE", "CHASE", ...).
func state_name() -> String:
	return State.keys()[state]


## Dang trong tam danh (dung yen de danh) hay khong.
func is_attacking() -> bool:
	return state == State.AUTO_ATTACK


## Dang dung ky nang (ep9).
func is_casting() -> bool:
	return state == State.CAST or cast_left > 0.0


## Bat dau di tu `pos` hien tai toi tam o `next_tile`.
## Khong doi `tile` ngay: chi doi khi tick_move() toi noi, de occupancy / BFS
## van thay unit o o cu trong luc dang di.
func start_move(next_tile: Vector2i, world_to: Vector2, duration: float) -> void:
	move_from = pos
	move_to = world_to
	move_from_tile = tile
	move_tile = next_tile
	move_t = 0.0
	move_duration = maxf(duration, 0.0001)
	moving = true


## Tick di chuyen. Tra ve true khi vua toi o dich.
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
