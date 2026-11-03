extends Node

const FIGHTER := preload("res://data/traits/fighter.tres")
const WIZARD := preload("res://data/traits/wizard.tres")
const RANGER := preload("res://data/traits/ranger.tres")
const HUMAN := preload("res://data/traits/human.tres")
const NOBLE := preload("res://data/traits/noble.tres")
const ELF := preload("res://data/traits/elf.tres")
const VIKING := preload("res://data/traits/viking.tres")

const KNIGHT := preload("res://data/units/knight.tres")
const ARCHERS := preload("res://data/units/archers.tres")
const HERO := preload("res://data/units/hero.tres")
const MAGE := preload("res://data/units/mage.tres")
const HARRY := preload("res://data/units/harry.tres")
const BEAR := preload("res://data/units/bear.tres")
const DEMON := preload("res://data/units/demon.tres")
const NINJA := preload("res://data/units/ninja.tres")
const RIVAL := preload("res://data/units/rival.tres")

const TOOLTIP_HANDLER := preload("res://scenes/tooltips/tooltip_handler.gd")

var _ok := 0
var _fail := 0

func _check(desc: String, cond: bool) -> void:
	if cond:
		_ok += 1
		print("  ok   ", desc)
	else:
		_fail += 1
		printerr("  FAIL ", desc)

func _ready() -> void:
	print("=== test_all_traits ===")
	_test_trait_structures()
	_test_fighter_bonuses()
	_test_wizard_bonuses()
	_test_ranger_bonuses()
	_test_human_bonuses()
	_test_noble_bonuses()
	_test_trait_tooltips()
	_finish()

func _test_trait_structures() -> void:
	for trait_name in Trait.TRAIT_PATHS:
		var t := Trait.get_by_name(trait_name)
		_check("Trait %s exists and loaded" % trait_name, t != null)
		_check("Trait %s has unit_requirements" % trait_name, not t.unit_requirements.is_empty())
		_check("Trait %s has full trait_bonuses matching requirements" % trait_name,
			t.trait_bonuses.size() == t.unit_requirements.size())
		for b in t.trait_bonuses:
			_check("Bonus of %s is non-null and has description" % trait_name,
				b != null and b.description != "")

func _test_fighter_bonuses() -> void:
	var u1 := BattleUnitData.new(BearStatsStub(), UnitStats.Team.PLAYER)
	u1.tile = Vector2i(1, 5)
	var u2 := BattleUnitData.new(KnightStatsStub(), UnitStats.Team.PLAYER)
	u2.tile = Vector2i(2, 5)
	
	var base_ad := float(u1.stats.get_attack_damage())
	var handler := BattleHandler.new()
	handler.apply_loadout([u1, u2])

	var ad_after := u1.modifiers.get_modified_value(base_ad, Modifier.Type.UNIT_AD)
	_check("Fighter 2 units gives +8 AD", is_equal_approx(ad_after, base_ad + 8.0))
	handler.free()

func _test_wizard_bonuses() -> void:
	var u1 := BattleUnitData.new(HarryStatsStub(), UnitStats.Team.PLAYER)
	u1.tile = Vector2i(1, 5)
	var u2 := BattleUnitData.new(MageStatsStub(), UnitStats.Team.PLAYER)
	u2.tile = Vector2i(2, 5)
	
	var base_ap := float(u1.stats.ability_power)
	var handler := BattleHandler.new()
	handler.apply_loadout([u1, u2])

	var ap_after := u1.modifiers.get_modified_value(base_ap, Modifier.Type.UNIT_AP)
	_check("Wizard 2 units gives +15 AP", is_equal_approx(ap_after, base_ap + 15.0))
	handler.free()

func _test_ranger_bonuses() -> void:
	var u1 := BattleUnitData.new(ArchersStatsStub(), UnitStats.Team.PLAYER)
	u1.tile = Vector2i(1, 5)
	var u2 := BattleUnitData.new(RivalStatsStub(), UnitStats.Team.PLAYER)
	u2.tile = Vector2i(2, 5)
	
	var base_interval := u1.stats.get_time_between_attacks()
	var handler := BattleHandler.new()
	handler.apply_loadout([u1, u2])

	var sim := BattleSim.new()
	_check("Ranger 2 units gives +20% AS",
		is_equal_approx(sim.attack_interval_of(u1), base_interval / 1.20))
	handler.free()

func _test_human_bonuses() -> void:
	var u1 := BattleUnitData.new(KnightStatsStub(), UnitStats.Team.PLAYER)
	u1.tile = Vector2i(1, 5)
	var u2 := BattleUnitData.new(ArchersStatsStub(), UnitStats.Team.PLAYER)
	u2.tile = Vector2i(2, 5)
	
	var base_hp := float(u1.stats.get_max_health())
	var base_mana := float(u1.stats.starting_mana)
	var handler := BattleHandler.new()
	handler.apply_loadout([u1, u2])

	_check("Human 2 units gives +30 Max HP", is_equal_approx(u1.hp_max, base_hp + 30.0))
	_check("Human 2 units sets starting mana to base + 10", is_equal_approx(u1.mp, base_mana + 10.0))
	handler.free()

func _test_noble_bonuses() -> void:
	var u1 := BattleUnitData.new(HeroStatsStub(), UnitStats.Team.PLAYER)
	u1.tile = Vector2i(1, 5)
	
	var base_hp := float(u1.stats.get_max_health())
	var base_ad := float(u1.stats.get_attack_damage())
	var handler := BattleHandler.new()
	handler.apply_loadout([u1])

	_check("Noble 1 unit gives +25 Max HP", is_equal_approx(u1.hp_max, base_hp + 25.0))
	var ad_after := u1.modifiers.get_modified_value(base_ad, Modifier.Type.UNIT_AD)
	_check("Noble 1 unit gives +6 AD", is_equal_approx(ad_after, base_ad + 6.0))
	handler.free()

func _test_trait_tooltips() -> void:
	var handler: TooltipHandler = TOOLTIP_HANDLER.new()
	for trait_name in Trait.TRAIT_PATHS:
		var t := Trait.get_by_name(trait_name)
		var tt := handler.make_trait_tooltip(t)
		_check("Tooltip for %s is created" % trait_name, tt != null)
		_check("Tooltip details for %s not empty" % trait_name, tt.tooltip_data != null and tt.tooltip_data.details != "")
		_check("Tooltip for %s uses English" % trait_name, not tt.tooltip_data.details.contains("Kích hoạt"))
		tt.free()
	handler.free()

func _finish() -> void:
	print("=== %d ok / %d FAIL" % [_ok, _fail])
	if _fail > 0:
		get_tree().quit(1)
	else:
		get_tree().quit(0)

# Stubs to safely test units with traits
func BearStatsStub() -> UnitStats:
	var s := BEAR.duplicate() as UnitStats
	s.traits = ["Viking", "Fighter"]
	return s

func KnightStatsStub() -> UnitStats:
	var s := KNIGHT.duplicate() as UnitStats
	s.traits = ["Human", "Fighter"]
	return s

func HarryStatsStub() -> UnitStats:
	var s := HARRY.duplicate() as UnitStats
	s.traits = ["Elf", "Wizard"]
	return s

func MageStatsStub() -> UnitStats:
	var s := MAGE.duplicate() as UnitStats
	s.traits = ["Elf", "Wizard"]
	return s

func ArchersStatsStub() -> UnitStats:
	var s := ARCHERS.duplicate() as UnitStats
	s.traits = ["Human", "Ranger"]
	return s

func RivalStatsStub() -> UnitStats:
	var s := RIVAL.duplicate() as UnitStats
	s.traits = ["Elf", "Ranger"]
	return s

func HeroStatsStub() -> UnitStats:
	var s := HERO.duplicate() as UnitStats
	s.traits = ["Human", "Noble"]
	return s
