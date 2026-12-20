class_name ShopPool
extends Resource
## Bể tướng của shop — mỗi loại unit được nhân bản `pool_count` lần, shop rút theo độ hiếm,
## mua thì mất một bản, bán unit thì trả lại một bản.
## (Đặt tên ShopPool để tránh trùng với components/unit_pool.gd — pool thực thể cho giai đoạn trận đấu.)
## Trống độ hiếm -> lấy đại một con bất kỳ thay vì trả null;
## `add_unit()` trả đúng số bản theo tier (3^(tier-1)) và hạ tier về 1.
## `pool_count` mặc định 30/loại: đủ 27 bản ghép một unit tier 4, còn 3 bản lẻ.

## Các loại unit được phép ra trong shop. Điền trong Inspector (file .tres).
@export var available_units: Array[UnitStats] = []

## Số bản của một loại cần để ghép tier 4: 3^(4-1) = 27.
## Giữ hằng này ở đây để sau này đổi MAX_TIER/pool_count thì biết mốc cần chỉnh.
const COPIES_FOR_TIER4 := 27

## Bể thực tế lúc chạy (không lưu vào file): mỗi phần tử là một bản copy.
var _units: Array[UnitStats] = []


## Dựng lại bể từ `available_units`. Gọi một lần khi shop khởi động.
## Lưu ý: pool_count < 27 thì một loại không thể ghép ra tier 4.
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


## Tổng số bản đang có trong bể.
func size() -> int:
	return _units.size()


## Số bản còn lại của độ hiếm đã cho.
func count_of(rarity: UnitStats.Rarity) -> int:
	var n := 0
	for stats: UnitStats in _units:
		if stats.rarity == rarity:
			n += 1
	return n


## Rút ngẫu nhiên một con của độ hiếm `rarity`. Hết loại đó -> lấy đại con khác.
## Trả null chỉ khi bể rỗng hoàn toàn.
func take_random(rarity: UnitStats.Rarity) -> UnitStats:
	var picked := _take(func(stats: UnitStats) -> bool: return stats.rarity == rarity)
	if picked == null:
		picked = _take(func(_stats: UnitStats) -> bool: return true)
	return picked


## Rút ngẫu nhiên bất kỳ (dùng khi cần một con mà không quan tâm độ hiếm).
func take_any() -> UnitStats:
	return _take(func(_stats: UnitStats) -> bool: return true)


## Trả một con về bể — trả đúng số bản theo `tier` (unit gộp 3 bản).
## Duplicate + đặt tier = 1: bản tier 2 trả 3 bản tier 1, không để resource gốc bị đổi tier.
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


## Rút bản đầu tiên thoả điều kiện của `match_fn`; null nếu không có.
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
