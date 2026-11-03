class_name TraitBonus
extends Resource
## 1 moc thuong cua trait (S02E12) — DU LIEU, khong phai node.
##
## Bonus co the:
##   - cong chi so ngay khi vao tran (`hp_threshold = 0`), hoac
##   - chi kich hoat khi HP <= `hp_threshold` (Viking).
##
## Cung co che source nhu Item: moi bonus 1 `source` de add/remove doc lap.

@export var source := ""
@export_multiline var description := ""
@export var stat_modifiers: Array[StatModifier] = []

@export_category("Kich hoat theo HP")
## 0 = ap dung ngay. 0.75 = chi ap dung khi HP <= 75% (1 lan).
@export_range(0.0, 1.0, 0.01) var hp_threshold := 0.0
## Mau nhuom unit khi bonus nay kich hoat (BattleField chua ho tro tint nen hien
## tai chi luu de UI/log; khong lam hong logic).
@export var tint := Color.WHITE


func get_source() -> String:
	if source != "":
		return source
	if resource_path != "":
		return resource_path
	return "trait_bonus_%d" % get_instance_id()


## BattleHandler goi khi bat dau tran.
func apply(battle_unit: BattleUnitData) -> void:
	if battle_unit == null:
		return
	if hp_threshold <= 0.0:
		apply_now(battle_unit)
	elif not battle_unit.pending_trait_bonuses.has(self):
		battle_unit.pending_trait_bonuses.append(self)


func should_activate(battle_unit: BattleUnitData) -> bool:
	if battle_unit == null:
		return false
	if hp_threshold <= 0.0:
		return true
	return battle_unit.hp_ratio() <= hp_threshold


## Cong modifier + (tuy chon) nhuom mau. Chi chay 1 lan / bonus / unit.
func apply_now(battle_unit: BattleUnitData) -> void:
	if battle_unit == null:
		return
	var key := get_source()
	if battle_unit.activated_trait_bonuses.has(key):
		return
	battle_unit.activated_trait_bonuses.append(key)
	for stat_modifier: StatModifier in stat_modifiers:
		if stat_modifier == null or stat_modifier.value == null:
			continue
		battle_unit.modifiers.add_value(stat_modifier.type,
			stat_modifier.value, key)
	if tint.a > 0.0 and tint != Color.WHITE:
		battle_unit.tint = tint
	battle_unit.refresh_max_stats()


func get_effect_text() -> String:
	if description != "":
		return description
	var parts := PackedStringArray()
	for stat_modifier: StatModifier in stat_modifiers:
		if stat_modifier != null and stat_modifier.value != null:
			parts.append(stat_modifier.describe_full())
	var text := ", ".join(parts)
	if hp_threshold > 0.0:
		text += " when HP <= %d%%" % roundi(hp_threshold * 100.0)
	return text

