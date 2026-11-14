extends Node

var _ok := 0
var _fail := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_ok += 1
		print("  ok: %s" % msg)
	else:
		_fail += 1
		printerr("  FAIL: %s" % msg)


func _ready() -> void:
	print("=== test_all_abilities ===")
	_test_unit_configs()
	_test_tooltip_descriptions()
	_test_bear_ground_slam()
	_test_demon_hellfire_burst()
	_test_harry_arcane_missiles()
	_test_hero_radiant_strike()
	_test_ninja_shuriken_fan()
	_test_rival_hail_of_arrows()
	_test_projectile_spin_and_fx_velocity()

	print("\n=== %d ok / %d FAIL ===" % [_ok, _fail])
	get_tree().quit(0 if _fail == 0 else 1)


func _test_unit_configs() -> void:
	print("\n-- Check 9 Units & Abilities --")
	var unit_names := ["archers", "bear", "demon", "harry", "hero", "knight", "mage", "ninja", "rival"]
	for uname in unit_names:
		var path := "res://data/units/%s.tres" % uname
		var stats := load(path) as UnitStats
		_assert(stats != null, "%s stats loads" % uname)
		_assert(stats.max_mana > 0, "%s has max_mana > 0 (%d)" % [uname, stats.max_mana])
		_assert(stats.ability != null, "%s has assigned ability" % uname)
		if stats.ability != null:
			_assert(stats.ability.name != "", "%s ability has name: '%s'" % [uname, stats.ability.name])
			_assert(stats.ability.texture != null, "%s ability has texture" % uname)
			_assert(stats.ability.sound != null, "%s ability has sound" % uname)
			_assert(stats.ability.damage_ratio > 0.0, "%s ability has damage_ratio > 0" % uname)


func _test_tooltip_descriptions() -> void:
	print("\n-- Check Tooltip Ability Descriptions --")
	var unit_tooltip_script = load("res://scenes/tooltips/unit_tooltip.gd")
	var unit_names := ["bear", "demon", "harry", "hero", "ninja", "rival", "knight", "archers", "mage"]
	for uname in unit_names:
		var stats := load("res://data/units/%s.tres" % uname) as UnitStats
		var desc: String = unit_tooltip_script.get_ability_desc(stats.ability, stats, 10.0, 20.0)
		_assert(desc != "" and not desc.is_empty(), "%s ability desc generated: %s" % [uname, desc])
		_assert(not desc.contains("null"), "%s ability desc has no nulls" % uname)


func _test_bear_ground_slam() -> void:
	print("\n-- Test Bear Ground Slam (AREA_BURST + Knockback + Self Shield) --")
	var grid := BattleGrid.make(Vector2.ZERO, Vector2i(32, 32), Vector2i(8, 14), 8)
	var sim := BattleSim.new()
	var bear_stats := load("res://data/units/bear.tres") as UnitStats
	var archers_stats := load("res://data/units/archers.tres") as UnitStats

	# Bear at (3, 3), enemy 1 at (3, 4) [1 tile away], enemy 2 at (3, 2) [1 tile away], enemy 3 at (6, 6) [far away]
	var bear := BattleUnitData.new(bear_stats, UnitStats.Team.PLAYER)
	bear.id = 1
	bear.tile = Vector2i(3, 3)
	bear.pos = grid.to_world(bear.tile)

	var enemy1 := BattleUnitData.new(archers_stats, UnitStats.Team.ENEMY)
	enemy1.id = 2
	enemy1.tile = Vector2i(3, 4)
	enemy1.pos = grid.to_world(enemy1.tile)

	var enemy2 := BattleUnitData.new(archers_stats, UnitStats.Team.ENEMY)
	enemy2.id = 3
	enemy2.tile = Vector2i(3, 2)
	enemy2.pos = grid.to_world(enemy2.tile)

	var enemy3 := BattleUnitData.new(archers_stats, UnitStats.Team.ENEMY)
	enemy3.id = 4
	enemy3.tile = Vector2i(6, 6)
	enemy3.pos = grid.to_world(enemy3.tile)

	var u_list: Array[BattleUnitData] = [bear, enemy1, enemy2, enemy3]
	sim.setup(grid, u_list)

	var e1_hp_before := enemy1.hp
	var e2_hp_before := enemy2.hp
	var e3_hp_before := enemy3.hp

	# Cast Bear ability
	sim._execute_ability(bear)

	_assert(bear.shield >= 20.0, "Bear gained self shield (shield = %.1f)" % bear.shield)
	_assert(enemy1.hp < e1_hp_before, "Enemy 1 in radius took damage")
	_assert(enemy2.hp < e2_hp_before, "Enemy 2 in radius took damage")
	_assert(enemy3.hp == e3_hp_before, "Enemy 3 far away was untouched")
	_assert(sim.ability_fx.size() > 0, "Spawned ability FX (count = %d)" % sim.ability_fx.size())


func _test_demon_hellfire_burst() -> void:
	print("\n-- Test Demon Hellfire Burst (AREA_BURST + Ring FX) --")
	var grid := BattleGrid.make(Vector2.ZERO, Vector2i(32, 32), Vector2i(8, 14), 8)
	var sim := BattleSim.new()
	var demon_stats := load("res://data/units/demon.tres") as UnitStats
	var archers_stats := load("res://data/units/archers.tres") as UnitStats

	var demon := BattleUnitData.new(demon_stats, UnitStats.Team.PLAYER)
	demon.id = 1
	demon.tile = Vector2i(4, 4)
	demon.pos = grid.to_world(demon.tile)

	var enemy := BattleUnitData.new(archers_stats, UnitStats.Team.ENEMY)
	enemy.id = 2
	enemy.tile = Vector2i(5, 4)
	enemy.pos = grid.to_world(enemy.tile)

	var u_list: Array[BattleUnitData] = [demon, enemy]
	sim.setup(grid, u_list)

	var hp_before := enemy.hp
	sim._execute_ability(demon)

	_assert(enemy.hp < hp_before, "Enemy took hellfire damage")
	# Central burst (1) + 6 ring particles = 7 FX total
	_assert(sim.ability_fx.size() == 7, "Demon spawned 7 FX (1 central + 6 ring), got %d" % sim.ability_fx.size())


func _test_harry_arcane_missiles() -> void:
	print("\n-- Test Harry Arcane Missiles (ORB_VOLLEY 4 orbs) --")
	var grid := BattleGrid.make(Vector2.ZERO, Vector2i(32, 32), Vector2i(8, 14), 8)
	var sim := BattleSim.new()
	var harry_stats := load("res://data/units/harry.tres") as UnitStats
	var archers_stats := load("res://data/units/archers.tres") as UnitStats

	var harry := BattleUnitData.new(harry_stats, UnitStats.Team.PLAYER)
	harry.id = 1
	harry.tile = Vector2i(2, 2)
	harry.pos = grid.to_world(harry.tile)

	var enemy := BattleUnitData.new(archers_stats, UnitStats.Team.ENEMY)
	enemy.id = 2
	enemy.tile = Vector2i(4, 2)
	enemy.pos = grid.to_world(enemy.tile)

	var u_list: Array[BattleUnitData] = [harry, enemy]
	sim.setup(grid, u_list)

	sim._execute_ability(harry)
	_assert(sim.projectiles.size() == 4, "Harry spawned 4 orbital projectiles, got %d" % sim.projectiles.size())
	_assert(sim.projectiles[0].launch_delay > 0.0, "Projectile has launch delay for swirling orbit")


func _test_hero_radiant_strike() -> void:
	print("\n-- Test Hero Radiant Strike (CLEAVE + Self Shield) --")
	var grid := BattleGrid.make(Vector2.ZERO, Vector2i(32, 32), Vector2i(8, 14), 8)
	var sim := BattleSim.new()
	var hero_stats := load("res://data/units/hero.tres") as UnitStats
	var archers_stats := load("res://data/units/archers.tres") as UnitStats

	var hero := BattleUnitData.new(hero_stats, UnitStats.Team.PLAYER)
	hero.id = 1
	hero.tile = Vector2i(2, 2)
	hero.pos = grid.to_world(hero.tile)

	var enemy := BattleUnitData.new(archers_stats, UnitStats.Team.ENEMY)
	enemy.id = 2
	enemy.tile = Vector2i(3, 2)
	enemy.pos = grid.to_world(enemy.tile)
	hero.target = enemy

	var u_list: Array[BattleUnitData] = [hero, enemy]
	sim.setup(grid, u_list)

	var hp_before := enemy.hp
	sim._execute_ability(hero)

	_assert(hero.shield >= 15.0, "Hero gained self shield (shield = %.1f)" % hero.shield)
	_assert(enemy.hp < hp_before, "Enemy took radiant strike damage")
	_assert(sim.ability_fx.size() == 1, "Spawned 1 sword sweep FX")


func _test_ninja_shuriken_fan() -> void:
	print("\n-- Test Ninja Shuriken Fan (SPREAD_SHOT 3 projectiles + Spin) --")
	var grid := BattleGrid.make(Vector2.ZERO, Vector2i(32, 32), Vector2i(8, 14), 8)
	var sim := BattleSim.new()
	var ninja_stats := load("res://data/units/ninja.tres") as UnitStats
	var archers_stats := load("res://data/units/archers.tres") as UnitStats

	var ninja := BattleUnitData.new(ninja_stats, UnitStats.Team.PLAYER)
	ninja.id = 1
	ninja.tile = Vector2i(2, 2)
	ninja.pos = grid.to_world(ninja.tile)

	var enemy := BattleUnitData.new(archers_stats, UnitStats.Team.ENEMY)
	enemy.id = 2
	enemy.tile = Vector2i(5, 2)
	enemy.pos = grid.to_world(enemy.tile)
	ninja.target = enemy

	var u_list: Array[BattleUnitData] = [ninja, enemy]
	sim.setup(grid, u_list)

	sim._execute_ability(ninja)

	_assert(sim.projectiles.size() == 3, "Ninja spawned 3 fan projectiles, got %d" % sim.projectiles.size())
	_assert(sim.projectiles[0].spin_speed > 0.0, "Ninja shurikens have spin_speed (%.1f)" % sim.projectiles[0].spin_speed)
	_assert(sim.projectiles[0].pierce == true, "Ninja shurikens pierce")
	_assert(sim.projectiles[0].max_targets == 2, "Ninja shurikens hit max 2 targets")


func _test_rival_hail_of_arrows() -> void:
	print("\n-- Test Rival Hail of Arrows (SPREAD_SHOT 5 arrows) --")
	var grid := BattleGrid.make(Vector2.ZERO, Vector2i(32, 32), Vector2i(8, 14), 8)
	var sim := BattleSim.new()
	var rival_stats := load("res://data/units/rival.tres") as UnitStats
	var archers_stats := load("res://data/units/archers.tres") as UnitStats

	var rival := BattleUnitData.new(rival_stats, UnitStats.Team.PLAYER)
	rival.id = 1
	rival.tile = Vector2i(1, 2)
	rival.pos = grid.to_world(rival.tile)

	var enemy := BattleUnitData.new(archers_stats, UnitStats.Team.ENEMY)
	enemy.id = 2
	enemy.tile = Vector2i(5, 2)
	enemy.pos = grid.to_world(enemy.tile)
	rival.target = enemy

	var u_list: Array[BattleUnitData] = [rival, enemy]
	sim.setup(grid, u_list)

	sim._execute_ability(rival)

	_assert(sim.projectiles.size() == 5, "Rival spawned 5 fan arrows, got %d" % sim.projectiles.size())
	_assert(sim.projectiles[0].max_targets == 1, "Rival arrows stop on first target hit")


func _test_projectile_spin_and_fx_velocity() -> void:
	print("\n-- Test Projectile Spin & FX Velocity Ticking --")
	var p := BattleProjectile.new()
	p.spin_speed = 10.0
	p.tick(0.1)
	_assert(p.current_spin > 0.9, "Projectile spin advances with tick (current_spin = %.2f)" % p.current_spin)

	var fx := BattleAbilityFx.new()
	fx.pos = Vector2(10, 10)
	fx.velocity = Vector2(100, 0)
	fx.tick(0.1)
	_assert(fx.pos.x > 19.9, "FX pos advances with velocity (pos.x = %.2f)" % fx.pos.x)
