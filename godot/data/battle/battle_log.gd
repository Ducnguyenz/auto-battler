class_name BattleLog
extends RefCounted
## Xuat log tran dau ra JSONL de train AI sau nay.
##
## Day la SIDECAR tach biet hoan toan voi gameplay:
##   - Mac dinh TAT. Khong mo file, khong tao node, khong doi BattleSim.
##   - Bat bang bien moi truong AUTOBATTLER_LOG=1 (hoac project setting
##     autobattler/battle_log).
##   - Thu muc ghi co the doi bang AUTOBATTLER_LOG_DIR (mac dinh user://battle_logs).
##
## Moi dong la 1 JSON doc lap (JSONL):
##   {"type":"battle_start", ...}
##   {"type":"tick", "t":..., "units":[...], "actions":[...]}
##   {"type":"battle_end", "winner":"player", ...}
##
## Du lieu du de train navigation sau nay: grid, unit id/team/tile/pos/hp,
## target, state AI, va action move / arrive / state / attack / hurt / death.
## Ep6 them chi so tran (attack_range / attack_speed / attack_damage / hp_max /
## mp_max). Ep7 don danh tru HP that nen "hurt"/"death" duoc ghi khi don trung
## (unit chet bi go khoi danh sach ngay trong tick do). Khi tat log thi chi co 1
## phep kiem tra boolean trong BattleHandler, khong anh huong logic tran.
## Ep8 them action "shoot" (ban dan) va "projectile_hit"/"projectile_miss" (dan
## toi noi); "hurt"/"death" cua danh xa den sau "shoot" 1 khoang bay.
## Ep9 them action "cast" (bat dau dung ky nang, mana ve 0), "ability" (phat
## hieu ung), "ability_hit" (1 enemy trung don ky nang) va "knockback" (bi day
## lui); tran van ghi "hurt"/"death" khi HP ve 0.

const SCHEMA_VERSION := 4
const DEFAULT_DIR := "user://battle_logs"
## Tan so lay mau tick (giay). Action van duoc ghi ngay khi co.
const SAMPLE_SECONDS := 0.1

var enabled := false
var path := ""

var _file: FileAccess
var _grid: BattleGrid
var _battle_id := ""
var _started_at := 0.0
var _last_sample := -100000.0
## Action giua 2 lan sample van phai duoc giu lai, neu khong log se mat move.
var _pending_actions: Array[Dictionary] = []


func _init(p_enabled: bool = false, p_path: String = "") -> void:
	enabled = p_enabled
	path = p_path


## Doc cau hinh bat/tat. Uu tien bien moi truong de chay test / train tu CLI.
static func logging_enabled() -> bool:
	var value := OS.get_environment("AUTOBATTLER_LOG").strip_edges().to_lower()
	if value != "":
		return value in ["1", "true", "yes", "on"]
	return bool(ProjectSettings.get_setting("autobattler/battle_log", false))


static func logging_dir() -> String:
	var value := OS.get_environment("AUTOBATTLER_LOG_DIR").strip_edges()
	if value != "":
		return value
	return str(ProjectSettings.get_setting(
		"autobattler/battle_log_dir", DEFAULT_DIR))


func is_open() -> bool:
	return _file != null


## Mo file va ghi dong battle_start. No-op khi enabled = false.
func begin(p_battle_id: String, p_grid: BattleGrid,
		p_units: Array[BattleUnitData]) -> void:
	if not enabled or _file != null:
		return
	_grid = p_grid
	_battle_id = p_battle_id
	_started_at = Time.get_unix_time_from_system()
	_pending_actions.clear()
	if path == "":
		path = _default_path()
	var dir := path.get_base_dir()
	if dir != "":
		var err := DirAccess.make_dir_recursive_absolute(
			ProjectSettings.globalize_path(dir))
		if err != OK and err != ERR_ALREADY_EXISTS:
			push_warning("BattleLog: khong tao duoc thu muc %s (err %d)" % [dir, err])
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		push_warning("BattleLog: khong mo duoc file %s" % path)
		enabled = false
		return
	_write_line({
		"type": "battle_start",
		"schema": SCHEMA_VERSION,
		"battle_id": _battle_id,
		"started_at": _started_at,
		"grid": _grid_dict(),
		"units": _units_list(p_units),
	})
	print("BattleLog: ghi log tai ", path)


## Ghi snapshot theo tan so SAMPLE_SECONDS. `force` dung khi ket thuc / xoa phe.
func record_tick(p_time: float, p_units: Array[BattleUnitData],
		p_actions: Array[Dictionary], force: bool = false) -> void:
	if _file == null:
		return
	_pending_actions.append_array(p_actions)
	if not force and p_time - _last_sample < SAMPLE_SECONDS:
		return
	_last_sample = p_time
	var actions: Array[Dictionary] = []
	actions.append_array(_pending_actions)
	_pending_actions.clear()
	_write_line({
		"type": "tick",
		"t": snappedf(p_time, 0.001),
		"units": _units_list(p_units),
		"actions": actions,
	})


func end(winner: String, p_time: float,
		p_units: Array[BattleUnitData] = []) -> void:
	if _file == null:
		return
	_write_line({
		"type": "battle_end",
		"winner": winner,
		"t": snappedf(p_time, 0.001),
		"duration": snappedf(Time.get_unix_time_from_system() - _started_at, 0.001),
		"units": _units_list(p_units),
		"actions": _pending_actions.duplicate(),
	})
	_pending_actions.clear()
	close()
	print("BattleLog: ket thuc ", path)


func close() -> void:
	if _file != null:
		_file.flush()
		_file.close()
		_file = null


func _default_path() -> String:
	var stamp := Time.get_datetime_string_from_system()
	stamp = stamp.replace(":", "-").replace("T", "_")
	return logging_dir().path_join(
		"battle_%s_%d.jsonl" % [stamp, Time.get_ticks_msec()])


func _write_line(data: Dictionary) -> void:
	if _file == null:
		return
	_file.store_line(JSON.stringify(data))
	# Flush de tran bi tat giua chung van con du lieu train.
	_file.flush()


func _grid_dict() -> Dictionary:
	if _grid == null:
		return {}
	return {
		"size": [_grid.size.x, _grid.size.y],
		"field_size": [_grid.field_size.x, _grid.field_size.y],
		"cell_size": [_grid.cell_size.x, _grid.cell_size.y],
		"origin": [_grid.origin.x, _grid.origin.y],
	}


func _units_list(p_units: Array[BattleUnitData]) -> Array:
	var out: Array = []
	for data: BattleUnitData in p_units:
		if data == null:
			continue
		out.append(_unit_dict(data))
	return out


func _unit_dict(data: BattleUnitData) -> Dictionary:
	var name := ""
	var tier := 0
	var attack_range := 0
	var attack_speed := 0.0
	var attack_damage := 0
	if data.stats != null:
		name = str(data.stats.name)
		tier = data.stats.tier
		attack_range = data.stats.attack_range
		attack_speed = snappedf(data.stats.attack_speed, 0.001)
		attack_damage = data.stats.get_attack_damage()
	return {
		"id": data.id,
		"team": "enemy" if data.team == UnitStats.Team.ENEMY else "player",
		"name": name,
		"tier": tier,
		"tile": [data.tile.x, data.tile.y],
		"home": [data.home_tile.x, data.home_tile.y],
		"pos": [snappedf(data.pos.x, 0.01), snappedf(data.pos.y, 0.01)],
		"hp": snappedf(data.hp, 0.01),
		"hp_max": snappedf(data.hp_max, 0.01),
		"mp": snappedf(data.mp, 0.01),
		"mp_max": snappedf(data.mp_max, 0.01),
		"stamina": snappedf(data.stamina, 0.01),
		"dead": data.dead,
		"attack_range": attack_range,
		"attack_speed": attack_speed,
		"attack_damage": attack_damage,
		"anim": data.anim,
		"flip": data.flip,
		"target": data.target.id if data.target != null else -1,
		"state": data.state_name(),
		"attacks": data.attack_count,
	}
