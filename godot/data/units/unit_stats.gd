
class_name UnitStats
extends Resource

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


func get_combined_unit_count() -> int:
	return 3 ** (tier-1)


func get_gold_value() -> int:
	return gold_cost * get_combined_unit_count()


func _set_tier(value: int) -> void:
	tier = value
	emit_changed()


func _to_string() -> String:
	return name
