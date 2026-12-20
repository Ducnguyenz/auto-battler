class_name BattleNavigationDebug
extends Node2D
## Debug BFS/slot/occupancy/phạm vi đòn kỹ năng (AoE/range) của trận.
## BattleHandler luôn tạo node này ở trạng thái ẩn; bấm B để bật/tắt. Không tạo node con cho từng unit nên không ảnh hưởng mô hình data-only.
## Vẽ trên cùng hệ toạ độ world của BattleHandler: lưới chung 16x14, ô bị chặn (solid) màu đỏ mờ,
## ô của mọi unit (player xanh, enemy cam, stuck đỏ, attack vàng).
## Chuột phải vào unit để khoá xem (inspect): đường đi của riêng unit đó (từng ô có số bước 1, 2, 3...), phạm vi đòn kỹ năng, tầm đánh cơ bản trên ô cờ, và thẻ thông số chi tiết (Stats, Items, Ability).
## Chuột phải lại hoặc chuột phải ra ngoài ô trống để bỏ chọn.

const FONT: Font = preload("res://assets/fonts/VT323-Regular.ttf")

## Màu sắc các ô hiển thị được thiết kế độc lập, không trùng lặp:
const GRID_COLOR := Color(1, 1, 1, 0.06)
const SOLID_COLOR := Color(0.20, 0.23, 0.30, 0.50)    # Xam da tram (chuong ngai vat)
const SOLID_BORDER := Color(0.35, 0.40, 0.50, 0.75)   # Vien xam da

# Phe và trạng thái unit trên ô cờ:
const PLAYER_BLOCK := Color(0.18, 0.68, 1.0, 0.25)    # Xanh lam nhat (Player)
const ENEMY_BLOCK := Color(1.0, 0.56, 0.12, 0.25)     # Cam ho phach (Enemy)
const STUCK_BLOCK := Color(0.46, 0.38, 0.34, 0.50)    # Nau tro (Bi ket/stuck)
const ATTACK_BLOCK := Color(1.0, 0.88, 0.20, 0.35)    # Vang sang (Dang danh)
const CAST_BLOCK := Color(0.75, 0.35, 0.90, 0.40)      # Tim phong lan (Dang dung chieu)

# Đường đi của phe:
const PLAYER_PATH := Color(0.25, 0.80, 1.0, 0.90)     # Xanh lam
const ENEMY_PATH := Color(1.0, 0.55, 0.20, 0.90)      # Cam

# Mục tiêu bị focus (độc quyền màu đỏ tươi - không trùng màu với bất kỳ ô nào khác):
const TARGET_COLOR := Color(1.0, 0.18, 0.18, 0.95)    # Do tuoi
const TARGET_FILL := Color(1.0, 0.15, 0.15, 0.32)     # Nen do trong suot

# 5 kiểu kỹ năng với 5 màu riêng biệt:
const AOE_COLOR := Color(0.96, 0.20, 0.58)             # Magenta / Hong sen (No vung)
const CLEAVE_COLOR := Color(0.70, 0.92, 0.15)          # Lime / Xanh non chuoi (Chem lan)
const PIERCE_COLOR := Color(0.08, 0.85, 1.0)           # Laser Cyan / Xanh lo (Ban xuyen)
const SPREAD_COLOR := Color(0.05, 0.90, 0.45)          # Mint Emerald / Xanh ngoc (Ban tia)
const ORB_COLOR := Color(0.68, 0.32, 1.0)              # Royal Purple / Tim dam (Cau bay)

var handler: BattleHandler
var selected_unit: BattleUnitData = null
var debug_hover_target: BattleUnitData = null


## Mặc định ẩn, nằm ở lớp vẽ trên cùng để debug không bị che.
func _ready() -> void:
	z_index = 25
	visible = false
	set_process(false)


## Lật trạng thái hiện/ẩn của overlay debug.
func toggle() -> void:
	set_debug_visible(not visible)


## Đặt hiện/ẩn overlay và bật/tắt xử lý mỗi frame.
func set_debug_visible(value: bool) -> void:
	visible = value
	set_process(value)
	if not value:
		selected_unit = null
	if value:
		queue_redraw()


## Đang hiện thì vẽ lại mỗi frame.
func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


## B trong lúc hiện để tắt; chuột phải lên unit để khoá xem, chuột phải ra ngoài để bỏ chọn.
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if not (event is InputEventMouseButton):
		return
	var mouse := event as InputEventMouseButton
	if not mouse.pressed:
		return

	var world_pos := mouse.position
	if is_inside_tree() and get_viewport() != null:
		world_pos = get_viewport().get_canvas_transform().affine_inverse() * mouse.position

	if mouse.button_index == MOUSE_BUTTON_RIGHT:
		var clicked := _find_unit_at_position(world_pos)
		if clicked != null:
			if selected_unit == clicked:
				selected_unit = null
			else:
				selected_unit = clicked
			get_viewport().set_input_as_handled()
			queue_redraw()
		elif selected_unit != null:
			selected_unit = null
			get_viewport().set_input_as_handled()
			queue_redraw()
	elif mouse.button_index == MOUSE_BUTTON_LEFT:
		if selected_unit != null:
			var clicked := _find_unit_at_position(world_pos)
			if clicked == null:
				selected_unit = null
				queue_redraw()


## Tìm unit trong trận nằm dưới một điểm thế giới; null nếu không có.
func _find_unit_at_position(world_pos: Vector2) -> BattleUnitData:
	if handler == null:
		return null
	var active_units := _get_active_units()
	if active_units.is_empty():
		return null

	var grid := handler.get_battle_grid()
	if grid != null and grid.is_valid():
		var clicked_tile := grid.to_tile(world_pos)
		if grid.is_in_bounds(clicked_tile):
			for data: BattleUnitData in active_units:
				if data != null and not data.is_dead():
					if data.tile == clicked_tile or (data.moving and data.move_tile == clicked_tile):
						return data

	# Kiểm tra click vào phần thân/đầu sprite của unit (nằm phía trên ô chân tầm 18..24px)
	var best_unit: BattleUnitData = null
	var best_dist := 18.0
	for data: BattleUnitData in active_units:
		if data == null or data.is_dead():
			continue
		var sprite_center := data.pos + Vector2(0, -18)
		var dist := world_pos.distance_to(sprite_center)
		if dist < best_dist:
			best_dist = dist
			best_unit = data

	return best_unit


## Vẽ lưới, ô bị chặn, vị trí unit và (nếu đang inspect) đường đi/phạm vi kỹ năng/thẻ thông số.
func _draw() -> void:
	if handler == null:
		return
	var grid := handler.get_battle_grid()
	if grid == null or not grid.is_valid():
		return

	var offset := grid.origin - global_position
	var cell := grid.cell_size
	var size := grid.size

	# 1) Lưới 16x14
	for x in range(size.x + 1):
		var px := offset.x + float(x) * cell.x
		draw_line(Vector2(px, offset.y),
			Vector2(px, offset.y + float(size.y) * cell.y), GRID_COLOR, 1.0)
	for y in range(size.y + 1):
		var py := offset.y + float(y) * cell.y
		draw_line(Vector2(offset.x, py),
			Vector2(offset.x + float(size.x) * cell.x, py), GRID_COLOR, 1.0)

	# 2) Ô bị chặn (solid) - màu xám đá trầm
	if handler.battle_nav != null:
		for y in size.y:
			for x in size.x:
				var tile := Vector2i(x, y)
				if not handler.battle_nav.is_solid(tile):
					continue
				var s_rect := Rect2(offset + Vector2(tile) * cell, cell)
				draw_rect(s_rect, SOLID_COLOR, true)
				draw_rect(s_rect, SOLID_BORDER, false, 1.0)

	var active_units := _get_active_units()
	if active_units.is_empty():
		return

	# Xác định unit đang được inspect (chuột phải hoặc debug_hover_target cho test)
	var inspected: BattleUnitData = selected_unit
	if inspected != null and inspected.is_dead():
		selected_unit = null
		inspected = null
	if inspected == null:
		inspected = debug_hover_target
		if inspected != null and inspected.is_dead():
			inspected = null

	var hovered_unit := _find_unit_at_position(get_global_mouse_position())

	# 3) Ô đang đứng của từng unit + mũi tên hướng mặt trên ô cờ
	for data: BattleUnitData in active_units:
		if data == null or data.is_dead():
			continue
		var block_color := ENEMY_BLOCK if data.team == UnitStats.Team.ENEMY else PLAYER_BLOCK
		if data.state == BattleUnitData.State.STUCK:
			block_color = STUCK_BLOCK
		elif data.state == BattleUnitData.State.AUTO_ATTACK:
			block_color = ATTACK_BLOCK
		elif data.state == BattleUnitData.State.CAST:
			block_color = CAST_BLOCK
		var block_rect := Rect2(offset + Vector2(data.tile) * cell, cell)
		draw_rect(block_rect, block_color, true)
		draw_rect(block_rect, block_color.lightened(0.35), false, 1.0)
		_draw_unit_facing(data, block_rect)

		# Highlight ô cờ của unit được inspect hoặc đang hover
		if data == inspected:
			draw_rect(block_rect, Color(1.0, 0.88, 0.25, 0.95), false, 2.0)
		elif data == hovered_unit and inspected == null:
			draw_rect(block_rect, Color(1.0, 1.0, 1.0, 0.50), false, 1.0)

	# 4) Chỉ hiện di chuyển & chiêu thức cho unit được chuột phải chọn (INSPECTED):
	if inspected != null and not inspected.is_dead():
		# Di chuyển (Path) của riêng unit này với số bước [1], [2], [3]...
		if inspected.path.size() > 1:
			_draw_path_tiles(inspected, offset, cell, true)

		# Đường nối mục tiêu (Target Line) và khung ngắm trên ô kề địch đang bị focus
		if inspected.target != null and not inspected.target.is_dead():
			_draw_target_focus(inspected, offset, cell)

		# Tầm đánh cơ bản trên ô cờ
		_draw_attack_range_tiles(inspected, offset, cell, size)

		# Phạm vi đòn chiêu thức trên ô cờ
		if inspected.stats != null and inspected.stats.ability != null:
			_draw_ability_grid(inspected, offset, cell, size, active_units, true)

		# Card thông số chi tiết (cố định góc phải trên)
		var mouse_pos := get_local_mouse_position()
		var card_pos := _calc_card_position(inspected, offset, cell, size, mouse_pos)
		_draw_unit_hover_info(inspected, card_pos)
	else:
		# Ghi chú hướng dẫn thao tác ở mép dưới
		var hint_pos := offset + Vector2(4.0, float(size.y) * cell.y + 12.0)
		_draw_debug_label(hint_pos, "[Nhấn chuột phải vào tướng để xem Đường đi & Kỹ năng | Nhấn B để bật/tắt debug]", Color(0.75, 0.85, 1.0, 0.75))


## Danh sách unit đang sống của cả hai phe trong trận.
func _get_active_units() -> Array[BattleUnitData]:
	var out: Array[BattleUnitData] = []
	if handler == null:
		return out
	if handler.battle_sim != null:
		for data: BattleUnitData in handler.battle_sim.units:
			if data != null:
				out.append(data)
	else:
		for data: BattleUnitData in handler.player_units:
			if data != null:
				out.append(data)
		for data: BattleUnitData in handler.enemy_units:
			if data != null:
				out.append(data)
	return out


## Ước lượng sát thương kỹ năng hiện tại của một unit để hiện debug.
func _calc_ability_damage(data: BattleUnitData) -> int:
	if data == null or data.stats == null or data.stats.ability == null:
		return 0
	var ability := data.stats.ability
	var tier := data.stats.tier
	var ad := float(data.stats.get_attack_damage())
	var ap := float(data.stats.ability_power)
	if data.modifiers != null:
		ad = data.modifiers.get_modified_value(ad, Modifier.Type.UNIT_AD)
		ap = data.modifiers.get_modified_value(ap, Modifier.Type.UNIT_AP)
	var base_dmg := 0.0
	if not ability.damage_per_tier.is_empty():
		var idx := clampi(tier - 1, 0, ability.damage_per_tier.size() - 1)
		base_dmg = float(ability.damage_per_tier[idx])
	else:
		base_dmg = ad * ability.damage_ratio
	return int(roundf(base_dmg + ap))


## Vẽ mũi tên hướng mặt của một unit trên ô của nó.
func _draw_unit_facing(data: BattleUnitData, block_rect: Rect2) -> void:
	var dir := Vector2.LEFT if data.flip else Vector2.RIGHT
	if data.target != null and not data.target.is_dead():
		var d := data.target.tile - data.tile
		if d != Vector2i.ZERO:
			dir = Vector2(signf(float(d.x)), signf(float(d.y))).normalized()
	elif data.moving:
		var d := data.move_tile - data.tile
		if d != Vector2i.ZERO:
			dir = Vector2(signf(float(d.x)), signf(float(d.y))).normalized()
	var center := block_rect.get_center()
	var tip := center + dir * (block_rect.size.x * 0.44)
	var perp := Vector2(-dir.y, dir.x)
	var p1 := tip - dir * 6.0 + perp * 4.0
	var p2 := tip - dir * 6.0 - perp * 4.0
	var col := Color(1.0, 1.0, 0.3, 0.95) if data.state == BattleUnitData.State.AUTO_ATTACK else Color(1.0, 1.0, 1.0, 0.8)
	draw_colored_polygon(PackedVector2Array([tip, p1, p2]), col)


## Vẽ khung ngắm mục tiêu đang bị unit này focus.
func _draw_target_focus(data: BattleUnitData, offset: Vector2, cell: Vector2) -> void:
	if data == null or data.target == null or data.target.is_dead():
		return
	var tgt := data.target
	var from_pos := data.pos - global_position
	var to_pos := tgt.pos - global_position
	var tgt_rect := Rect2(offset + Vector2(tgt.tile) * cell, cell)

	# 1. Ô màu đỏ (Red tile) cho Target - không cần ghi chú
	draw_rect(tgt_rect, TARGET_FILL, true)
	draw_rect(tgt_rect, TARGET_COLOR, false, 2.0)
	var corner_len := cell.x * 0.28
	var tl := tgt_rect.position
	var tr := tgt_rect.position + Vector2(tgt_rect.size.x, 0)
	var bl := tgt_rect.position + Vector2(0, tgt_rect.size.y)
	var br := tgt_rect.position + tgt_rect.size
	draw_line(tl, tl + Vector2(corner_len, 0), TARGET_COLOR, 2.5)
	draw_line(tl, tl + Vector2(0, corner_len), TARGET_COLOR, 2.5)
	draw_line(tr, tr - Vector2(corner_len, 0), TARGET_COLOR, 2.5)
	draw_line(tr, tr + Vector2(0, corner_len), TARGET_COLOR, 2.5)
	draw_line(bl, bl + Vector2(corner_len, 0), TARGET_COLOR, 2.5)
	draw_line(bl, bl - Vector2(0, corner_len), TARGET_COLOR, 2.5)
	draw_line(br, br - Vector2(corner_len, 0), TARGET_COLOR, 2.5)
	draw_line(br, br - Vector2(0, corner_len), TARGET_COLOR, 2.5)

	# 2. Đường nối từ unit đang inspect tới target với mũi tên chỉ hướng
	var diff := to_pos - from_pos
	if diff.length_squared() > 16.0:
		draw_line(from_pos, to_pos, Color(TARGET_COLOR.r, TARGET_COLOR.g, TARGET_COLOR.b, 0.85), 2.0, true)
		var dir := diff.normalized()
		var arrow_tip := to_pos - dir * (cell.x * 0.38)
		var perp := Vector2(-dir.y, dir.x)
		var p1 := arrow_tip - dir * 8.0 + perp * 5.0
		var p2 := arrow_tip - dir * 8.0 - perp * 5.0
		draw_colored_polygon(PackedVector2Array([arrow_tip, p1, p2]), TARGET_COLOR)


## Vẽ đường đi của unit đang inspect với số bước từng ô.
func _draw_path_tiles(data: BattleUnitData, offset: Vector2, cell: Vector2, is_hovered: bool) -> void:
	var color := ENEMY_PATH if data.team == UnitStats.Team.ENEMY else PLAYER_PATH
	var points := PackedVector2Array()
	if data.moving:
		points.append(data.pos - global_position)
	for step_idx in data.path.size():
		var t: Vector2i = data.path[step_idx]
		var t_center := offset + (Vector2(t) + Vector2(0.5, 0.5)) * cell
		if not data.moving or step_idx > 0:
			points.append(t_center)
		if step_idx > 0:
			var is_dest := (step_idx == data.path.size() - 1)
			var t_rect := Rect2(offset + Vector2(t) * cell, cell)
			if is_dest:
				# Ô đích đến: viền đậm cùng màu với phe, biểu tượng kim cương (không cần chữ)
				draw_rect(t_rect, Color(color.r, color.g, color.b, 0.32 if is_hovered else 0.15), true)
				draw_rect(t_rect, color, false, 2.0)
				var r := 4.0
				draw_colored_polygon(PackedVector2Array([
					t_center + Vector2(0, -r),
					t_center + Vector2(r, 0),
					t_center + Vector2(0, r),
					t_center + Vector2(-r, 0)
				]), color)
			else:
				# Các bước di chuyển: chấm tròn nhỏ, ô viền nhẹ (không cần chữ/số làm rối mắt)
				draw_rect(t_rect, Color(color.r, color.g, color.b, 0.16 if is_hovered else 0.08), true)
				draw_rect(t_rect, Color(color.r, color.g, color.b, 0.55 if is_hovered else 0.20), false, 1.0)
				draw_circle(t_center, 2.5, Color(color.r, color.g, color.b, 0.85))
	if points.size() > 1:
		draw_polyline(points, Color(color.r, color.g, color.b, 0.9 if is_hovered else 0.45), 1.5 if is_hovered else 1.0, true)


## Vẽ tầm đánh cơ bản trên ô cờ của unit đang inspect.
func _draw_attack_range_tiles(data: BattleUnitData, offset: Vector2, cell: Vector2, size: Vector2i) -> void:
	if data.stats == null or data.stats.attack_range <= 0:
		return
	var rng: int = data.stats.attack_range
	var u_tile: Vector2i = data.tile
	for dy in range(-rng, rng + 1):
		for dx in range(-rng, rng + 1):
			var t := u_tile + Vector2i(dx, dy)
			if t.x < 0 or t.x >= size.x or t.y < 0 or t.y >= size.y:
				continue
			var in_rng := false
			if handler != null and handler.battle_nav != null:
				in_rng = handler.battle_nav.in_attack_range(u_tile, t, rng)
			else:
				in_rng = (absi(dx) + absi(dy)) <= rng
			if in_rng:
				var t_rect := Rect2(offset + Vector2(t) * cell, cell)
				draw_rect(t_rect, Color(1.0, 1.0, 1.0, 0.12), true)
				draw_rect(t_rect, Color(1.0, 1.0, 1.0, 0.38), false, 1.0)


## Vẽ phạm vi kỹ năng (theo kiểu kỹ năng) trên ô cờ.
func _draw_ability_grid(data: BattleUnitData, offset: Vector2, cell: Vector2, size: Vector2i,
		active_units: Array[BattleUnitData], is_highlight: bool) -> void:
	var ability := data.stats.ability
	if ability == null:
		return
	var facing_left := data.flip

	match ability.style:
		BattleAbility.Style.AREA_BURST:
			var center_tile := data.tile
			if ability.burst_on_target and data.target != null and not data.target.is_dead():
				center_tile = data.target.tile
			var r_tiles := ability.burst_radius_tiles
			var r_int := int(ceil(r_tiles))
			for dy in range(-r_int, r_int + 1):
				for dx in range(-r_int, r_int + 1):
					var t := center_tile + Vector2i(dx, dy)
					if t.x < 0 or t.x >= size.x or t.y < 0 or t.y >= size.y:
						continue
					if Vector2(dx, dy).length() <= r_tiles + 0.35:
						var t_rect := Rect2(offset + Vector2(t) * cell, cell)
						draw_rect(t_rect, Color(AOE_COLOR.r, AOE_COLOR.g, AOE_COLOR.b, 0.28 if is_highlight else 0.08), true)
						draw_rect(t_rect, Color(AOE_COLOR.r, AOE_COLOR.g, AOE_COLOR.b, 0.90 if is_highlight else 0.30), false, 1.0)

		BattleAbility.Style.CLEAVE:
			var dir := Vector2i.LEFT if facing_left else Vector2i.RIGHT
			if data.target != null and not data.target.is_dead():
				var d := data.target.tile - data.tile
				if d != Vector2i.ZERO:
					dir = Vector2i(signi(d.x), signi(d.y))
			for s in range(1, ability.cleave_tiles + 1):
				var t := data.tile + dir * s
				if t.x < 0 or t.x >= size.x or t.y < 0 or t.y >= size.y:
					continue
				var t_rect := Rect2(offset + Vector2(t) * cell, cell)
				draw_rect(t_rect, Color(CLEAVE_COLOR.r, CLEAVE_COLOR.g, CLEAVE_COLOR.b, 0.32 if is_highlight else 0.10), true)
				draw_rect(t_rect, Color(CLEAVE_COLOR.r, CLEAVE_COLOR.g, CLEAVE_COLOR.b, 0.95 if is_highlight else 0.35), false, 1.2)

		BattleAbility.Style.PIERCING_ARROW:
			var target := data.target if (data.target != null and not data.target.is_dead()) else null
			var aim_v := Vector2.LEFT if facing_left else Vector2.RIGHT
			if target != null:
				var diff := target.pos - data.pos
				if diff.length_squared() > 0.01:
					aim_v = diff.normalized()
			var marked_tiles := {}
			var grid_orig := handler.get_battle_grid().origin if handler != null and handler.get_battle_grid() != null else (global_position + offset)
			for s in range(1, ability.range_tiles + 1):
				var sample_pt := data.pos + aim_v * (float(s) * cell.x)
				var rel_pt := sample_pt - grid_orig
				var t := Vector2i(int(floorf(rel_pt.x / cell.x)), int(floorf(rel_pt.y / cell.y)))
				if t.x >= 0 and t.x < size.x and t.y >= 0 and t.y < size.y:
					marked_tiles[t] = true
			for t: Vector2i in marked_tiles:
				var t_rect := Rect2(offset + Vector2(t) * cell, cell)
				draw_rect(t_rect, Color(PIERCE_COLOR.r, PIERCE_COLOR.g, PIERCE_COLOR.b, 0.30 if is_highlight else 0.08), true)
				draw_rect(t_rect, Color(PIERCE_COLOR.r, PIERCE_COLOR.g, PIERCE_COLOR.b, 0.90 if is_highlight else 0.30), false, 1.0)
			if is_highlight:
				var start_pt := data.pos - global_position
				draw_line(start_pt, start_pt + aim_v * (float(ability.range_tiles) * cell.x), Color(PIERCE_COLOR.r, PIERCE_COLOR.g, PIERCE_COLOR.b, 0.70), 1.5, true)

		BattleAbility.Style.SPREAD_SHOT:
			var target := data.target if (data.target != null and not data.target.is_dead()) else null
			var center_dir := Vector2.LEFT if facing_left else Vector2.RIGHT
			if target != null:
				var diff := target.pos - data.pos
				if diff.length_squared() > 0.01:
					center_dir = diff.normalized()
			var base_angle := center_dir.angle()
			var count := maxi(ability.projectile_count, 1)
			var spread_rad := deg_to_rad(ability.spread_angle)
			var half_spread := spread_rad * 0.5
			var marked_spread := {}
			var grid_orig := handler.get_battle_grid().origin if handler != null and handler.get_battle_grid() != null else (global_position + offset)
			for i in count:
				var angle := base_angle
				if count > 1:
					angle = base_angle - half_spread + (float(i) / float(count - 1)) * spread_rad
				var dir_i := Vector2.from_angle(angle)
				for s in range(1, ability.range_tiles + 1):
					var sample_pt := data.pos + dir_i * (float(s) * cell.x)
					var rel_pt := sample_pt - grid_orig
					var t := Vector2i(int(floorf(rel_pt.x / cell.x)), int(floorf(rel_pt.y / cell.y)))
					if t.x >= 0 and t.x < size.x and t.y >= 0 and t.y < size.y:
						marked_spread[t] = true
			for t: Vector2i in marked_spread:
				var t_rect := Rect2(offset + Vector2(t) * cell, cell)
				draw_rect(t_rect, Color(SPREAD_COLOR.r, SPREAD_COLOR.g, SPREAD_COLOR.b, 0.22 if is_highlight else 0.06), true)
				draw_rect(t_rect, Color(SPREAD_COLOR.r, SPREAD_COLOR.g, SPREAD_COLOR.b, 0.85 if is_highlight else 0.25), false, 1.0)

		BattleAbility.Style.ORB_VOLLEY:
			for other: BattleUnitData in active_units:
				if other == null or other == data or other.is_dead() or other.team == data.team:
					continue
				var dist_tiles := maxi(absi(other.tile.x - data.tile.x), absi(other.tile.y - data.tile.y))
				if dist_tiles <= ability.range_tiles:
					var t_rect := Rect2(offset + Vector2(other.tile) * cell, cell)
					draw_rect(t_rect, Color(ORB_COLOR.r, ORB_COLOR.g, ORB_COLOR.b, 0.30 if is_highlight else 0.10), true)
					draw_rect(t_rect, Color(ORB_COLOR.r, ORB_COLOR.g, ORB_COLOR.b, 0.95 if is_highlight else 0.35), false, 1.2)


## Màu riêng cho từng kiểu kỹ năng để debug dễ phân biệt.
func _get_ability_color(style: BattleAbility.Style) -> Color:
	match style:
		BattleAbility.Style.AREA_BURST:
			return AOE_COLOR
		BattleAbility.Style.CLEAVE:
			return CLEAVE_COLOR
		BattleAbility.Style.PIERCING_ARROW:
			return PIERCE_COLOR
		BattleAbility.Style.SPREAD_SHOT:
			return SPREAD_COLOR
		BattleAbility.Style.ORB_VOLLEY:
			return ORB_COLOR
	return Color(1.0, 1.0, 1.0)


## Vẽ hình dạng phạm vi kỹ năng của một unit đang inspect/hover.
func _draw_ability_shape(data: BattleUnitData, center: Vector2, cell: Vector2, is_highlight: bool) -> void:
	var offset := center - Vector2(data.tile) * cell
	var size := Vector2i(16, 14)
	if handler != null:
		var grid := handler.get_battle_grid()
		if grid != null and grid.is_valid():
			offset = grid.origin - global_position
			size = grid.size
	_draw_ability_grid(data, offset, cell, size, _get_active_units(), is_highlight)


## Vẽ một nhãn debug có nền ở một vị trí thế giới.
func _draw_debug_label(pos: Vector2, text: String, color: Color) -> void:
	var font_size := 15
	var text_w := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var bg_rect := Rect2(pos + Vector2(-3, -12), Vector2(text_w + 6, 16))
	draw_rect(bg_rect, Color(0.05, 0.05, 0.08, 0.88), true)
	draw_rect(bg_rect, color, false, 1.0)
	draw_string(FONT, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## Tính vị trí thẻ thông số ở góc phải màn hình, tránh tràn mép.
func _calc_card_position(_data: BattleUnitData, offset: Vector2, cell: Vector2, size: Vector2i, _mouse_pos: Vector2) -> Vector2:
	var box_w := 268.0
	var screen_w := 1080.0
	if is_inside_tree():
		var vp := get_viewport()
		if vp != null:
			var vr := vp.get_visible_rect()
			if vr.size.x > 0.0:
				screen_w = vr.size.x

	var right_margin := 16.0
	var top_margin := 16.0
	var target_viewport_pos := Vector2(screen_w - box_w - right_margin, top_margin)
	var world_pos := target_viewport_pos
	if is_inside_tree():
		world_pos = get_canvas_transform().affine_inverse() * target_viewport_pos

	var local_pos := world_pos - global_position
	var grid_right := offset.x + float(size.x) * cell.x
	var pos_x := maxf(grid_right + 12.0, local_pos.x)
	var pos_y := maxf(12.0, local_pos.y)
	return Vector2(pos_x, pos_y)


## Vẽ thẻ thông số chi tiết của unit đang được inspect/hover.
func _draw_unit_hover_info(data: BattleUnitData, box_pos: Vector2) -> void:
	if data == null or data.stats == null:
		return
	var ability := data.stats.ability
	var team_str := "Người chơi" if data.team == UnitStats.Team.PLAYER else "Quân địch"
	var team_col := PLAYER_BLOCK.lightened(0.6) if data.team == UnitStats.Team.PLAYER else ENEMY_BLOCK.lightened(0.6)

	var lines := PackedStringArray()
	var line_colors: Array[Color] = []

	# 1. Header: cấp & tên & phe & trạng thái AI
	var tier_stars := "*".repeat(clampi(data.stats.tier, 1, 4))
	lines.append("[%s %s] (%s) - %s" % [tier_stars, data.stats.name, team_str, data.state_name()])
	line_colors.append(team_col)

	# 2. Toạ độ ô & di chuyển & tầm đánh
	var tile_info := "Ô: (%d, %d)" % [data.tile.x, data.tile.y]
	if data.moving:
		tile_info += " -> (%d, %d)" % [data.move_tile.x, data.move_tile.y]
	elif not data.path.is_empty():
		var dest: Vector2i = data.path[data.path.size() - 1]
		if dest != data.tile:
			tile_info += " -> Đích (%d, %d)" % [dest.x, dest.y]
	var rng: int = data.stats.attack_range
	tile_info += " | Tầm: %d" % rng
	lines.append(tile_info)
	line_colors.append(Color(0.85, 0.92, 1.0))

	# 3. Target hiện tại đang bị khoá
	if data.target != null and not data.target.is_dead():
		var t_name := data.target.stats.name if data.target.stats != null else "Địch"
		var t_dist := maxi(absi(data.target.tile.x - data.tile.x), absi(data.target.tile.y - data.tile.y))
		lines.append("Mục tiêu: %s (Máu %d/%d, cách %d ô)" % [
			t_name, int(data.target.hp), int(data.target.hp_max), t_dist
		])
		line_colors.append(TARGET_COLOR)
	else:
		lines.append("Mục tiêu: Không có (Đang tìm)")
		line_colors.append(Color(0.7, 0.7, 0.7))

	# 4. HP, lá chắn & MP
	var shield_str := ""
	if data.shield > 0.0:
		shield_str = " (+%d)" % int(data.shield)
	lines.append("HP: %d/%d%s | MP: %d/%d" % [
		int(data.hp), int(data.hp_max), shield_str, int(data.mp), int(data.mp_max)
	])
	line_colors.append(Color(0.4, 0.95, 0.4))

	# 5. Chỉ số chiến đấu cốt lõi (thống nhất: ATK, AP, SPD, RNG)
	var ad := float(data.stats.get_attack_damage())
	var ap := float(data.stats.ability_power)
	if data.modifiers != null:
		ad = data.modifiers.get_modified_value(ad, Modifier.Type.UNIT_AD)
		ap = data.modifiers.get_modified_value(ap, Modifier.Type.UNIT_AP)
	var base_as := data.stats.attack_speed
	var eff_as := base_as
	if data.modifiers != null:
		eff_as = data.modifiers.get_modified_value(base_as, Modifier.Type.UNIT_ATTACK_SPEED)
	lines.append("ATK: %d  |  AP: %d  |  SPD: %.2f/s  |  RNG: %d" % [
		int(ad), int(ap), eff_as, rng
	])
	line_colors.append(Color(1.0, 0.85, 0.4))

	# 7. Trang bị
	if not data.items.is_empty():
		var item_names := PackedStringArray()
		for it in data.items:
			if it != null and it.item != null:
				item_names.append(it.item.name)
		lines.append("Trang bị: %s" % ", ".join(item_names))
	else:
		lines.append("Trang bị: Không có")
	line_colors.append(Color(0.9, 0.7, 1.0))

	# 8. Kỹ năng & sát thương
	if ability != null:
		var dmg := _calc_ability_damage(data)
		var style_str := ability.style_name()
		var ab_col := _get_ability_color(ability.style)
		lines.append("Kỹ năng: %s [%s]" % [ability.name, style_str])
		line_colors.append(ab_col)
		lines.append("Sát thương: %d | %s" % [dmg, _get_ability_range_desc(ability)])
		line_colors.append(ab_col.lightened(0.25))

	# 9. Hướng dẫn thao tác
	lines.append("[Nhấn chuột phải vào tướng để xem | Nhấn chuột phải vùng trống để đóng]")
	line_colors.append(Color(0.55, 0.62, 0.72))

	var font_size := 12
	var line_spacing := 15.0
	var max_w := 240.0
	for line in lines:
		var w := FONT.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if w > max_w:
			max_w = w
	var box_w := max_w + 16.0
	var box_h := float(lines.size()) * line_spacing + 10.0

	var box_rect := Rect2(box_pos, Vector2(box_w, box_h))
	draw_rect(box_rect, Color(0.04, 0.05, 0.09, 0.93), true)
	draw_rect(box_rect, team_col, false, 1.5)

	# Thanh màu header
	var header_rect := Rect2(box_pos, Vector2(box_w, line_spacing + 3.0))
	draw_rect(header_rect, Color(team_col.r, team_col.g, team_col.b, 0.20), true)
	draw_line(box_pos + Vector2(0, line_spacing + 3.0), box_pos + Vector2(box_w, line_spacing + 3.0), Color(team_col.r, team_col.g, team_col.b, 0.5), 1.0)

	for idx in lines.size():
		var col: Color = line_colors[idx]
		var line_y := box_pos.y + 13.0 + float(idx) * line_spacing
		draw_string(FONT, Vector2(box_pos.x + 8.0, line_y), lines[idx], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)


## Mô tả ngắn phạm vi theo kiểu kỹ năng để hiện trong thẻ debug.
func _get_ability_range_desc(ability: BattleAbility) -> String:
	match ability.style:
		BattleAbility.Style.AREA_BURST:
			return "Vùng %.1f ô" % ability.burst_radius_tiles
		BattleAbility.Style.CLEAVE:
			return "Chém %d ô" % ability.cleave_tiles
		BattleAbility.Style.PIERCING_ARROW:
			return "Đường thẳng %d ô" % ability.range_tiles
		BattleAbility.Style.SPREAD_SHOT:
			return "Quạt %d đạn x %d ô" % [ability.projectile_count, ability.range_tiles]
		BattleAbility.Style.ORB_VOLLEY:
			return "Quỹ đạo + tầm %d ô" % ability.range_tiles
	return ""
