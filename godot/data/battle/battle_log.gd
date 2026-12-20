class_name BattleLog
extends RefCounted
## Xuất log trận đấu ra JSONL để train AI sau này — tách biệt hoàn toàn với gameplay.
## Mặc định tắt (không mở file, không tạo node); bật bằng biến môi trường AUTOBATTLER_LOG=1
## (hoặc project setting autobattler/battle_log). Thư mục ghi đổi bằng AUTOBATTLER_LOG_DIR
## (mặc định user://battle_logs). Khi tắt thì chỉ tốn một phép kiểm tra boolean trong BattleHandler.
## Mỗi dòng là một JSON độc lập (battle_start / tick / battle_end) gồm grid, unit, target, state AI
## và các action move/arrive/attack/hurt/death/shoot/cast/ability…

const SCHEMA_VERSION := 4
const DEFAULT_DIR := "user://battle_logs"
## Tần số lấy mẫu tick (giây). Action vẫn được ghi ngay khi có.
const SAMPLE_SECONDS := 0.1

var enabled := false
var path := ""

var _file: FileAccess
var _grid: BattleGrid
var _battle_id := ""
var _started_at := 0.0
var _last_sample := -100000.0
## Action giữa hai lần lấy mẫu vẫn phải giữ lại, nếu không log sẽ mất move.
var _pending_actions: Array[Dictionary] = []


## Tạo bộ ghi log với trạng thái bật/tắt và đường dẫn file kèm theo.
func _init(p_enabled: bool = false, p_path: String = "") -> void:
	enabled = p_enabled
	path = p_path


## Đọc cấu hình bật/tắt. Ưu tiên biến môi trường để chạy test/train từ CLI.
static func logging_enabled() -> bool:
	var value := OS.get_environment("AUTOBATTLER_LOG").strip_edges().to_lower()
	if value != "":
		return value in ["1", "true", "yes", "on"]
	return bool(ProjectSettings.get_setting("autobattler/battle_log", false))


## Thư mục ghi log (biến môi trường AUTOBATTLER_LOG_DIR, mặc định user://battle_logs).
static func logging_dir() -> String:
	var value := OS.get_environment("AUTOBATTLER_LOG_DIR").strip_edges()
	if value != "":
		return value
	return str(ProjectSettings.get_setting(
		"autobattler/battle_log_dir", DEFAULT_DIR))


## File log đã mở chưa.
func is_open() -> bool:
	return _file != null


## Mở file và ghi dòng battle_start. Không làm gì khi enabled = false.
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


## Ghi snapshot theo tần số SAMPLE_SECONDS. `force` dùng khi kết thúc/xoá phe.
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


## Ghi dòng battle_end rồi đóng file.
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


## Flush và đóng file (nếu đang mở).
func close() -> void:
	if _file != null:
		_file.flush()
		_file.close()
		_file = null


## Đường dẫn file log mặc định theo thời gian trong thư mục ghi.
func _default_path() -> String:
	var stamp := Time.get_datetime_string_from_system()
	stamp = stamp.replace(":", "-").replace("T", "_")
	return logging_dir().path_join(
		"battle_%s_%d.jsonl" % [stamp, Time.get_ticks_msec()])


## Ghi một dòng JSON và flush ngay để trận tắt giữa chừng vẫn còn dữ liệu train.
func _write_line(data: Dictionary) -> void:
	if _file == null:
		return
	_file.store_line(JSON.stringify(data))
	# Flush để trận bị tắt giữa chừng vẫn còn dữ liệu train.
	_file.flush()


## Dạng Dictionary của lưới trận để ghi vào log.
func _grid_dict() -> Dictionary:
	if _grid == null:
		return {}
	return {
		"size": [_grid.size.x, _grid.size.y],
		"field_size": [_grid.field_size.x, _grid.field_size.y],
		"cell_size": [_grid.cell_size.x, _grid.cell_size.y],
		"origin": [_grid.origin.x, _grid.origin.y],
	}


## Danh sách unit dạng Dictionary để ghi vào log.
func _units_list(p_units: Array[BattleUnitData]) -> Array:
	var out: Array = []
	for data: BattleUnitData in p_units:
		if data == null:
			continue
		out.append(_unit_dict(data))
	return out


## Một unit dạng Dictionary để ghi vào log.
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
