class_name UnitPlacement
extends Resource
## 1 dong trong bang xep unit dat tay cua UnitSpawner (`initial_placements`).
##
## VI SAO CAN: unit tren ban la DU LIEU (components/unit_rec.gd) + mesh, KHONG
## phai node — nen khong the "keo 1 prefab Unit vao scene" nhu bai giang goc
## (o do Unit la Area2D @tool, dat tay trong editor). Thay vao do: khai 1 danh
## sach UnitPlacement ngay trong Inspector cua UnitSpawner. Van dat tay duoc tung
## con / tung o, ma khong sinh node nao -> giu nguyen hieu nang.
##
## UnitSpawner se ve XEM TRUOC trong editor (khung luoi + dau tung con) nen nhin
## la biet minh vua xep gi, khong phai chay game moi thay.
##
## Vi du trong Inspector cua UnitSpawner:
##   initial_placements = [
##     { stats: knight.tres,  area: Arena, tile: (3, 7) },
##     { stats: archers.tres, area: Arena, tile: (4, 7), flip: true },
##     { stats: archers.tres, area: Bench, tile: (-1, -1) },   # o trong dau tien
##   ]

enum Area {
	AUTO,   ## bench truoc, het cho thi arena (giong UnitSpawner.spawn_unit)
	BENCH,  ## chi bench
	ARENA,  ## chi arena
}

## Loai unit (data/units/*.tres). Bo trong = UnitSpawner bo qua dong nay.
@export var stats: UnitStats

## Vung muon dat.
@export var area: Area = Area.AUTO

## O muon dat (tinh tu goc luoi cua vung). De (-1, -1) = lay o trong dau tien.
@export var tile := Vector2i(-1, -1)

## Lat nguoc hinh.
@export var flip := false

## Animation luc bat dau ("" = theo UnitSpawner.initial_anim, mac dinh "idle").
@export var anim := ""

## Tier cua unit luc sinh ra (1..4). Mac dinh = 1.
@export_range(1, 4) var tier := 1
