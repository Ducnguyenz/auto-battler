class_name UnitPool
extends Node2D
## Object pool cho Unit: DUNG LAI node da tao thay vi instantiate()/queue_free()
## moi lan mua/ban unit.
##
## Vi sao can: 1 unit = 1 cay node (Unit + Visuals + Skin + thanh HP/mana + 3
## component) cong 1 ShaderMaterial cho vien. Mua/ban lien tuc => tao va huy lien
## tuc => giat (spike) + sinh rac. Pool giu san cac node da tao, chi an/hien lai:
## mua/ban muot, bo nho co tran (max_idle_per_kind).
##
## "Cung 1 loai thi share chung" — pool gom unit theo LOAI (theo file UnitStats):
##   - UnitStats: pool giu instance cua loai do, moi unit trong loai duoc gan
##     lai CHINH instance ay (khong copy, khong lech du lieu giua cac unit).
##   - Texture skin: ResourceLoader tu cache theo duong dan -> moi unit lay ra
##     CUNG 1 instance texture, khong copy. Pool khong can cache lai.
##   - sub_resource trong unit.tscn (StyleBoxFlat cua 2 thanh, CapsuleShape2D):
##     Godot chia se san cho MOI instance cua cung 1 PackedScene.
##   - Shader cua vien: dung chung 1 Shader. Rieng ShaderMaterial thi KHONG dung
##     chung duoc, vi moi unit can `boost` (hover) va `phase` (nhap nhay lech nhip)
##     rieng — muon dung chung phai doi shader sang instance uniform (chua lam).
##
## Cach dung:
##   1. Dat node UnitPool trong scene (unit la con cua node nay; de transform 0).
##   2. UnitSpawner.pool = node nay -> spawn/despawn tu di qua pool.
##   3. Muon co san unit luc dau tran: dien `prewarm` trong Inspector.
##   4. Ban/gop unit -> UnitSpawner.despawn_unit(unit).
##
## Unit dang nam trong pool: an (visible = false), khong nhan chuot
## (input_pickable = false), khong chay _process (process_mode = DISABLED),
## khong o trong group "units"/"dragging" -> khong ai tuong tac nham.

signal unit_acquired(unit: Unit)
signal unit_released(unit: Unit)

const UNIT_SCENE := preload("res://scenes/unit/unit.tscn")

## Cac loai unit tao san luc dau tran (xem UnitPoolEntry).
@export var prewarm: Array[UnitPoolEntry] = []

@export_group("Gioi han")
## Giu toi da bao nhieu unit trong pool cho MOI loai. Vuot thi xoa bot unit cu.
@export_range(0, 64) var max_idle_per_kind := 8
## Het unit cung loai trong pool thi lay tam 1 unit loai khac roi gan lai stats
## (reconfig). Tat = luon instantiate them cho loai do.
@export var reuse_other_kinds := true

## key (duong dan .tres) -> { "key": String, "stats": UnitStats, "idle": Array, "live": int }
var _kinds := {}
## Unit dang dung ngoai pool -> key loai cua no.
var _live := {}
## Unit dang nam trong pool -> true (chan tra ve 2 lan).
var _parked := {}
## Thong ke: so lan instantiate() / so lan dung lai (soi qua info()/debug_text()).
var _created := 0
var _reused := 0


func _ready() -> void:
	for entry: UnitPoolEntry in prewarm:
		if entry != null:
			prewarm_units(entry.stats, entry.count)


## Tao san `count` unit loai `stats` de trong pool (chua hien).
func prewarm_units(stats: UnitStats, count: int) -> void:
	if stats == null or count <= 0:
		return
	var kind := _get_kind(stats)
	var idle: Array = kind["idle"]
	for i in count:
		var unit := _create()
		_park(unit)
		idle.append(unit)


## Lay 1 unit loai `stats` ra dung (unit da duoc don sach trang thai).
## Vi tri / lop ve (z_index) do NOI GOI quyet dinh — UnitSpawner dat qua
## PlayArea + glide_to. Tra ve null neu stats sai.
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

	# Cung loai -> dung dung instance stats cua loai do.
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


## Tra 1 unit ve pool (an + tat xu ly). Unit khong do pool tao ra (vd unit dat
## san trong scene) cung duoc nhan vao pool luon.
func release(unit: Unit) -> void:
	if unit == null or not is_instance_valid(unit) or _parked.has(unit):
		return
	_prune()

	if not _live.has(unit):
		# Unit ngoai pool (vd unit dat san trong scene): nhan nuoi theo loai trong
		# stats cua no. Tinh nhu vua duoc pool cap de so lieu "dang dung" khong lech.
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


## Thong tin pool de soi (Remote Inspector / log).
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


## Unit nay do pool quan ly (dang dung hoac dang trong pool)?
func owns(unit: Unit) -> bool:
	return _live.has(unit) or _parked.has(unit)


# ---------------------------------------------------------------- noi bo

## Dua unit ve trang thai nam trong pool.
func _park(unit: Unit) -> void:
	unit.visible = false
	unit.input_pickable = false
	unit.process_mode = Node.PROCESS_MODE_DISABLED
	unit.remove_from_group("units")
	unit.remove_from_group("dragging")
	if unit.get_parent() != self:
		# Unit dat san trong scene cung duoc don ve pool (giu nguyen toa do cuc bo).
		unit.reparent(self, false)
	_parked[unit] = true


## Bo cac tham chieu toi unit da bi xoa tu ben ngoai (ai do queue_free truc tiep):
## pool khong duoc giu node da chet, va so "dang dung" phai khop thuc te.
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


func _create() -> Unit:
	var unit := UNIT_SCENE.instantiate() as Unit
	unit.name = "PooledUnit"   # ten de doc trong Remote Inspector (Godot tu them hau to)
	_created += 1
	add_child(unit)
	return unit


func _remove(unit: Unit) -> void:
	_parked.erase(unit)
	if is_instance_valid(unit):
		unit.queue_free()


func _take_idle_of_any_kind() -> Unit:
	for key in _kinds:
		var idle: Array = _kinds[key]["idle"]
		if not idle.is_empty():
			return idle.pop_back()
	return null


func _pooled_count() -> int:
	var n := 0
	for key in _kinds:
		n += (_kinds[key]["idle"] as Array).size()
	return n


func _key_for(stats: UnitStats) -> String:
	if stats.resource_path != "":
		return stats.resource_path
	return "instance:%d" % stats.get_instance_id()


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


func _get_kind_by_key(key: String) -> Dictionary:
	if _kinds.has(key):
		return _kinds[key]
	push_warning("UnitPool: khong co loai '%s'." % key)
	return {"key": key, "stats": null, "idle": [], "live": 0}
