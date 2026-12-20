class_name PlayerStats
extends Resource
## Tài nguyên của người chơi: vàng / kinh nghiệm / cấp.
## Vàng: shop tiêu, SellPlace cộng (cùng một file .tres nên dùng chung).
## XP + cấp: mua XP trong shop -> tăng level -> bảng tỉ lệ rarity trong shop đổi theo.
## `add_xp()` gộp việc cộng XP và lên cấp trong một lần, chỉ phát một tín hiệu `changed`.

const MAX_LEVEL := 10

## XP cần để lên cấp tiếp theo. Key = cấp hiện tại (10 = cấp cuối, không cần).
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

## Các độ hiếm có thể ra ở từng cấp (thứ tự khớp với ROLL_CHANCES).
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

## Trọng số của từng độ hiếm theo cấp (cấp cao càng dễ ra độ hiếm cao).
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

## Vàng hiện có của người chơi.
@export_range(0, 999) var gold := 0 : set = _set_gold
## XP hiện tại trong cấp.
@export_range(0, 999) var xp := 0 : set = _set_xp
## Lưu ý: phải có giá trị khởi tạo, setter KHÔNG chạy khi nạp file .tres thiếu
## thuộc tính (file cũ chưa có `level` -> level = 0 -> thanh XP hiện "MAX").
@export_range(1, MAX_LEVEL) var level := 1 : set = _set_level

## true = không phát `changed` (dùng khi ghi nhiều thuộc tính trong một lần).
var _quiet := false


# ---------------------------------------------------------------------------
# XP / cấp
# ---------------------------------------------------------------------------
## XP cần để lên cấp tiếp theo. Cấp 10 = 0.
func get_xp_requirement() -> int:
	return XP_REQUIREMENTS.get(level, 0)


## 0..1 — để vẽ thanh XP. Cấp cao nhất = 1.
func get_xp_ratio() -> float:
	var need := get_xp_requirement()
	if need <= 0:
		return 1.0
	return clampf(float(xp) / float(need), 0.0, 1.0)


## Đã đạt cấp tối đa chưa.
func is_max_level() -> bool:
	return level >= MAX_LEVEL


## Cộng XP và lên cấp (có thể lên nhiều cấp cùng lúc), trả về số cấp đã lên. Chỉ phát một tín hiệu `changed`.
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


## Bốc ngẫu nhiên một độ hiếm theo bảng tỉ lệ của cấp hiện tại.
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
## Đặt vàng (không âm) rồi phát `changed`.
func _set_gold(value: int) -> void:
	gold = maxi(value, 0)
	_emit()


## Đặt XP (không âm) rồi phát `changed`.
func _set_xp(value: int) -> void:
	xp = maxi(value, 0)
	_emit()


## Đặt cấp trong khoảng 1..MAX_LEVEL rồi phát `changed`.
func _set_level(value: int) -> void:
	level = clampi(value, 1, MAX_LEVEL)
	_emit()

## Phát `changed` trừ khi đang ở chế độ im lặng.
func _emit() -> void:
	if _quiet:
		return
	emit_changed()
