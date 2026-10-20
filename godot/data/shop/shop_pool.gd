class_name ShopPool
extends Resource
## BE TUONG CUA SHOP — moi loai unit duoc nhan ban `pool_count` lan, shop rut ra
## theo do hiem, mua thi mat 1 ban, ban unit thi tra lai 1 ban.
##
## Vi sao doi ten: bai giang goi la `UnitPool`, nhung du an nay da co
## components/unit_pool.gd (class_name UnitPool) = pool THUC THE cho giai doan
## tran dau -> dat ten ShopPool de khong trung.
##
## Khac bai giang:
##   - Rong do hiem -> tu lay dai 1 con bat ky (bai giang tra null -> the trong).
##   - `add_unit()` tra lai dung so ban theo `tier` (unit gop 3 = 3 ban), khong
##     duplicate resource nhu ban goc.
##   - Co `count_of()` / `size()` de test va de HUD hien thi sau nay.
##
## Dung:
##   shop_pool.generate()                       # dau van / khi mo shop
##   var stats := shop_pool.take_random(rarity) # rut 1 con
##   shop_pool.add_unit(stats)                  # tra lai

## Cac loai unit duoc phep ra trong shop. Dien trong Inspector (file .tres).
@export var available_units: Array[UnitStats] = []

## Be thuc te luc chay (khong luu vao file): moi phan tu = 1 ban copy.
var _units: Array[UnitStats] = []


## Dung lai be tu `available_units`. Goi 1 lan khi shop khoi dong.
func generate() -> void:
	_units.clear()
	for stats: UnitStats in available_units:
		if stats == null:
			continue
		for _i in maxi(stats.pool_count, 1):
			_units.append(stats)


func size() -> int:
	return _units.size()


func count_of(rarity: UnitStats.Rarity) -> int:
	var n := 0
	for stats: UnitStats in _units:
		if stats.rarity == rarity:
			n += 1
	return n


## Rut ngau nhien 1 con cua do hiem `rarity`. Het loai do -> lay dai con khac
## (du an moi co vai loai unit, de trong shop se xau hon la lech ti le).
## Tra ve null chi khi be rong hoan toan.
func take_random(rarity: UnitStats.Rarity) -> UnitStats:
	var picked := _take(func(stats: UnitStats) -> bool: return stats.rarity == rarity)
	if picked == null:
		picked = _take(func(_stats: UnitStats) -> bool: return true)
	return picked


## Rut ngau nhien bat ky (dung khi can 1 con ma khong quan tam do hiem).
func take_any() -> UnitStats:
	return _take(func(_stats: UnitStats) -> bool: return true)


## Tra 1 con ve be — tra dung so ban theo `tier` (unit gop 3 ban).
func add_unit(stats: UnitStats) -> void:
	if stats == null:
		return
	for _i in maxi(stats.get_combined_unit_count(), 1):
		_units.append(stats)


func _take(match_fn: Callable) -> UnitStats:
	var found: Array[int] = []
	for i in _units.size():
		if match_fn.call(_units[i]):
			found.append(i)
	if found.is_empty():
		return null
	var index: int = found.pick_random()
	var stats: UnitStats = _units[index]
	_units.remove_at(index)
	return stats
