class_name BattleGrid
extends RefCounted
## Lưới chung của một trận, gồm sân trái (player) và sân phải (enemy) nối tiếp.
## Toạ độ ô trong BattleUnitData/BattleNavigation luôn là toạ độ của lưới chung này
## (ô local của player (0..7, 0..13) -> ô trận (0..7, 0..13); ô local của enemy -> (8..15, 0..13)).
## Nhờ vậy BFS chỉ cần một lưới 16x14. Đổi local <-> battle qua `to_local()`/`from_local()`.
## Class này chỉ tính toán, không tạo node, không giữ UnitRec.

var size := Vector2i.ZERO
## Kích thước một sân (thường 8x14). Dùng để tách nửa trái / nửa phải.
var field_size := Vector2i.ZERO
var cell_size := Vector2(32.0, 32.0)
var origin := Vector2.ZERO


## Tạo lưới chung từ hai PlayArea. Sân phải phải nằm ngay bên phải sân trái.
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


## Dùng khi test hoặc khi không có scene: tạo lưới với kích thước cho trước.
static func make(p_origin: Vector2, p_cell: Vector2i,
		p_field_size: Vector2i, p_enemy_width: int = 8) -> BattleGrid:
	var out := BattleGrid.new()
	out.origin = p_origin
	out.cell_size = Vector2(p_cell)
	out.field_size = p_field_size
	out.size = Vector2i(p_field_size.x + p_enemy_width, p_field_size.y)
	return out


## Lưới có kích thước và cỡ ô hợp lệ không.
func is_valid() -> bool:
	return size.x > 0 and size.y > 0 and cell_size.x > 0.0 and cell_size.y > 0.0


## Ô có nằm trong lưới không.
func is_in_bounds(tile: Vector2i) -> bool:
	return tile.x >= 0 and tile.y >= 0 and tile.x < size.x and tile.y < size.y


## Tâm ô (world pixel). Dùng chung cho cả hai sân vì hai sân nối tiếp nhau.
func to_world(tile: Vector2i) -> Vector2:
	return origin + (Vector2(tile) + Vector2(0.5, 0.5)) * cell_size


## World pixel -> ô của lưới chung.
func to_tile(world_pos: Vector2) -> Vector2i:
	return Vector2i(
		floori((world_pos.x - origin.x) / cell_size.x),
		floori((world_pos.y - origin.y) / cell_size.y))


## Ô local của một sân -> ô của lưới chung.
func from_local(team: UnitStats.Team, local_tile: Vector2i) -> Vector2i:
	if team == UnitStats.Team.ENEMY:
		return local_tile + Vector2i(field_size.x, 0)
	return local_tile


## Ô của lưới chung -> ô local của một sân (có thể ra ngoài sân nếu unit đã đi sang).
func to_local(team: UnitStats.Team, tile: Vector2i) -> Vector2i:
	if team == UnitStats.Team.ENEMY:
		return tile - Vector2i(field_size.x, 0)
	return tile


## Ô này có nằm trong nửa sân của phe đó không.
func is_team_tile(team: UnitStats.Team, tile: Vector2i) -> bool:
	if not is_in_bounds(tile):
		return false
	if team == UnitStats.Team.ENEMY:
		return tile.x >= field_size.x
	return tile.x < field_size.x


## Phe sở hữu nửa sân chứa ô (dùng cho debug/log).
func team_of_tile(tile: Vector2i) -> UnitStats.Team:
	return UnitStats.Team.ENEMY if tile.x >= field_size.x else UnitStats.Team.PLAYER
