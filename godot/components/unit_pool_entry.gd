class_name UnitPoolEntry
extends Resource
## Một dòng trong danh sách `prewarm` của UnitPool: loại unit + số lượng tạo sẵn.
## Xem unit_pool.gd.

## Loại unit (file .tres trong data/units/).
@export var stats: UnitStats
## Số unit tạo sẵn loại này lúc đầu trận.
@export_range(0, 64) var count := 1
