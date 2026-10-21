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
##   - `add_unit()` tra lai dung so ban theo `tier` (3^(tier-1): tier 2 = 3 ban,
##     tier 4 = 27 ban), dong thoi
##     duplicate + ha tier ve 1 giong bai giang ep9: con tra ve shop khong mang
##     tier cu (vd ban con tier 2 thi shop phai nhan lai 3 ban tier 1).
##   - Co `count_of()` / `size()` de test va de HUD hien thi sau nay.
##   - `pool_count` mac dinh 30/loai: du 27 ban de ghep 1 unit tier 4,
##     con 3 ban le. Xem cong thuc 3^(tier-1) trong data/units/unit_stats.gd.
##
## Dung:
##   shop_pool.generate()                       # dau van / khi mo shop
##   var stats := shop_pool.take_random(rarity) # rut 1 con
##   shop_pool.add_unit(stats)                  # tra lai

## Cac loai unit duoc phep ra trong shop. Dien trong Inspector (file .tres).
@export var available_units: Array[UnitStats] = []

## So ban cua MOT loai can de ghep tier 4: 3^(4-1) = 27.
## Giu hang so nay o day de sau nay doi MAX_TIER / pool_count thi biet moc can chinh.
const COPIES_FOR_TIER4 := 27

## Be thuc te luc chay (khong luu vao file): moi phan tu = 1 ban copy.
var _units: Array[UnitStats] = []


## Dung lai be tu `available_units`. Goi 1 lan khi shop khoi dong.
## LUU Y: pool_count < 27 thi mot loai khong the ghep ra tier 4.
func generate() -> void:
	_units.clear()
	for stats: UnitStats in available_units:
		if stats == null:
			continue
		Trait.ensure_default_traits(stats)
		if stats.pool_count < COPIES_FOR_TIER4:
			push_warning(
				"ShopPool: %s chi co %d ban, can >= %d de ghep tier 4."
				% [stats.name, stats.pool_count, COPIES_FOR_TIER4])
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
## Duplicate + dat tier = 1 giong ep9: ban tier 2 tra 3 ban tier 1, khong de
## resource goc (dang duoc cac record khac dung) bi doi tier.
func add_unit(stats: UnitStats) -> void:
	if stats == null:
		return
	var copies := maxi(stats.get_combined_unit_count(), 1)
	var copy := stats.duplicate() as UnitStats
	if copy == null:
		return
	copy.tier = 1
	for _i in copies:
		_units.append(copy)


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
