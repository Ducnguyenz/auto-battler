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
## Vi khong co va cham vat ly nen dan KHONG the trung unit khac tren duong bay;
## no chi trung dung target da nham. Muon ban xuyen / no dien rong thi them o
## day sau nay (vd no theo o dich).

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


## 0..1 tien do bay (1 = da toi diem nham).
func progress() -> float:
	if distance <= 0.0001:
		return 1.0
	return clampf(traveled / distance, 0.0, 1.0)


## Bay them delta giay. Tra ve true khi vua toi diem nham.
func tick(delta: float) -> bool:
	if distance <= 0.0001:
		pos = to_pos
		return true
	traveled = minf(distance, traveled + speed * delta)
	pos = from_pos + dir * traveled
	return traveled >= distance


## Goc xoay de ve texture: huong bay - goc goc cua anh.
func visual_rotation() -> float:
	if not rotates:
		return 0.0
	return dir.angle() - angle_offset
