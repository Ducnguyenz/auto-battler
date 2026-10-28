
class_name UnitStats
extends Resource
## Du lieu TINH cua 1 unit: chi so, he toc he, duong dan sheet.
##
## Ep6 (khoa hoc) them bo chi so tran: max_health (theo tier), max_mana,
## starting_mana, attack_damage (theo tier), ability_power, attack_speed, armor,
## magic_resist, attack_range.
##
## Ban data-only KHONG giu `health` / `mana` o day: HP/mana doi tung frame nam
## trong BattleUnitData (tran khong sua resource goc). Vi vay cac signal
## health_reached_zero / mana_bar_filled cua khoa hoc duoc thay bang signal cua
## BattleUnitData.
enum Rarity {COMMON, UNCOMMON, RARE, LEGENDARY}
## Phe cua unit. Truoc tran chi co y nghia voi du lieu; tran dau se dung de
## phan biet doi hinh va chon muc tieu. File .tres cu mac dinh PLAYER.
enum Team {PLAYER, ENEMY}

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


func get_combined_unit_count() -> int:
	return 3 ** (tier-1)


func get_gold_value() -> int:
	return gold_cost * get_combined_unit_count()


func _set_tier(value: int) -> void:
	tier = value
	emit_changed()


func _to_string() -> String:
	return name
