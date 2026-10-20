class_name PlayerStats
extends Resource
## Tai nguyen cua nguoi choi: VANG / KINH NGHIEM / CAP.
##
## Vang: shop tieu, SellPlace cong (cung 1 file .tres nen dung chung).
## XP + cap: mua XP trong shop -> level tang -> bang ti le rarity trong shop doi
## (ROLL_RARITIES / ROLL_CHANCES, giong bai giang ep8).
##
## Khac bai giang:
##   - XP_REQUIREMENTS danh theo CAP HIEN TAI (level N can bao nhieu de len N+1)
##     -> doc de hon, khong phai +1 roi clamp nhu ban goc.
##   - add_xp() gom XP va len cap trong 1 lan, chi phat 1 tin hieu `changed`
##     (ban goc sua truc tiep bien `xp` nen HUD nhay/lap nhieu lan).
##   - Chia ti le rarity bang randf() (khong tao RandomNumberGenerator moi lan goi).

const MAX_LEVEL := 10

## XP can de len cap tiep theo. Key = cap hien tai (10 = cap cuoi, khong can).
const XP_REQUIREMENTS := {
	1: 2,
	2: 2,
	3: 6,
	4: 10,
	5: 20,
	6: 36,
	7: 48,
	8: 76,
	9: 76,
}

## Cac do hiem co the ra o tung cap (thu tu khop voi ROLL_CHANCES).
const ROLL_RARITIES := {
	1: [UnitStats.Rarity.COMMON],
	2: [UnitStats.Rarity.COMMON],
	3: [UnitStats.Rarity.COMMON, UnitStats.Rarity.UNCOMMON],
	4: [UnitStats.Rarity.COMMON, UnitStats.Rarity.UNCOMMON, UnitStats.Rarity.RARE],
	5: [UnitStats.Rarity.COMMON, UnitStats.Rarity.UNCOMMON, UnitStats.Rarity.RARE],
	6: [UnitStats.Rarity.COMMON, UnitStats.Rarity.UNCOMMON, UnitStats.Rarity.RARE],
	7: [UnitStats.Rarity.COMMON, UnitStats.Rarity.UNCOMMON, UnitStats.Rarity.RARE,
		UnitStats.Rarity.LEGENDARY],
	8: [UnitStats.Rarity.COMMON, UnitStats.Rarity.UNCOMMON, UnitStats.Rarity.RARE,
		UnitStats.Rarity.LEGENDARY],
	9: [UnitStats.Rarity.COMMON, UnitStats.Rarity.UNCOMMON, UnitStats.Rarity.RARE,
		UnitStats.Rarity.LEGENDARY],
	10: [UnitStats.Rarity.COMMON, UnitStats.Rarity.UNCOMMON, UnitStats.Rarity.RARE,
		UnitStats.Rarity.LEGENDARY],
}

## Trong so cua tung do hiem theo cap (cang cao cang de ra do hiem).
const ROLL_CHANCES := {
	1: [1.0],
	2: [1.0],
	3: [7.5, 2.5],
	4: [6.5, 3.0, 0.5],
	5: [5.0, 3.5, 1.5],
	6: [4.0, 4.0, 2.0],
	7: [2.75, 4.0, 3.24, 0.1],
	8: [2.5, 3.75, 3.45, 0.3],
	9: [1.75, 2.75, 4.5, 1.0],
	10: [1.0, 2.0, 4.5, 2.5],
}

@export_range(0, 999) var gold := 0 : set = _set_gold
@export_range(0, 999) var xp := 0 : set = _set_xp
## Luu y: phai co gia tri khoi tao, setter KHONG chay khi nap file .tres thieu
## thuoc tinh (file cu chua co `level` -> level = 0 -> thanh XP hien "MAX").
@export_range(1, MAX_LEVEL) var level := 1 : set = _set_level

## true = khong phat `changed` (dung khi ghi nhieu thuoc tinh trong 1 lan).
var _quiet := false


# ---------------------------------------------------------------------------
# XP / cap
# ---------------------------------------------------------------------------
## XP can de len cap tiep theo. Cap 10 = 0.
func get_xp_requirement() -> int:
	return XP_REQUIREMENTS.get(level, 0)


## 0..1 — de ve thanh XP. Cap cao nhat = 1.
func get_xp_ratio() -> float:
	var need := get_xp_requirement()
	if need <= 0:
		return 1.0
	return clampf(float(xp) / float(need), 0.0, 1.0)


func is_max_level() -> bool:
	return level >= MAX_LEVEL


## Cong XP va len cap (co the len nhieu cap cung luc).
## Tra ve so cap da len (0 = chua len). Chi phat 1 tin hieu `changed`.
func add_xp(amount: int) -> int:
	if amount <= 0 or is_max_level():
		return 0

	var new_xp := xp + amount
	var new_level := level
	while new_level < MAX_LEVEL:
		var need: int = XP_REQUIREMENTS.get(new_level, 0)
		if need <= 0 or new_xp < need:
			break
		new_xp -= need
		new_level += 1
	if new_level >= MAX_LEVEL:
		new_xp = 0

	var gained := new_level - level
	_quiet = true
	level = new_level
	xp = new_xp
	_quiet = false
	emit_changed()
	return gained


## Boc ngau nhien 1 do hiem theo bang ti le cua cap hien tai.
func get_random_rarity_for_level() -> UnitStats.Rarity:
	var rarities: Array = ROLL_RARITIES.get(level, ROLL_RARITIES[1])
	var chances: Array = ROLL_CHANCES.get(level, ROLL_CHANCES[1])

	var total := 0.0
	for chance: float in chances:
		total += chance
	if total <= 0.0:
		return rarities[0]

	var roll := randf() * total
	for i in chances.size():
		roll -= chances[i]
		if roll < 0.0:
			return rarities[i]
	return rarities[rarities.size() - 1]


# ---------------------------------------------------------------------------
# Setter
# ---------------------------------------------------------------------------
func _set_gold(value: int) -> void:
	gold = maxi(value, 0)
	_emit()


func _set_xp(value: int) -> void:
	xp = maxi(value, 0)
	_emit()


func _set_level(value: int) -> void:
	level = clampi(value, 1, MAX_LEVEL)
	_emit()


func _emit() -> void:
	if _quiet:
		return
	emit_changed()
