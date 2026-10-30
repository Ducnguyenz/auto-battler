class_name Trait
extends Resource
## Mot toc he / he (trait) cua unit — tuong duong data/traits cua bai giang ep12.
##
## Du an nay dang dung `UnitStats.traits: Array[String]` (ten toc he) thay vi
## `Array[Trait]` nhu bai giang. Vi vay class nay vua la resource du lieu, vua
## co ham phan giai ten -> Trait de cac UI cu van doc duoc du lieu cu.
##
## Cac file data/units/knight.tres va archers.tres dang duoc bao ve, khong sua
## truc tiep. `ensure_default_traits()` se gan mac dinh theo ten unit luc chay
## (Knight = Human/Fighter, Archers = Human/Ranger). Khi nguoi dung them traits
## vao file .tres thi ham nay se ton trong du lieu da co.

const HIGHLIGHT_COLOR := "fafa82"

## Ten trait -> file resource. Them trait moi thi them 1 dong o day.
const TRAIT_PATHS := {
	"Human": "res://data/traits/human.tres",
	"Fighter": "res://data/traits/fighter.tres",
	"Ranger": "res://data/traits/ranger.tres",
	"Elf": "res://data/traits/elf.tres",
	"Wizard": "res://data/traits/wizard.tres",
	"Noble": "res://data/traits/noble.tres",
	"Viking": "res://data/traits/viking.tres",
}

## Fallback cho cac unit cu chua co traits trong .tres (file duoc bao ve).
const DEFAULT_UNIT_TRAITS := {
	"Knight": ["Human", "Fighter"],
	"Archers": ["Human", "Ranger"],
}

@export var name: String
## Icon trait. Hien tai dung coin.png lam placeholder, thay bang anh that sau.
@export var icon: Texture2D
@export_multiline var description := ""
## So moc kich hoat (vi du Human: 2/4/6 unit khac ten).
@export_range(1, 5) var levels := 1
@export var unit_requirements: Array[int] = []
## Moi phan tu = 1 moc (khop unit_requirements). De trong = trait chi de hien,
## chua co hieu ung. Xem data/traits/bonuses/.
@export var trait_bonuses: Array[TraitBonus] = []

static var _trait_cache: Dictionary = {}


## Tra Trait theo ten, co cache de khong load resource lap lai.
static func get_by_name(trait_name: String) -> Trait:
	if _trait_cache.has(trait_name):
		return _trait_cache[trait_name]
	var path: String = TRAIT_PATHS.get(trait_name, "")
	var data: Trait = null
	if path != "":
		data = load(path) as Trait
	_trait_cache[trait_name] = data
	return data


## Gan traits mac dinh cho unit cu. Chi lam khi mang traits dang rong.
static func ensure_default_traits(stats) -> void:
	if stats == null or stats.traits == null or not stats.traits.is_empty():
		return
	var defaults: Array = DEFAULT_UNIT_TRAITS.get(stats.name, [])
	if not defaults.is_empty():
		stats.traits.assign(defaults)


## Danh sach Trait cua 1 UnitStats. Uu tien traits ghi trong .tres, sau do
## moi den fallback theo ten unit.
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


## Ten trait cua 1 unit, dung cho card shop.
static func get_trait_names_for_unit(stats) -> PackedStringArray:
	var out := PackedStringArray()
	for data: Trait in get_traits_for_unit(stats):
		out.append(data.name)
	return out


## Tap trait duy nhat co tren cac unit trong mang.
static func get_unique_traits_for_units(units: Array[UnitRec]) -> Array[Trait]:
	var out: Array[Trait] = []
	for rec: UnitRec in units:
		if rec == null or rec.stats == null:
			continue
		for data: Trait in get_traits_for_unit(rec.stats):
			if not out.has(data):
				out.append(data)
	return out


## Dem so unit KHAC TEN dang co trait nay (giong bai giang ep12).
func get_unique_unit_count(units: Array[UnitRec]) -> int:
	var seen := {}
	for rec: UnitRec in units:
		if rec == null or rec.stats == null:
			continue
		if not get_traits_for_unit(rec.stats).has(self):
			continue
		seen[rec.stats.name] = true
	return seen.size()


## Tap trait duy nhat cua cac unit TRONG TRAN (BattleUnitData).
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


## Dem unit KHAC TEN dang co trait nay trong danh sach BattleUnitData.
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


func is_active(unit_count: int) -> bool:
	if unit_requirements.is_empty():
		return false
	return unit_count >= unit_requirements[0]


## Bonus cua moc CAO NHAT da dat duoc. Null = chua du moc / trait chua co bonus.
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


## Render "2/4/6", to mau moc da dat duoc bang BBCode.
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
