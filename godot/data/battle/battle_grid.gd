class_name BattleGrid
extends RefCounted
## Luoi CHUNG cua 1 tran, gom san trai (player) va san phai (enemy) noi tiep.
##
## Toa do o (tile) trong BattleUnitData / BattleNavigation luon la toa do cua
## luoi chung nay, KHONG phai toa do local cua tung PlayArea:
##   player local (0..7, 0..13) -> battle tile (0..7, 0..13)
##   enemy  local (0..7, 0..13) -> battle tile (8..15, 0..13)
##
## Nho vay BFS chi can 1 luoi 16x14, khong phai ghep 2 luoi rieng. Khi can tra ve
## API cua tung san thi doi local <-> battle qua to_local() / from_local().
##
## Class nay chi tinh toan, khong tao node, khong giu UnitRec.

var size := Vector2i.ZERO
## Kich thuoc 1 san (thuong 8x14). Dung de tach nua trai / nua phai.
var field_size := Vector2i.ZERO
var cell_size := Vector2(32.0, 32.0)
var origin := Vector2.ZERO


## Tao luoi chung tu 2 PlayArea. San phai phai nam ngay ben phai san trai.
static func from_areas(player: PlayArea, enemy: PlayArea = null) -> BattleGrid:
	var out := BattleGrid.new()
	if player == null or player.grid == null:
		return out
	var p_rect := player.get_area_rect()
	out.origin = p_rect.position
	out.cell_size = Vector2(player.tile_size)
	out.field_size = player.grid.size

	var enemy_width := 0
	var enemy_height := 0
	if enemy != null and enemy.grid != null:
		enemy_width = enemy.grid.size.x
		enemy_height = enemy.grid.size.y
		var expected := out.origin + Vector2(out.field_size.x, 0) * out.cell_size
		if not enemy.get_area_rect().position.is_equal_approx(expected):
			push_warning("BattleGrid: san phai khong noi tiep san trai, toa do co the lech.")
	out.size = Vector2i(
		out.field_size.x + enemy_width,
		maxi(out.field_size.y, enemy_height))
	return out


## Dung khi test hoac khi khong co scene: tao luoi voi kich thuoc cho truoc.
static func make(p_origin: Vector2, p_cell: Vector2i,
		p_field_size: Vector2i, p_enemy_width: int = 8) -> BattleGrid:
	var out := BattleGrid.new()
	out.origin = p_origin
	out.cell_size = Vector2(p_cell)
	out.field_size = p_field_size
	out.size = Vector2i(p_field_size.x + p_enemy_width, p_field_size.y)
	return out


func is_valid() -> bool:
	return size.x > 0 and size.y > 0 and cell_size.x > 0.0 and cell_size.y > 0.0


func is_in_bounds(tile: Vector2i) -> bool:
	return tile.x >= 0 and tile.y >= 0 and tile.x < size.x and tile.y < size.y


## Tam o (world pixel). Dung chung cho ca 2 san vi 2 san noi tiep nhau.
func to_world(tile: Vector2i) -> Vector2:
	return origin + (Vector2(tile) + Vector2(0.5, 0.5)) * cell_size


## World pixel -> o cua luoi chung.
func to_tile(world_pos: Vector2) -> Vector2i:
	return Vector2i(
		floori((world_pos.x - origin.x) / cell_size.x),
		floori((world_pos.y - origin.y) / cell_size.y))


## O local cua 1 san -> o cua luoi chung.
func from_local(team: UnitStats.Team, local_tile: Vector2i) -> Vector2i:
	if team == UnitStats.Team.ENEMY:
		return local_tile + Vector2i(field_size.x, 0)
	return local_tile


## O cua luoi chung -> o local cua 1 san (co the ra ngoai san neu unit da di sang).
func to_local(team: UnitStats.Team, tile: Vector2i) -> Vector2i:
	if team == UnitStats.Team.ENEMY:
		return tile - Vector2i(field_size.x, 0)
	return tile


## O nay co nam trong nua san cua phe do khong.
func is_team_tile(team: UnitStats.Team, tile: Vector2i) -> bool:
	if not is_in_bounds(tile):
		return false
	if team == UnitStats.Team.ENEMY:
		return tile.x >= field_size.x
	return tile.x < field_size.x


## Phe so huu nua san chua o (dung cho debug / log).
func team_of_tile(tile: Vector2i) -> UnitStats.Team:
	return UnitStats.Team.ENEMY if tile.x >= field_size.x else UnitStats.Team.PLAYER
