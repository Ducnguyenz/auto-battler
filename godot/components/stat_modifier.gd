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


func get_stat_name() -> String:
	match type:
		Modifier.Type.UNIT_MAXHEALTH:
			return "HP"
		Modifier.Type.UNIT_MAXMANA:
			return "Mana"
		Modifier.Type.UNIT_ATTACK_SPEED:
			return "Attack Speed"
		Modifier.Type.UNIT_START_MANA:
			return "Starting Mana"
		Modifier.Type.UNIT_AD:
			return "AD"
		Modifier.Type.UNIT_AP:
			return "AP"
		Modifier.Type.UNIT_ARMOR:
			return "Armor"
		Modifier.Type.UNIT_MAGICRESIST:
			return "Magic Resist"
		_:
			return "Stat"



func describe_full() -> String:
	var val := describe()
	if val == "":
		return ""
	return "%s %s" % [get_stat_name(), val]

