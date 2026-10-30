
class_name UnitStats
extends Resource
## Du lieu TINH cua 1 unit: chi so, he toc he, duong dan sheet.
##
## Ep6 (khoa hoc) them bo chi so tran: max_health (theo tier), max_mana,
## starting_mana, attack_damage (theo tier), ability_power, attack_speed, armor,
## magic_resist, attack_range.
##
## Ep8 them cau hinh dan xa: attack_anim (bow/cast), projectile_style,
## projectile_texture + goc xoay, projectile_speed, projectile_scale va
## attack_sound rieng cho tung unit. BattleSim/BattleProjectile doc cac field nay
## de ban dan; doi hinh dan = doi texture / style, khong phai sua logic.
##
## Ban data-only KHONG giu `health` / `mana` o day: HP/mana doi tung frame nam
## trong BattleUnitData (tran khong sua resource goc). Vi vay cac signal
## health_reached_zero / mana_bar_filled cua khoa hoc duoc thay bang signal cua
## BattleUnitData.
enum Rarity {COMMON, UNCOMMON, RARE, LEGENDARY}
## Phe cua unit. Truoc tran chi co y nghia voi du lieu; tran dau se dung de
## phan biet doi hinh va chon muc tieu. File .tres cu mac dinh PLAYER.
enum Team {PLAYER, ENEMY}
## Kieu hinh cua vien dan (ep8). AUTO = do theo animation danh:
##   bow / shoot / arrow          -> ARROW (mui ten)
##   cast / staff / wand / spell  -> ORB   (cau phep)
## Dat tay ARROW/ORB khi muon khac animation, hoac gan `projectile_texture`.
enum ProjectileStyle {AUTO, ARROW, ORB}

const RARITY_COLORS := {
	Rarity.COMMON: Color("124a2e"),
	Rarity.UNCOMMON: Color("1c527c"),
	Rarity.RARE: Color("ab0979"),
	Rarity.LEGENDARY: Color("ea940b"),
}

## Tam danh toi da (so o). Tran dau tinh khoang cach bang O (thay Area2D
## DetectRange cua khoa hoc), nen attack_range chinh la ban kinh theo o.
const MAX_ATTACK_RANGE := 5
## Mana nhan moi don danh trung (ep7; khoa hoc: stats.mana += MANA_PER_ATTACK).
## Ban data-only cong qua BattleUnitData.add_mana() khi animation danh ket thuc.
const MANA_PER_ATTACK := 10

@export var name: String

@export_category("Data")
@export var rarity: Rarity 
@export var team: Team = Team.PLAYER
@export var gold_cost := 1
## Toc he / he cua unit — hien toi da 2 dong o goc trai the (vd ["Human", "Fighter"]).
## De trong -> the hien placeholder "Human" / "Elf" de giu cho.
## Rieng Knight/Archers (file .tres duoc bao ve) duoc Trait.ensure_default_traits()
## gan mac dinh luc chay: Knight = Human/Fighter, Archers = Human/Ranger.
@export var traits: Array[String] = []

@export_range(1, 4) var tier := 1 : set = _set_tier

## So BAN COPY cua loai nay trong be tuong cua shop (xem data/shop/shop_pool.gd).
## Mua 1 con = be mat 1 ban; ban con do di = tra lai 1 ban.
##
## Cong thuc de ghep tier: 3^(tier-1) ban cung loai.
##   tier 2 = 3 ban, tier 3 = 9 ban, tier 4 = 27 ban.
## Dat 30 de du 1 unit tier 4 + 3 ban le.
## Muon N unit tier 4 cung loai: pool_count >= 27 * N (2 con = 54, 3 con = 81).
## Neu sau nay mo tier 5: can 3^4 = 81 ban, nho sua ca range ben duoi.
## ShopPool.generate() se canh bao neu pool_count < 27.
@export_range(1, 81) var pool_count := 30

@export_category("Visuals")
## Đường dẫn ảnh sprite sheet của unit (vd "res://assets/kight/knight.png").
## SpriteAnimator dùng ANIMS để cắt frame theo hàng, không cần tọa độ atlas.
@export_file("*.png") var skin_path := ""

@export_category("Battle")
## Mau toi da theo tier: phan tu 0 = tier 1, 1 = tier 2, ... Thieu tier thi
## dung phan tu cuoi (giong get_max_health() cua khoa hoc nhung an toan hon).
@export var max_health: Array[int] = [100, 120, 145, 175]
## Mana toi da / mana luc bat dau tran.
@export var max_mana := 100
@export var starting_mana := 0
## Sat thuong moi don theo tier (phan tu 0 = tier 1).
@export var attack_damage: Array[int] = [10, 15, 20, 26]
## Sat thuong ky nang (chua dung o ep6, de san cho ability).
@export var ability_power := 0
## So don / giay. Thoi gian giua 2 don = 1 / attack_speed.
@export var attack_speed := 1.0
@export var armor := 0
@export var magic_resist := 0
## Tam danh (so o). 1 = canh melee, > 1 = danh xa.
@export_range(1, MAX_ATTACK_RANGE) var attack_range := 1
## Ky nang chu dong (ep9). De trong = unit khong co ky nang.
## Mana day -> BattleSim cho unit vao State.CAST va chay hieu ung trong resource.
@export var ability: BattleAbility

@export_category("Ranged (ep8)")
## Ten animation danh: alias cua UnitSkin ("attack" kiem, "shoot" cung, "cast"
## phep). BattleSim dung ten nay de lay so frame + thoi diem trung don.
@export var attack_anim := "attack"
## Kieu dan mac dinh. AUTO = do theo `attack_anim` (xem ProjectileStyle).
@export var projectile_style: ProjectileStyle = ProjectileStyle.AUTO
## Anh vien dan rieng. De trong = dung PROJECTILE_TEXTURES[projectile_style].
## Gan anh khac (giao bang, dao giam, cau bang...) la doi duoc ngay, khong sua code.
@export var projectile_texture: Texture2D
## Huong goc cua `projectile_texture` (do) so voi huong bay. Chi dung khi co
## texture rieng: anh chi sang phai = 0, cheo len phai = -45 (nhu 28.png).
@export_range(-180.0, 180.0) var projectile_texture_angle := -45.0
## Xoay `projectile_texture` theo huong bay (mui ten = true, qua cau = false).
@export var projectile_rotate := true
## Toc do vien dan (o / giay). 12 o/giay voi o 32 px = 384 px/giay.
@export_range(1.0, 60.0) var projectile_speed := 12.0
## Phong to them cho vien dan (1.0 = cung ti le pixel voi unit).
@export_range(0.25, 4.0) var projectile_scale := 1.0
## Am moi don danh (ep8 `auto_attack_sound`). De trong: melee dung
## AudioCues.SLASH, danh xa im lang (chua co tieng ban rieng).
@export var attack_sound: AudioStream

## Anh mac dinh cho tung kieu dan. Doi o day la doi toan bo unit cung kieu.
const PROJECTILE_TEXTURES := {
	ProjectileStyle.ARROW: preload(
		"res://assets/Pixel Swords Assets 16x16/Pixel Swords Assets 16x16/Assets/28.png"),
	ProjectileStyle.ORB: preload(
		"res://assets/rpg_8x8/rpg_8x8/individual_8x8/orb_blue.png"),
}
## Huong goc cua anh mac dinh (radian). 28.png ve cheo len phai = -45 do.
const PROJECTILE_ANGLES := {
	ProjectileStyle.ARROW: -PI / 4.0,
	ProjectileStyle.ORB: 0.0,
}


## Gia tri cua 1 mang theo tier hien tai (tier 4 ma mang chi co 3 phan tu thi
## dung phan tu cuoi, khong crash).
func _value_for_tier(values: Array[int]) -> int:
	if values.is_empty():
		return 0
	return values[clampi(tier - 1, 0, values.size() - 1)]


func get_max_health() -> int:
	return _value_for_tier(max_health)


func get_attack_damage() -> int:
	return _value_for_tier(attack_damage)


func get_time_between_attacks() -> float:
	return 1.0 / maxf(attack_speed, 0.01)


func is_melee() -> bool:
	return attack_range <= 1


# ---------------------------------------------------------------------------
# Vien dan (ep8) — BattleSim tao BattleProjectile, BattleField ve MultiMesh
# ---------------------------------------------------------------------------
## Kieu dan thuc te: AUTO -> do theo ten animation danh.
func get_projectile_style() -> int:
	if projectile_style != ProjectileStyle.AUTO:
		return projectile_style
	return style_for_anim(attack_anim)


## Doan kieu dan tu ten animation (alias hoac ten that trong UnitSkin.ANIMS).
static func style_for_anim(anim_name: String) -> int:
	var n := anim_name.to_lower()
	if n.contains("bow") or n.contains("arrow") or n.contains("shoot"):
		return ProjectileStyle.ARROW
	if n.contains("cast") or n.contains("staff") or n.contains("wand") \
			or n.contains("spell") or n.contains("magic"):
		return ProjectileStyle.ORB
	return ProjectileStyle.ARROW


## Anh vien dan: texture rieng neu co, khong thi theo kieu dan.
func get_projectile_texture() -> Texture2D:
	if projectile_texture != null:
		return projectile_texture
	return PROJECTILE_TEXTURES.get(get_projectile_style(),
		PROJECTILE_TEXTURES[ProjectileStyle.ARROW])


## Huong goc cua anh (radian) de BattleProjectile.visual_rotation() tinh xoay.
func get_projectile_angle() -> float:
	if projectile_texture != null:
		return deg_to_rad(projectile_texture_angle)
	return float(PROJECTILE_ANGLES.get(get_projectile_style(), 0.0))


## Co xoay anh theo huong bay khong (mui ten co, qua cau khong).
func get_projectile_rotates() -> bool:
	if projectile_texture != null:
		return projectile_rotate
	return get_projectile_style() == ProjectileStyle.ARROW


func get_projectile_speed_tiles() -> float:
	return maxf(projectile_speed, 0.1)


## Ten kieu dan de ghi log ("ARROW" / "ORB").
func get_projectile_style_name() -> String:
	return ProjectileStyle.keys()[get_projectile_style()]


func get_combined_unit_count() -> int:
	return 3 ** (tier-1)


func get_gold_value() -> int:
	return gold_cost * get_combined_unit_count()


func _set_tier(value: int) -> void:
	tier = value
	emit_changed()


func _to_string() -> String:
	return name
