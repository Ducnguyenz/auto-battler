class_name Trait
extends Resource
## Một hệ (trait) của unit.
## Dự án dùng `UnitStats.traits: Array[String]` (tên hệ) nên class này vừa là resource dữ liệu,
## vừa có hàm phân giải tên -> Trait để các UI cũ vẫn đọc được dữ liệu cũ.
## Trait mặc định cho unit cũ do `ensure_default_traits()` gán lúc chạy theo tên unit.

const HIGHLIGHT_COLOR := "fafa82"

## Tên trait -> file resource. Thêm trait mới thì thêm một dòng ở đây.
const TRAIT_PATHS := {
	"Human": "res://data/traits/human.tres",
	"Fighter": "res://data/traits/fighter.tres",
	"Ranger": "res://data/traits/ranger.tres",
	"Elf": "res://data/traits/elf.tres",
	"Wizard": "res://data/traits/wizard.tres",
	"Noble": "res://data/traits/noble.tres",
	"Viking": "res://data/traits/viking.tres",
}

## Mặc định cho unit chưa có traits trong .tres.
const DEFAULT_UNIT_TRAITS := {
	"Kỵ Sĩ": ["Human", "Fighter"],
	"Cung Thủ": ["Human", "Ranger"],
}

## Tên hệ hiển thị trong UI/tooltip.
@export var name: String
## Icon của hệ. Hiện tại dùng coin.png làm placeholder.
@export var icon: Texture2D
## Mô tả hệ hiển thị trong tooltip.
@export_multiline var description := ""
## Số mốc kích hoạt (ví dụ Human: 2/4/6 unit khác tên).
@export_range(1, 5) var levels := 1
## Số unit khác tên cần cho từng mốc, khớp thứ tự với `trait_bonuses`.
@export var unit_requirements: Array[int] = []
## Mỗi phần tử ứng với một mốc. Để trống = hệ chỉ để hiển thị, chưa có hiệu ứng.
@export var trait_bonuses: Array[TraitBonus] = []

static var _trait_cache: Dictionary = {}


## Tra Trait theo tên, có cache để không load resource lặp lại.
static func get_by_name(trait_name: String) -> Trait:
	if _trait_cache.has(trait_name):
		return _trait_cache[trait_name]
	var path: String = TRAIT_PATHS.get(trait_name, "")
	var data: Trait = null
	if path != "":
		data = load(path) as Trait
	_trait_cache[trait_name] = data
	return data


## Gán trait mặc định cho unit cũ. Chỉ chạy khi mảng traits đang rỗng.
static func ensure_default_traits(stats) -> void:
	if stats == null or stats.traits == null or not stats.traits.is_empty():
		return
	var defaults: Array = DEFAULT_UNIT_TRAITS.get(stats.name, [])
	if not defaults.is_empty():
		stats.traits.assign(defaults)


## Danh sách Trait của một UnitStats: ưu tiên traits trong .tres, sau đó mới đến mặc định theo tên unit.
static func get_traits_for_unit(stats) -> Array[Trait]:
	var out: Array[Trait] = []
	if stats == null:
		return out
	var names: Array = []
	if stats.traits != null and not stats.traits.is_empty():
		names.assign(stats.traits)
	else:
		names.assign(DEFAULT_UNIT_TRAITS.get(stats.name, []))
	for trait_name: String in names:
		var data := get_by_name(trait_name)
		if data != null:
			out.append(data)
	return out


## Tên trait của một unit, dùng cho thẻ shop.
static func get_trait_names_for_unit(stats) -> PackedStringArray:
	var out := PackedStringArray()
	for data: Trait in get_traits_for_unit(stats):
		out.append(data.name)
	return out


## Tập trait duy nhất có trên các unit trong mảng.
static func get_unique_traits_for_units(units: Array[UnitRec]) -> Array[Trait]:
	var out: Array[Trait] = []
	for rec: UnitRec in units:
		if rec == null or rec.stats == null:
			continue
		for data: Trait in get_traits_for_unit(rec.stats):
			if not out.has(data):
				out.append(data)
	return out


## Đếm số unit khác tên đang có trait này.
func get_unique_unit_count(units: Array[UnitRec]) -> int:
	var seen := {}
	for rec: UnitRec in units:
		if rec == null or rec.stats == null:
			continue
		if not get_traits_for_unit(rec.stats).has(self):
			continue
		seen[rec.stats.name] = true
	return seen.size()


## Tập trait duy nhất của các unit trong trận (BattleUnitData).
static func get_unique_traits_for_battle_units(
		units: Array[BattleUnitData]) -> Array[Trait]:
	var out: Array[Trait] = []
	for data: BattleUnitData in units:
		if data == null or data.stats == null:
			continue
		for trait_data: Trait in get_traits_for_unit(data.stats):
			if not out.has(trait_data):
				out.append(trait_data)
	return out


## Đếm unit khác tên đang có trait này trong danh sách BattleUnitData.
func get_unique_unit_count_for_battle_units(
		units: Array[BattleUnitData]) -> int:
	var seen := {}
	for data: BattleUnitData in units:
		if data == null or data.stats == null:
			continue
		if not get_traits_for_unit(data.stats).has(self):
			continue
		seen[data.stats.name] = true
	return seen.size()


## Hệ đã đạt mốc kích hoạt đầu tiên chưa.
func is_active(unit_count: int) -> bool:
	if unit_requirements.is_empty():
		return false
	return unit_count >= unit_requirements[0]


## Thưởng của mốc cao nhất đã đạt. Null = chưa đủ mốc / trait chưa có thưởng.
func get_active_bonus(unit_count: int) -> TraitBonus:
	if trait_bonuses.is_empty() or unit_requirements.is_empty():
		return null
	var reached := -1
	for i in mini(unit_requirements.size(), trait_bonuses.size()):
		if unit_count >= unit_requirements[i]:
			reached = i
	if reached < 0:
		return null
	return trait_bonuses[reached]


## Render "2/4/6", tô màu mốc đã đạt bằng BBCode.
func get_levels_bbcode(unit_count: int) -> String:
	if unit_requirements.is_empty():
		return ""
	var active_index := -1
	for i in unit_requirements.size():
		if unit_count >= unit_requirements[i]:
			active_index = i
	var parts := PackedStringArray()
	for i in unit_requirements.size():
		var value := str(unit_requirements[i])
		if i == active_index:
			parts.append("[color=#%s]%s[/color]" % [HIGHLIGHT_COLOR, value])
		else:
			parts.append(value)
	return "/".join(parts)
