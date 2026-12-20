class_name TraitBonus
extends Resource
## Một mốc thưởng của hệ trait — dữ liệu, không phải node.
## Thưởng cộng chỉ số ngay khi vào trận (`hp_threshold = 0`), hoặc chỉ kích hoạt khi HP ≤ `hp_threshold` (Viking).
## Mỗi thưởng có `source` riêng để cộng/gỡ độc lập như Item.

## Khoá nguồn để cộng/gỡ thưởng độc lập. Để trống thì tự lấy theo đường dẫn resource.
@export var source := ""
## Mô tả thưởng hiển thị trong tooltip. Để trống thì tự sinh từ `stat_modifiers`.
@export_multiline var description := ""
## Các chỉ số được cộng khi vào trận.
@export var stat_modifiers: Array[StatModifier] = []

@export_category("HP Activation")
## 0 = áp dụng ngay. 0.75 = chỉ áp dụng khi HP ≤ 75% (một lần).
@export_range(0.0, 1.0, 0.01) var hp_threshold := 0.0
## Màu nhuộm unit khi thưởng kích hoạt (BattleField chưa hỗ trợ tint nên hiện chỉ lưu để UI/log dùng).
@export var tint := Color.WHITE


## Khoá nguồn của thưởng này (để trống thì theo đường dẫn resource).
func get_source() -> String:
	if source != "":
		return source
	if resource_path != "":
		return resource_path
	return "trait_bonus_%d" % get_instance_id()


## BattleHandler gọi khi trận bắt đầu: áp dụng ngay hoặc chờ ngưỡng HP.
func apply(battle_unit: BattleUnitData) -> void:
	if battle_unit == null:
		return
	if hp_threshold <= 0.0:
		apply_now(battle_unit)
	elif not battle_unit.pending_trait_bonuses.has(self):
		battle_unit.pending_trait_bonuses.append(self)


## Thưởng đủ điều kiện kích hoạt chưa (chưa xét đã kích hoạt hay chưa).
func should_activate(battle_unit: BattleUnitData) -> bool:
	if battle_unit == null:
		return false
	if hp_threshold <= 0.0:
		return true
	return battle_unit.hp_ratio() <= hp_threshold


## Cộng modifier (+ tuỳ chọn nhuộm màu). Mỗi thưởng chỉ chạy một lần cho mỗi unit.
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


## Mô tả hiệu ứng để hiện tooltip; để trống thì tự sinh từ các chỉ số.
func get_effect_text() -> String:
	if description != "":
		return description
	var parts := PackedStringArray()
	for stat_modifier: StatModifier in stat_modifiers:
		if stat_modifier != null and stat_modifier.value != null:
			parts.append(stat_modifier.describe_full())
	var text := ", ".join(parts)
	if hp_threshold > 0.0:
		text += " khi máu ≤ %d%%" % roundi(hp_threshold * 100.0)
	return text
