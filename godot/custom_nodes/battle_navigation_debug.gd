class_name BattleNavigationDebug
extends Node2D
## Debug BFS / slot / occupancy cua tran (tuong tu UnitNavigationDebug cua ep4 goc).
##
## BattleHandler luon tao node nay o trang thai an; bam B de bat/tat. Node
## khong tao node con cho tung unit nen khong anh huong mo hinh data-only.
##
## Co the bat san luc moi vao game bang AUTOBATTLER_NAV_DEBUG=1.
##
## Ve tren cung he toa do world cua BattleHandler:
##   - luoi chung 16x14
##   - o dang bi chan (solid) mau do mo
##   - o cua TAT CA unit (ke ca cung phe): player xanh, enemy cam
##   - path hien tai cua tung unit
##   - mau o unit theo state ep5: STUCK do dam, AUTO_ATTACK vang

const GRID_COLOR := Color(1, 1, 1, 0.08)
const SOLID_COLOR := Color(1, 0.2, 0.2, 0.18)
const PLAYER_BLOCK := Color(0.2, 0.8, 1.0, 0.22)
const ENEMY_BLOCK := Color(1.0, 0.55, 0.2, 0.22)
const STUCK_BLOCK := Color(1.0, 0.15, 0.15, 0.4)
const ATTACK_BLOCK := Color(1.0, 0.95, 0.2, 0.35)
const PLAYER_PATH := Color(0.4, 0.9, 1.0, 0.9)
const ENEMY_PATH := Color(1.0, 0.45, 0.35, 0.9)

var handler: BattleHandler


func _ready() -> void:
	z_index = -380
	visible = false
	set_process(false)


func toggle() -> void:
	set_debug_visible(not visible)


func set_debug_visible(value: bool) -> void:
	visible = value
	set_process(value)
	if value:
		queue_redraw()


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if handler == null:
		return
	var grid := handler.get_battle_grid()
	if grid == null or not grid.is_valid():
		return

	var offset := grid.origin - global_position
	var cell := grid.cell_size
	var size := grid.size

	for x in range(size.x + 1):
		var px := offset.x + float(x) * cell.x
		draw_line(Vector2(px, offset.y),
			Vector2(px, offset.y + float(size.y) * cell.y), GRID_COLOR, 1.0)
	for y in range(size.y + 1):
		var py := offset.y + float(y) * cell.y
		draw_line(Vector2(offset.x, py),
			Vector2(offset.x + float(size.x) * cell.x, py), GRID_COLOR, 1.0)

	if handler.battle_nav != null:
		for y in size.y:
			for x in size.x:
				var tile := Vector2i(x, y)
				if not handler.battle_nav.is_solid(tile):
					continue
				draw_rect(Rect2(offset + Vector2(tile) * cell, cell),
					SOLID_COLOR, true)

	if handler.battle_sim == null:
		return
	# Hien TAT CA unit dang dung, ke ca cung phe. BFS coi moi unit khac la
	# vat can, nhung trang thai astar cua lan tim duong cuoi co the da bo o
	# cua unit dang tim / target; lop nay giup nhin ro vat can that.
	for data: BattleUnitData in handler.battle_sim.units:
		if data == null:
			continue
		var block_color := ENEMY_BLOCK if data.team == UnitStats.Team.ENEMY else PLAYER_BLOCK
		if data.state == BattleUnitData.State.STUCK:
			block_color = STUCK_BLOCK
		elif data.state == BattleUnitData.State.AUTO_ATTACK:
			block_color = ATTACK_BLOCK
		var block_rect := Rect2(offset + Vector2(data.tile) * cell, cell)
		draw_rect(block_rect, block_color, true)
		draw_rect(block_rect, block_color.lightened(0.35), false, 1.0)

	for data: BattleUnitData in handler.battle_sim.units:
		if data == null or data.path.size() <= 1:
			continue
		var points := PackedVector2Array()
		for tile: Vector2i in data.path:
			points.append(offset + (Vector2(tile) + Vector2(0.5, 0.5)) * cell)
		var color := ENEMY_PATH if data.team == UnitStats.Team.ENEMY else PLAYER_PATH
		draw_polyline(points, color, 1.5, true)
