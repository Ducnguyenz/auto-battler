class_name BattleRoster
extends RefCounted
## Gom du lieu unit tu ARENA de dua vao tran, KHONG tao node.
##
## Bench la vung rieng, khong tu dong fallback. Truoc khi build, BattleHandler
## co the keo unit tu bench vao arena neu arena chua day gioi han level; luc do
## chung da nam trong arena va duoc tinh nhu unit chien dau. Du lieu arena duoc
## copy ra BattleUnitData truoc khi arena bi tam go khoi luoi.


## Tra ve danh sach BattleUnitData. Rong = arena khong co unit nao.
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
		# Ep6: HP/mana KHONG copy tu bench ma reset theo stats khi vao tran
		# (giong stats.reset_health() / reset_mana() cua khoa hoc). Nho vay unit
		# vua len tier cung co HP dung tier moi, va moi tran bat dau voi HP day.
		data.stamina = rec.stamina
		data.stamina_max = rec.stamina_max
		# Trang bi: copy tham chieu ItemInstance (item + uid). Modifier se duoc
		# BattleHandler add vao data.modifiers khi bat dau tran.
		data.items.assign(rec.get_items())
		out.append(data)
	return out


## So unit co the vao tran (chi arena).
static func count(arena: PlayArea) -> int:
	return _records_of(arena).size()


## Du lieu enemy dat theo cac o co dinh (thuong la 5 zombie test cua ep3).
## `tiles` la toa do LOCAL cua `area` (san phai), khong phai toa do san trai.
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
		# Enemy o san phai quay sang trai de doi dien voi player.
		data.flip = team == UnitStats.Team.ENEMY
		out.append(data)
	return out


## Du lieu doi hinh enemy gom nhieu loai unit va trang bi rieng biet.
## `loadout`: Array[Dictionary], moi phan tu co:
##   - "unit": UnitStats hoac String path (vd "res://data/units/bear.tres")
##   - "tile": Vector2i (toa do LOCAL cua enemy_area)
##   - "items": Array[Item] hoac Array[String] path (vd ["res://data/items/fire_shield.tres"])
##   - "tier": int (tuy chon, mac dinh 1)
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
		
		# Gan trang bi cho unit enemy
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


static func _records_of(area: PlayArea) -> Array[UnitRec]:
	var out: Array[UnitRec] = []
	if area == null or area.grid == null:
		return out
	for rec: UnitRec in area.grid.get_all_units():
		if rec != null and rec.stats != null:
			out.append(rec)
	return out
