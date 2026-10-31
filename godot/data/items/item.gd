class_name Item
extends Resource
## 1 vat pham (trang bi) — DU LIEU, khong phai node.
##
## Giong bai giang S02E13: item co the la component (mua o shop) hoac item
## ghep (2 component). Moi unit mac toi da 3 item. Item khong tu sua UnitStats:
## khi vao tran BattleHandler copy item sang BattleUnitData roi moi add modifier
## theo source rieng, nho vay ban unit / doi item khong lam ban resource goc.
##
## `icon` lay tu assets/rpg_8x8/rpg_8x8/individual_8x8/ (anh 8x8 pixel).
##
## 3 muc do "manh" cua 1 item, tu don gian den linh hoat:
##   1. modifiers   — chi so cong vao unit (moi item deu co the).
##   2. shield_health — lop giap/mau trang (field don gian, khong can script).
##   3. apply_bonus_effect() — hieu ung dac biet, override o script con
##      (dagger_item.gd, ring_ring_item.gd) => them item moi khong sua BattleSim.

@export var name := ""
@export var id: StringName
@export_multiline var description := ""
## true = mua duoc o shop va dung de ghep. false = ket qua ghep.
@export var component := true
## Anh 8x8 pixel trong individual_8x8.
@export var icon: Texture2D
@export var gold_cost := 3
@export var sell_value := 1

@export_category("Chi so")
## Cac dong chi so item cong vao unit khi vao tran.
@export var modifiers: Array[StatModifier] = []

@export_category("Hieu ung khi vao tran")
## > 0: cap 1 lop "giap/mau trang" (shield). Sat thuong an vao lop nay TRUOC
## khi tru HP; lop chi ton tai trong tran va reset moi tran.
## Shield la hieu ung DON GIAN nen de san o day cho moi item.
@export var shield_health := 0.0


## VIRTUAL — hieu ung RIENG cua item, ngoai modifier + shield.
##
## Giong item bonus script cua bai giang S02E13 (`ringring.gd extends Item`):
## item co hieu ung dac biet thi tao 1 script con `extends Item` va override ham
## nay, roi tro file .tres cua item sang script do. Item thuong khong lam gi.
##
## Goi 1 lan cho MOI item dang mac khi vao tran (BattleSim.trigger_battle_start_items),
## SAU khi modifier / trait da ap xong. Muon them hieu ung moi: them 1 file
## nho (xem dagger_item.gd, ring_ring_item.gd), khong phai sua BattleSim.
func apply_bonus_effect(_data: BattleUnitData, _sim: BattleSim) -> void:
	pass


## VIRTUAL — 1 dong mo ta bonus cho tooltip. "" = item khong co bonus.
func get_bonus_text() -> String:
	return ""


func apply_modifiers(battle_unit: BattleUnitData, source: String) -> void:
	if battle_unit == null:
		return
	for stat_modifier: StatModifier in modifiers:
		if stat_modifier == null or stat_modifier.value == null:
			continue
		battle_unit.modifiers.add_value(stat_modifier.type,
			stat_modifier.value, source)
	if shield_health > 0.0:
		battle_unit.add_shield(shield_health)


func remove_modifiers(battle_unit: BattleUnitData, source: String) -> void:
	if battle_unit == null:
		return
	battle_unit.modifiers.remove_source(source)


func get_modifier_text() -> String:
	return ", ".join(get_stat_lines())


## Tung dong chi so, moi dong 1 modifier — tooltip chi tiet (S02E14) ve tung
## dong rieng cho de doc, con `get_modifier_text()` giu dang 1 dong cho tooltip
## cu / log.
func get_stat_lines() -> PackedStringArray:
	var out := PackedStringArray()
	for stat_modifier: StatModifier in modifiers:
		if stat_modifier != null and stat_modifier.value != null:
			out.append(_stat_name(stat_modifier.type) + " " \
				+ stat_modifier.describe())
	return out


## Tung dong hieu ung (shield / bonus script). Rong = item chi cong chi so.
func get_effect_lines() -> PackedStringArray:
	var out := PackedStringArray()
	if shield_health > 0.0:
		out.append(get_shield_text())
	var bonus := get_bonus_text()
	if bonus != "":
		out.append(bonus)
	return out


func get_shield_text() -> String:
	if shield_health <= 0.0:
		return ""
	return "Shield: %d (absorbs damage before HP)." % roundi(shield_health)


func get_tooltip() -> String:
	var lines := PackedStringArray([name])
	if description != "":
		lines.append(description)
	lines.append_array(get_stat_lines())
	lines.append_array(get_effect_lines())
	return "\n".join(lines)


func _stat_name(type: Modifier.Type) -> String:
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
			return "?"


func _to_string() -> String:
	return "Item(%s)" % id
