class_name BattleRoster
extends RefCounted
## Gom du lieu unit de dua vao tran, KHONG tao node.
##
## Uu tien unit dang o Arena. Neu Arena trong thi lay unit o Bench de test.
## Ca hai deu trong -> chi in debug (chua lam popup thong bao).


## Tra ve danh sach BattleUnitData. Rong = khong co unit nao.
static func build(arena: PlayArea, bench: PlayArea,
		team: UnitStats.Team = UnitStats.Team.PLAYER) -> Array[BattleUnitData]:
	var out: Array[BattleUnitData] = []
	var source := _records_of(arena)
	if source.is_empty():
		source = _records_of(bench)
		if not source.is_empty():
			print("BattleRoster: arena trong, lay unit tu bench.")
	if source.is_empty():
		print("BattleRoster: khong co unit nao trong arena/bench.")
		return out

	for rec: UnitRec in source:
		if rec == null or rec.stats == null:
			continue
		var data := BattleUnitData.new(rec.stats, team)
		data.pos = rec.pos
		data.anim = rec.anim
		data.flip = rec.flip
		data.phase = rec.phase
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
