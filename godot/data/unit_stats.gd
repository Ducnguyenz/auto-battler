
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

@export_category("Visuals")
## Đường dẫn ảnh sprite sheet của unit (vd "res://assets/kight/knight.png").
## SpriteAnimator dùng ANIMS để cắt frame theo hàng, không cần tọa độ atlas.
@export_file("*.png") var skin_path := ""


func _to_string() -> String:
	return name
