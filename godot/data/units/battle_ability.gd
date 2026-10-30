class_name BattleAbility
extends Resource
## Du lieu 1 KY NANG CHU DONG (ep9). Khong phai node, khong spawn scene:
## BattleSim doc resource nay luc mana day, tu chay hieu ung bang du lieu
## (projectile / vet chem MultiMesh) giong cach ep8 lam voi don danh xa.
##
## Khoa hoc ep9 (custom_nodes/unit_ability.gd + scenes/_abilities/*):
##   - UnitStats.ability = PackedScene (UnitAbility), UnitStats.ability_power.
##   - UnitAI nghe mana_bar_filled -> CastState: mana = 0, play "cast", spawn
##     ability, ability bao ability_cast_finished thi quay lai chase.
##   - HailOfArrows: ban them nhieu vien dan vao enemy ngau nhien.
##   - BjornSwing: HitBox quet + animation "swing".
##
## Ban data-only thay cac node/scene do bang:
##   - Resource nay giu cau hinh ky nang; BattleSim._begin_cast() /
##     _execute_ability() tick bang du lieu, BattleUnitData.State.CAST.
##   - PIERCING_ARROW : 1 vien dan xuyen qua moi enemy tren duong bay.
##   - ORB_VOLLEY     : trieu hoi N vien bi xoay quanh nguoi ban roi ban ra.
##   - CLEAVE         : chem N o truoc mat, sat thuong + day lui.
##   - Hinh anh / toc do / goc xoay deu la du lieu: doi .tres la doi hinh, khong
##     phai sua BattleSim. Moi texture 1 lop MultiMesh (BattleField).
##
## Ky nang CUA 1 UNIT nam o UnitStats.ability. De trong = unit khong co ky nang
## (chay y nhu ep8).

enum Style { PIERCING_ARROW, ORB_VOLLEY, CLEAVE }

@export var name := ""
@export var style: Style = Style.PIERCING_ARROW
## Animation luc dung ky nang (alias cua UnitSkin: "shoot" / "cast" / "attack").
@export var cast_anim := "cast"
## Am luc bat dau dung ky nang (khoa hoc: UnitAbility.sound).
@export var sound: AudioStream
## Mana can de dung. 0 = phai day thanh mana (CastState cua khoa hoc dat mana=0).
@export var mana_cost := 0

@export_category("Damage")
## Sat thuong = attack_damage cua nguoi dung * damage_ratio + ability_power.
## Neu damage_per_tier co phan tu thi dung so do thay cho attack_damage * ratio.
@export var damage_ratio := 1.5
@export var damage_per_tier: Array[int] = []

@export_category("Visual")
## Anh cua dan / vet chem. De trong = khong ve (van gay sat thuong).
@export var texture: Texture2D
## Huong goc cua texture so voi huong bay (do). 19.png / 1.png ve cheo len phai
## nen = -45; bi tron nen = 0.
@export_range(-180.0, 180.0) var texture_angle := -45.0
## Diem quay cua anh (pixel, tinh tu tam texture): 1.png co can kiem o goc trai
## duoi nen = (-5.5, 4.5) de kiem quay quanh can tay, khong quay quanh than.
@export var texture_pivot := Vector2.ZERO
@export var rotate := true
## 1.0 = 1 pixel texture = 2 pixel man hinh (cung ti le voi unit).
@export_range(0.25, 4.0) var scale := 1.0

@export_category("Projectile")
## Toc do bay (o / giay).
@export_range(1.0, 60.0) var speed := 14.0
## Tam ban / do xa cua dan (so o).
@export_range(1, 16) var range_tiles := 8

@export_category("Piercing arrow")
## So enemy toi da 1 vien dan xuyen qua duoc. 0 = khong gioi han.
@export var max_targets := 0
## Ban kinh cham (pixel) khi dan bay qua 1 unit.
@export var hit_radius := 13.0

@export_category("Orb volley")
## So bi trieu hoi (moi bi 1 vien dan).
@export_range(1, 12) var orb_count := 3
## Khoang cach giua 2 lan phong bi (giay).
@export var orb_interval := 0.12
## Giu bi quanh nguoi ban bao lau truoc khi ban ra (giay).
@export var orbit_time := 0.35
## Ban kinh vong tron trieu hoi bi (pixel).
@export var orbit_radius := 22.0

@export_category("Cleave")
## So o chem ve phia truoc (thang hang).
@export_range(1, 8) var cleave_tiles := 3
## Goc quet cua vet chem (do).
@export_range(20.0, 360.0) var cleave_sweep := 150.0
## Thoi gian hien vet chem (giay).
@export var fx_duration := 0.3
## So o day lui moi enemy trung don (0 = khong day).
@export_range(0, 4) var knockback_tiles := 1
## Thoi gian truot khi bi day (giay / o).
@export var knockback_seconds := 0.18


## Ten kieu de ghi log / test ("PIERCING_ARROW", ...).
func style_name() -> String:
	return Style.keys()[style]


## Do dai animation dung ky nang (giay) theo sheet 16x24, fps mac dinh.
func cast_seconds() -> float:
	var anim := UnitSkin.resolve_anim(cast_anim)
	if not UnitSkin.ANIMS.has(anim):
		return 0.4
	return float(UnitSkin.ANIMS[anim][1]) / UnitSkin.DEFAULT_FPS


## Sat thuong cua 1 lan trung don (truoc khi lam tron), da cong ability_power.
func damage_for(stats: UnitStats, base_attack: float) -> float:
	if stats == null:
		return 0.0
	return damage_for_power(stats, base_attack, float(stats.ability_power))


## Nhu damage_for nhung dung ability_power DA QUA modifier (item AP, trait...).
func damage_for_power(stats: UnitStats, base_attack: float,
		power: float) -> float:
	if stats == null:
		return 0.0
	var base := base_attack * damage_ratio
	if not damage_per_tier.is_empty():
		var idx := clampi(stats.tier - 1, 0, damage_per_tier.size() - 1)
		base = float(damage_per_tier[idx])
	return maxf(0.0, base + power)
