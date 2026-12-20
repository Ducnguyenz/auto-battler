class_name UnitPool
extends Node2D
## Object pool cho Unit: dùng lại node đã tạo thay vì instantiate()/queue_free() mỗi lần mua/bán unit.
## Một unit là một cây node + một ShaderMaterial cho viền; mua/bán liên tục mà tạo-huỷ liên tục sẽ giật và sinh rác. Pool giữ sẵn node đã tạo, chỉ ẩn/hiện lại.
## Cùng một loại thì share chung: pool giữ instance UnitStats của loại đó (mọi unit cùng loại gắn lại chính instance ấy, không copy);
## texture skin do ResourceLoader cache theo đường dẫn nên mọi unit dùng chung một instance texture; sub_resource trong unit.tscn cũng được chia sẻ sẵn.
## Riêng ShaderMaterial không dùng chung được vì mỗi unit cần `boost` (hover) và `phase` riêng.
## Cách dùng: đặt UnitPool trong scene, gán vào UnitSpawner.pool, điền `prewarm` nếu muốn có sẵn unit lúc đầu trận.
## Unit trong pool: ẩn (visible = false), không nhận chuột, không chạy _process, không ở group "units"/"dragging".

signal unit_acquired(unit: Unit)
signal unit_released(unit: Unit)

const UNIT_SCENE := preload("res://scenes/unit/unit.tscn")

## Các loại unit tạo sẵn lúc đầu trận (xem UnitPoolEntry).
@export var prewarm: Array[UnitPoolEntry] = []

@export_group("Limits")
## Giữ tối đa bao nhiêu unit trong pool cho mỗi loại. Vượt thì xoá bớt unit cũ nhất.
@export_range(0, 64) var max_idle_per_kind := 8
## Hết unit cùng loại trong pool thì lấy tạm unit loại khác rồi gán lại stats (reconfig).
## Tắt = luôn tạo mới cho loại đó.
@export var reuse_other_kinds := true

## key (đường dẫn .tres) -> { "key": String, "stats": UnitStats, "idle": Array, "live": int }
var _kinds := {}
## Unit đang dùng ngoài pool -> key loại của nó.
var _live := {}
## Unit đang nằm trong pool -> true (chặn trả về hai lần).
var _parked := {}
## Thống kê: số lần instantiate() / số lần dùng lại (soi qua info()/debug_text()).
var _created := 0
var _reused := 0


## Tạo sẵn các unit trong danh sách prewarm.
func _ready() -> void:
	for entry: UnitPoolEntry in prewarm:
		if entry != null:
			prewarm_units(entry.stats, entry.count)


## Tạo sẵn `count` unit loại `stats` để trong pool (chưa hiện).
func prewarm_units(stats: UnitStats, count: int) -> void:
	if stats == null or count <= 0:
		return
	var kind := _get_kind(stats)
	var idle: Array = kind["idle"]
	for i in count:
		var unit := _create()
		_park(unit)
		idle.append(unit)


## Lấy một unit loại `stats` ra dùng (unit đã được dọn sạch trạng thái).
## Vị trí/lớp vẽ (z_index) do nơi gọi quyết định — UnitSpawner đặt qua PlayArea + glide_to. Trả null nếu stats sai.
func acquire(stats: UnitStats) -> Unit:
	if stats == null:
		push_warning("UnitPool.acquire: UnitStats = null.")
		return null
	_prune()

	var kind := _get_kind(stats)
	var idle: Array = kind["idle"]
	var unit: Unit = null

	if not idle.is_empty():
		unit = idle.pop_back()
		_reused += 1
	elif reuse_other_kinds:
		unit = _take_idle_of_any_kind()
		if unit != null:
			_reused += 1
	if unit == null:
		unit = _create()

	# Cùng loại -> dùng đúng instance stats của loại đó.
	if unit.stats != kind["stats"]:
		unit.stats = kind["stats"]

	unit.reset_state()
	unit.visible = true
	unit.input_pickable = true
	unit.process_mode = Node.PROCESS_MODE_INHERIT
	unit.add_to_group("units")

	_parked.erase(unit)
	_live[unit] = String(kind["key"])
	kind["live"] = int(kind["live"]) + 1
	unit_acquired.emit(unit)
	return unit


## Trả một unit về pool (ẩn + tắt xử lý). Unit không do pool tạo ra (ví dụ unit đặt sẵn trong scene) cũng được nhận vào pool luôn.
func release(unit: Unit) -> void:
	if unit == null or not is_instance_valid(unit) or _parked.has(unit):
		return
	_prune()

	if not _live.has(unit):
		# Unit ngoài pool (ví dụ unit đặt sẵn trong scene): nhận nuôi theo loại trong stats của nó.
		# Tính như vừa được pool cấp để số liệu "đang dùng" không lệch.
		if unit.stats == null:
			push_warning("UnitPool.release: unit khong co stats -> khong nhan vao pool.")
			return
		var new_key := String(_get_kind(unit.stats)["key"])
		_live[unit] = new_key
		var adopted: Dictionary = _get_kind_by_key(new_key)
		adopted["live"] = int(adopted["live"]) + 1

	var kind: Dictionary = _get_kind_by_key(String(_live[unit]))
	_live.erase(unit)
	kind["live"] = maxi(int(kind["live"]) - 1, 0)

	unit.reset_state()
	_park(unit)

	var idle: Array = kind["idle"]
	idle.append(unit)
	while idle.size() > max_idle_per_kind:
		_remove(idle.pop_front())

	unit_released.emit(unit)


## Thông tin pool để soi (Remote Inspector / log).
func info() -> Dictionary:
	_prune()
	var out := {}
	for key in _kinds:
		var kind: Dictionary = _kinds[key]
		out[key] = {
			"stats": kind["stats"],
			"idle": (kind["idle"] as Array).size(),
			"live": kind["live"],
		}
	out["|TONG|"] = {
		"instantiated": _created,
		"reused": _reused,
		"live": _live.size(),
		"pooled": _pooled_count(),
	}
	return out


## Bản văn thống kê pool để soi/debug.
func debug_text() -> String:
	var lines := PackedStringArray()
	var all := info()
	for key in all:
		var row: Dictionary = all[key]
		if key == "|TONG|":
			lines.append("TONG: instantiate=%d, dung lai=%d, dang dung=%d, trong pool=%d"
				% [row["instantiated"], row["reused"], row["live"], row["pooled"]])
			continue
		lines.append("%s: dung=%d, trong pool=%d" % [key, row["live"], row["idle"]])
	return "\n".join(lines)


## Unit này do pool quản lý (đang dùng hoặc đang trong pool)?
func owns(unit: Unit) -> bool:
	return _live.has(unit) or _parked.has(unit)


# ---------------------------------------------------------------- noi bo

## Đưa unit về trạng thái nằm trong pool.
func _park(unit: Unit) -> void:
	unit.visible = false
	unit.input_pickable = false
	unit.process_mode = Node.PROCESS_MODE_DISABLED
	unit.remove_from_group("units")
	unit.remove_from_group("dragging")
	if unit.get_parent() != self:
		# Unit đặt sẵn trong scene cũng được dọn về pool (giữ nguyên toạ độ cục bộ).
		unit.reparent(self, false)
	_parked[unit] = true


## Bỏ các tham chiếu tới unit đã bị xoá từ bên ngoài (ai đó queue_free trực tiếp):
## pool không được giữ node đã chết, và số "đang dùng" phải khớp thực tế.
func _prune() -> void:
	for unit in _live.keys():
		if not is_instance_valid(unit):
			var kind: Dictionary = _kinds.get(String(_live[unit]), {})
			if not kind.is_empty():
				kind["live"] = maxi(int(kind["live"]) - 1, 0)
			_parked.erase(unit)
			_live.erase(unit)
	for key in _kinds:
		var idle: Array = _kinds[key]["idle"]
		for i in range(idle.size() - 1, -1, -1):
			if not is_instance_valid(idle[i]):
				idle.remove_at(i)
	for unit in _parked.keys():
		if not is_instance_valid(unit):
			_parked.erase(unit)


## Tạo một unit mới từ scene mẫu và đăng ký loại của nó.
func _create() -> Unit:
	var unit := UNIT_SCENE.instantiate() as Unit
	unit.name = "PooledUnit"   # tên để đọc trong Remote Inspector (Godot tự thêm hậu tố)
	_created += 1
	add_child(unit)
	return unit


## Bỏ một unit khỏi pool (xoá hẳn node).
func _remove(unit: Unit) -> void:
	_parked.erase(unit)
	if is_instance_valid(unit):
		unit.queue_free()


## Lấy một unit rảnh bất kỳ loại nào; null nếu pool trống.
func _take_idle_of_any_kind() -> Unit:
	for key in _kinds:
		var idle: Array = _kinds[key]["idle"]
		if not idle.is_empty():
			return idle.pop_back()
	return null


## Tổng số unit đang nằm rảnh trong pool.
func _pooled_count() -> int:
	var n := 0
	for key in _kinds:
		n += (_kinds[key]["idle"] as Array).size()
	return n


## Khoá phân loại theo đường dẫn resource của stats.
func _key_for(stats: UnitStats) -> String:
	if stats.resource_path != "":
		return stats.resource_path
	return "instance:%d" % stats.get_instance_id()


## Lấy (hoặc tạo mới) dữ liệu loại của một stats.
func _get_kind(stats: UnitStats) -> Dictionary:
	var key := _key_for(stats)
	if _kinds.has(key):
		return _kinds[key]
	var kind := {
		"key": key,
		"stats": stats,   # instance dau tien cua loai nay duoc dung cho MOI unit
		"idle": [],
		"live": 0,
	}
	_kinds[key] = kind
	return kind


## Lấy dữ liệu loại theo khoá; Dictionary rỗng với stats null nếu chưa có.
func _get_kind_by_key(key: String) -> Dictionary:
	if _kinds.has(key):
		return _kinds[key]
	push_warning("UnitPool: khong co loai '%s'." % key)
	return {"key": key, "stats": null, "idle": [], "live": 0}
