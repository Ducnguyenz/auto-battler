class_name BattleRoster
extends RefCounted
## Gom dữ liệu unit từ arena để đưa vào trận, không tạo node.
## Bench là vùng riêng, không tự động fallback: trước khi build, BattleHandler có thể
## kéo unit từ bench vào arena nếu arena chưa đầy giới hạn level.


## Trả về danh sách BattleUnitData. Rỗng = arena không có unit nào.
static func build(arena: PlayArea,
		team: UnitStats.Team = UnitStats.Team.PLAYER) -> Array[BattleUnitData]:
	var out: Array[BattleUnitData] = []
	var source := _records_of(arena)
	if source.is_empty():
		print("BattleRoster: arena trong, khong co unit nao de vao tran.")
		return out

	for rec: UnitRec in source:
		if rec == null or rec.stats == null:
			continue
		var data := BattleUnitData.new(rec.stats, team)
		data.id = rec.id
		data.source_rec = rec
		data.pos = rec.pos
		data.anim = rec.anim
		data.flip = rec.flip
		data.phase = rec.phase
		# HP/mana KHÔNG copy từ bench mà reset theo stats khi vào trận.
		# Nhờ vậy unit vừa lên tier cũng có HP đúng tier mới, và mỗi trận bắt đầu với HP đầy.
		data.stamina = rec.stamina
		data.stamina_max = rec.stamina_max
		# Trang bị: copy tham chiếu ItemInstance (item + uid). Modifier sẽ được
		# BattleHandler thêm vào data.modifiers khi bắt đầu trận.
		data.items.assign(rec.get_items())
		out.append(data)
	return out


## Số unit có thể vào trận (chỉ arena).
static func count(arena: PlayArea) -> int:
	return _records_of(arena).size()


## Dữ liệu enemy đặt theo các ô cố định (thường là 5 zombie test).
## `tiles` là toạ độ local của `area` (sân phải), không phải toạ độ sân trái.
static func build_enemy(stats: UnitStats, area: PlayArea,
		tiles: Array[Vector2i], team: UnitStats.Team = UnitStats.Team.ENEMY) -> Array[BattleUnitData]:
	var out: Array[BattleUnitData] = []
	if stats == null or area == null:
		return out
	for tile: Vector2i in tiles:
		if not area.is_tile_in_bounds(tile):
			continue
		var data := BattleUnitData.new(stats, team)
		data.id = 100000 + out.size()
		data.pos = area.get_global_from_tile(tile)
		data.anim = "idle"
		# Enemy ở sân phải quay sang trái để đối diện với player.
		data.flip = team == UnitStats.Team.ENEMY
		out.append(data)
	return out


## Dữ liệu đội hình enemy gồm nhiều loại unit và trang bị riêng biệt.
## `loadout`: Array[Dictionary], mỗi phần tử có:
##   - "unit": UnitStats hoặc String path (ví dụ "res://data/units/bear.tres")
##   - "tile": Vector2i (toạ độ local của enemy_area)
##   - "items": Array[Item] hoặc Array[String] path (ví dụ ["res://data/items/fire_shield.tres"])
##   - "tier": int (tuỳ chọn, mặc định 1)
static func build_enemy_team(area: PlayArea, loadout: Array[Dictionary],
		team: UnitStats.Team = UnitStats.Team.ENEMY) -> Array[BattleUnitData]:
	var out: Array[BattleUnitData] = []
	if area == null:
		return out
	for i in loadout.size():
		var cfg: Dictionary = loadout[i]
		var stats: UnitStats = null
		if cfg.has("unit"):
			var u_val = cfg["unit"]
			if u_val is UnitStats:
				stats = u_val as UnitStats
			elif u_val is String and ResourceLoader.exists(u_val):
				stats = load(u_val) as UnitStats
		if stats == null:
			continue
		var tile: Vector2i = cfg.get("tile", Vector2i.ZERO)
		if not area.is_tile_in_bounds(tile):
			continue
		var data := BattleUnitData.new(stats, team)
		data.id = 100000 + out.size()
		data.pos = area.get_global_from_tile(tile)
		data.anim = "idle"
		data.flip = team == UnitStats.Team.ENEMY
		
		# Gán trang bị cho unit enemy
		if cfg.has("items"):
			var items_list: Array = cfg["items"]
			for it_val in items_list:
				var item_res: Item = null
				if it_val is Item:
					item_res = it_val as Item
				elif it_val is String and ResourceLoader.exists(it_val):
					item_res = load(it_val) as Item
				if item_res != null:
					data.items.append(ItemInstance.new(item_res))
		out.append(data)
	return out


## Danh sách UnitRec đang đứng trong vùng (rỗng nếu vùng/lưới trống).
static func _records_of(area: PlayArea) -> Array[UnitRec]:
	var out: Array[UnitRec] = []
	if area == null or area.grid == null:
		return out
	for rec: UnitRec in area.grid.get_all_units():
		if rec != null and rec.stats != null:
			out.append(rec)
	return out
