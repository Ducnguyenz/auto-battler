class_name BattleProjectile
extends RefCounted
## Du lieu 1 vien dan dang bay (ep8). Khong phai node, khong co _process rieng:
## BattleSim tick tat ca, BattleField ve bang MultiMesh.
##
## Khoa hoc ep8 (components/projectile.gd):
##   - Projectile la Node2D co speed, bay theo `direction` chot luc ban
##     (direction = global_position.direction_to(target)) toi VI TRI target LUC
##     BAN, khong homing.
##   - HitBox cua dan cham HurtBox nao thi tru HP unit do; hitbox.hit ->
##     AutoAttackState._on_attack_hit() (cong mana + bao target_died).
##   - Ra khoi man hinh (VisibleOnScreenNotifier2D) hoac cham -> queue_free.
##
## Ban data-only thay cac node do bang:
##   - `BattleSim.projectiles` giu cac vien dan, tick theo delta.
##   - Diem den `to_pos` chot luc ban (giong huong co dinh cua khoa hoc).
##   - Toi diem den ma target con song -> trung: BattleSim.apply_damage() +
##     add_mana() cho nguoi ban. Target da chet / khong con hop le -> truot.
##   - BattleField ve bang 1 MultiMesh / 1 texture (khong spawn scene, khong
##     Area2D), texture + goc xoay lay tu UnitStats (xem get_projectile_*).
##
## Vi khong co va cham vat ly nen dan thuong KHONG the trung unit khac tren duong
## bay; no chi trung dung target da nham.
##
## Ep9 (dan cua ky nang): them 2 kha nang du lieu
##   - `pierce` = true: dan xuyen qua moi enemy tren doan bay, moi unit 1 lan
##     (BattleSim._pierce_hits kiem tra doan prev_pos -> pos).
##   - `set_hold()`: bi cua ORB_VOLLEY duoc trieu hoi dung yen quanh nguoi ban
##     `launch_delay` giay roi moi bay toi `to_pos` da chot (khong homing).
## Ca 2 van chi la du lieu + 1 instance MultiMesh, khong node / Area2D.

var id := 0
## Nguoi ban / target. Target co the da chet hoac bi go khoi tran khi dan toi noi.
var source: BattleUnitData
var target: BattleUnitData
var team: UnitStats.Team = UnitStats.Team.PLAYER

var from_pos := Vector2.ZERO
## Diem nham, chot luc ban (pixel the gioi).
var to_pos := Vector2.ZERO
var pos := Vector2.ZERO
var dir := Vector2.RIGHT
var distance := 0.0
var traveled := 0.0
## Pixel / giay (da doi tu o/giay bang cell_size luc ban).
var speed := 0.0
var damage := 0.0

## Hinh anh: lay tu UnitStats.get_projectile_* (arrow / orb / texture rieng).
var texture: Texture2D
## Huong goc cua texture so voi huong bay (radian). Mui ten 28.png chi ve cheo
## len phai nen = -45 do; orb tron nen = 0.
var angle_offset := 0.0
var rotates := true
var visual_scale := 1.0

## Da trung target (chi de test / log).
var hit := false

## Toc do tu xoay quanh tam (radian / giay). Dung cho phi tieu Ninja (Shuriken).
var spin_speed := 0.0
var current_spin := 0.0

## ---- Ep9: dan cua ky nang -------------------------------------------------
## true = dan xuyen qua moi enemy tren duong bay (khong dung o target dau tien).
var pierce := false
## Id cac unit da bi vien dan nay tru HP (moi unit chi trung 1 lan).
var hit_ids := {}
## So enemy toi da bi xuyen qua. 0 = khong gioi han.
var max_targets := 0
## Ban kinh cham khi bay qua 1 unit (pixel).
var hit_radius := 13.0
## true = dan do ky nang ban ra (chi de phan biet trong log / test).
var skill := false
## Ten kieu ky nang de ghi log (vd "PIERCING_ARROW"); rong = dan thuong.
var style_name := ""
## Vi tri o dau tick truoc (de kiem tra va cham theo doan thang khi xuyen).
var prev_pos := Vector2.ZERO

## Cac bi cua ORB_VOLLEY duoc trieu hoi dung yen quanh nguoi ban `launch_delay`
## giay roi moi bay. Trong luc giu, pos = hold_center + ban kinh * (cos, sin).
var launch_delay := 0.0
var hold_center := Vector2.ZERO
var hold_radius := 0.0
var hold_angle := 0.0


func setup(p_id: int, p_source: BattleUnitData, p_target: BattleUnitData,
		p_team: UnitStats.Team, p_from: Vector2, p_to: Vector2,
		p_speed_px: float, p_damage: float) -> void:
	id = p_id
	source = p_source
	target = p_target
	team = p_team
	from_pos = p_from
	to_pos = p_to
	pos = p_from
	var delta := to_pos - from_pos
	distance = delta.length()
	if distance < 0.0001:
		dir = Vector2.RIGHT
		distance = 0.0
	else:
		dir = delta / distance
	speed = maxf(p_speed_px, 1.0)
	damage = p_damage
	hit = false
	traveled = 0.0
	pierce = false
	hit_ids.clear()
	max_targets = 0
	hit_radius = 13.0
	skill = false
	style_name = ""
	prev_pos = p_from
	launch_delay = 0.0
	hold_center = Vector2.ZERO
	hold_radius = 0.0
	hold_angle = 0.0


## Ep9: dat vien bi dung yen o quanh `center` (goc `angle`, ban kinh `radius`)
## trong `delay` giay roi moi bay toi `to_pos` (da chot luc tao). Khong xoay —
## chi trieu hoi quanh nguoi ban roi ban thang.
func set_hold(center: Vector2, radius: float, angle: float,
		delay: float) -> void:
	hold_center = center
	hold_radius = maxf(radius, 0.0)
	hold_angle = angle
	launch_delay = maxf(delay, 0.0)
	pos = hold_center + Vector2.from_angle(hold_angle) * hold_radius


## Dan dang duoc giu quanh nguoi ban (chua bay).
func is_held() -> bool:
	return launch_delay > 0.0


## Chuyen tu vi tri hien tai (`pos`, cuoi vong xoay) toi `to_pos` da chot.
func _begin_flight() -> void:
	from_pos = pos
	var delta := to_pos - from_pos
	distance = delta.length()
	if distance < 0.0001:
		dir = Vector2.RIGHT
		distance = 0.0
	else:
		dir = delta / distance
	traveled = 0.0


## 0..1 tien do bay (1 = da toi diem nham).
func progress() -> float:
	if distance <= 0.0001:
		return 1.0
	return clampf(traveled / distance, 0.0, 1.0)


## Bay them delta giay. Tra ve true khi vua toi diem nham (hoac het delay xoay).
func tick(delta: float) -> bool:
	prev_pos = pos
	if spin_speed != 0.0:
		current_spin += spin_speed * delta
	if launch_delay > 0.0:
		launch_delay = maxf(0.0, launch_delay - delta)
		pos = hold_center + Vector2.from_angle(hold_angle) * hold_radius
		if launch_delay > 0.0:
			return false
		_begin_flight()
	if distance <= 0.0001:
		pos = to_pos
		return true
	traveled = minf(distance, traveled + speed * delta)
	pos = from_pos + dir * traveled
	return traveled >= distance


## Goc xoay de ve texture: huong bay - goc goc cua anh (+ spin neu co).
func visual_rotation() -> float:
	if not rotates:
		return 0.0
	return dir.angle() - angle_offset + current_spin
