class_name UnitPlacement
extends Resource
## Một dòng trong bảng xếp unit đặt tay của UnitSpawner (`initial_placements`).
## Unit trên bàn là dữ liệu + mesh, không phải node, nên không kéo prefab vào scene được;
## thay vào đó khai danh sách UnitPlacement ngay trong Inspector của UnitSpawner.
## Vẫn đặt tay được từng con/từng ô mà không sinh node nào. UnitSpawner vẽ xem trước trong editor nên nhìn là biết đã xếp gì.
## Ví dụ: { stats: knight.tres, area: Arena, tile: (3, 7) }, { ..., tile: (-1, -1) } = ô trống đầu tiên.

enum Area {
	AUTO,   ## bench truoc, het cho thi arena (giong UnitSpawner.spawn_unit)
	BENCH,  ## chi bench
	ARENA,  ## chi arena
}

## Loại unit (data/units/*.tres). Để trống = UnitSpawner bỏ qua dòng này.
@export var stats: UnitStats

## Vùng muốn đặt.
@export var area: Area = Area.AUTO

## Ô muốn đặt (tính từ gốc lưới của vùng). Để (-1, -1) = lấy ô trống đầu tiên.
@export var tile := Vector2i(-1, -1)

## Lật ngược hình.
@export var flip := false

## Animation lúc bắt đầu ("" = theo `UnitSpawner.initial_anim`, mặc định "idle").
@export var anim := ""

## Cấp sao của unit lúc sinh ra (1..4). Mặc định 1.
@export_range(1, 4) var tier := 1
