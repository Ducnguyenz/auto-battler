class_name UnitPoolEntry
extends Resource
## 1 dong trong danh sach `prewarm` cua UnitPool: loai unit + so luong tao san.
## Xem components/unit_pool.gd.

## Loai unit (file .tres trong data/units/).
@export var stats: UnitStats
## So unit tao san loai nay luc dau tran.
@export_range(0, 64) var count := 1
