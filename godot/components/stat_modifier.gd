class_name StatModifier
extends Resource
## 1 dong "loai chi so + gia tri" trong Item / TraitBonus.
##
## Tach khoi Modifier de file .tres doc duoc: Item chi can luu
## `modifiers = [StatModifier(type=UNIT_AD, value=ModifierValue(flat=6))]`,
## con luc vao tran moi copy sang UnitModifiers cua tung unit.

@export var type: Modifier.Type = Modifier.Type.UNIT_AD
@export var value: ModifierValue


func describe() -> String:
	return value.describe() if value != null else ""
