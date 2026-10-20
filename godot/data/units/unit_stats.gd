
class_name UnitStats
extends Resource

enum Rarity {COMMON, UNCOMMON, RARE, LEGENDARY}

const RARITY_COLORS := {
	Rarity.COMMON: Color("124a2e"),
	Rarity.UNCOMMON: Color("1c527c"),
	Rarity.RARE: Color("ab0979"),
	Rarity.LEGENDARY: Color("ea940b"),
}

@export var name: String

@export_category("Data")
@export var rarity: Rarity 
@export var gold_cost := 1
## Toc he / he cua unit — hien toi da 2 dong o goc trai the (vd ["Human", "Fighter"]).
## De trong -> the hien placeholder "Human" / "Elf" de giu cho.
@export var traits: Array[String] = []

@export_range(1, 3) var tier := 1 : set = _set_tier

## So BAN COPY cua loai nay trong be tuong cua shop (xem data/shop/shop_pool.gd).
## Mua 1 con = be mat 1 ban; ban con do di = tra lai 1 ban.
## De 15 vi du an moi co 2 loai unit (bai giang that chia 5-29 ban theo do hiem).
@export_range(1, 30) var pool_count := 15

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
