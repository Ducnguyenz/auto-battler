class_name BattleNavigationDebug
extends Node2D
## Debug BFS / slot / occupancy / pham vi dame ky nang (AoE / range) cua tran.
##
## BattleHandler luon tao node nay o trang thai an; bam B de bat/tat. Node
## khong tao node con cho tung unit nen khong anh huong mo hinh data-only.
##
## Ve tren cung he toa do world cua BattleHandler:
##   - luoi chung 16x14
##   - o dang bi chan (solid) mau do mo
##   - o cua TAT CA unit: player xanh, enemy cam, stuck do, attack vang
##   - path hien tai cua tung unit
##   - PHAM VI DAME KY NANG (AoE circle, Cleave cone, Pierce line, Fan cone, Orbs)
##   - Debug card chi tiet khi hover chuot len unit (Stats, Items, Ability Dmg, Range)

const FONT: Font = preload("res://assets/fonts/m5x7.ttf")

const GRID_COLOR := Color(1, 1, 1, 0.08)
const SOLID_COLOR := Color(1, 0.2, 0.2, 0.18)
const PLAYER_BLOCK := Color(0.2, 0.8, 1.0, 0.22)
const ENEMY_BLOCK := Color(1.0, 0.55, 0.2, 0.22)
const STUCK_BLOCK := Color(1.0, 0.15, 0.15, 0.4)
const ATTACK_BLOCK := Color(1.0, 0.95, 0.2, 0.35)
const PLAYER_PATH := Color(0.4, 0.9, 1.0, 0.9)
const ENEMY_PATH := Color(1.0, 0.45, 0.35, 0.9)

const AOE_COLOR := Color(1.0, 0.45, 0.15)
const CLEAVE_COLOR := Color(1.0, 0.85, 0.2)
const PIERCE_COLOR := Color(0.2, 0.85, 1.0)
const SPREAD_COLOR := Color(0.3, 1.0, 0.5)
const ORB_COLOR := Color(0.85, 0.4, 1.0)

var handler: BattleHandler
var debug_hover_target: BattleUnitData = null


func _ready() -> void:
	z_index = 25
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

	# 1) Luoi 16x14
	for x in range(size.x + 1):
		var px := offset.x + float(x) * cell.x
		draw_line(Vector2(px, offset.y),
			Vector2(px, offset.y + float(size.y) * cell.y), GRID_COLOR, 1.0)
	for y in range(size.y + 1):
		var py := offset.y + float(y) * cell.y
		draw_line(Vector2(offset.x, py),
			Vector2(offset.x + float(size.x) * cell.x, py), GRID_COLOR, 1.0)

	# 2) O bi chan (solid)
	if handler.battle_nav != null:
		for y in size.y:
			for x in size.x:
				var tile := Vector2i(x, y)
				if not handler.battle_nav.is_solid(tile):
					continue
				draw_rect(Rect2(offset + Vector2(tile) * cell, cell),
					SOLID_COLOR, true)

	var active_units := _get_active_units()
	if active_units.is_empty():
		return

	# 3) O dang dung cua tung unit
	for data: BattleUnitData in active_units:
		if data == null or data.is_dead():
			continue
		var block_color := ENEMY_BLOCK if data.team == UnitStats.Team.ENEMY else PLAYER_BLOCK
		if data.state == BattleUnitData.State.STUCK:
			block_color = STUCK_BLOCK
		elif data.state == BattleUnitData.State.AUTO_ATTACK:
			block_color = ATTACK_BLOCK
		elif data.state == BattleUnitData.State.CAST:
			block_color = Color(1.0, 0.3, 0.9, 0.45)
		var block_rect := Rect2(offset + Vector2(data.tile) * cell, cell)
		draw_rect(block_rect, block_color, true)
		draw_rect(block_rect, block_color.lightened(0.35), false, 1.0)

	# 4) Path tim duong cua tung unit
	for data: BattleUnitData in active_units:
		if data == null or data.is_dead() or data.path.size() <= 1:
			continue
		var points := PackedVector2Array()
		for tile: Vector2i in data.path:
			points.append(offset + (Vector2(tile) + Vector2(0.5, 0.5)) * cell)
		var color := ENEMY_PATH if data.team == UnitStats.Team.ENEMY else PLAYER_PATH
		draw_polyline(points, color, 1.5, true)

	# 5) Pham vi dame chieu & AoE cua unit
	var mouse_pos := get_local_mouse_position()
	var hovered_data: BattleUnitData = null
	var hovered_dist := 36.0

	for data: BattleUnitData in active_units:
		if data == null or data.is_dead():
			continue
		var unit_pos := data.pos - global_position
		var d := unit_pos.distance_to(mouse_pos)
		if d < hovered_dist:
			hovered_dist = d
			hovered_data = data

	if debug_hover_target != null and not debug_hover_target.is_dead():
		hovered_data = debug_hover_target

	# Ve cac chieu dang cast hoac subtle preview
	for data: BattleUnitData in active_units:
		if data == null or data.is_dead() or data.stats == null or data.stats.ability == null:
			continue
		var unit_pos := data.pos - global_position
		var is_casting := data.state == BattleUnitData.State.CAST
		var is_hovered := data == hovered_data
		if is_hovered:
			continue # Se ve noi bat nhat o buoc sau
		if is_casting:
			_draw_ability_shape(data, unit_pos, cell, true)
		else:
			# Ve pham vi mo (subtle) de xem do bao phu cua unit
			_draw_ability_shape(data, unit_pos, cell, false)

	# Ve unit duoc hover chuot: highlight dame chieu + tam danh + debug card
	if hovered_data != null and not hovered_data.is_dead():
		var h_pos := hovered_data.pos - global_position
		# Tam danh co ban
		if hovered_data.stats != null and hovered_data.stats.attack_range > 0:
			var atk_range_px := float(hovered_data.stats.attack_range) * cell.x
			draw_arc(h_pos, atk_range_px, 0.0, TAU, 36, Color(1, 1, 1, 0.35), 1.0)
		# Pham vi dame ky nang
		if hovered_data.stats != null and hovered_data.stats.ability != null:
			_draw_ability_shape(hovered_data, h_pos, cell, true)
		# Card thong so chi tiet
		_draw_unit_hover_info(hovered_data, mouse_pos)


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


func _draw_ability_shape(data: BattleUnitData, center: Vector2, cell: Vector2, is_highlight: bool) -> void:
	var ability := data.stats.ability
	if ability == null:
		return
	var facing_left := data.flip
	var dmg := _calc_ability_damage(data)

	match ability.style:
		BattleAbility.Style.AREA_BURST:
			var radius_px := float(ability.burst_radius_tiles) * cell.x
			var label := "%s: AoE %.1f (%d dmg)" % [ability.name, ability.burst_radius_tiles, dmg]
			var fill := Color(AOE_COLOR.r, AOE_COLOR.g, AOE_COLOR.b, 0.22 if is_highlight else 0.06)
			var outline := Color(AOE_COLOR.r, AOE_COLOR.g, AOE_COLOR.b, 0.9 if is_highlight else 0.25)
			draw_circle(center, radius_px, fill)
			draw_arc(center, radius_px, 0.0, TAU, 36, outline, 2.0 if is_highlight else 1.0)
			if is_highlight:
				_draw_debug_label(center + Vector2(-radius_px, -radius_px - 4.0), label, AOE_COLOR)

		BattleAbility.Style.CLEAVE:
			var length_px := float(ability.cleave_tiles) * cell.x
			var base_angle := PI if facing_left else 0.0
			var half_sweep := deg_to_rad(ability.cleave_sweep) * 0.5
			var start_angle := base_angle - half_sweep
			var end_angle := base_angle + half_sweep
			var fill := Color(CLEAVE_COLOR.r, CLEAVE_COLOR.g, CLEAVE_COLOR.b, 0.22 if is_highlight else 0.06)
			var outline := Color(CLEAVE_COLOR.r, CLEAVE_COLOR.g, CLEAVE_COLOR.b, 0.9 if is_highlight else 0.25)

			var poly := PackedVector2Array()
			poly.append(center)
			var segs := 16
			for s in range(segs + 1):
				var a := start_angle + (end_angle - start_angle) * (float(s) / float(segs))
				poly.append(center + Vector2(cos(a), sin(a)) * length_px)
			draw_colored_polygon(poly, fill)
			draw_polyline(poly, outline, 2.0 if is_highlight else 1.0)
			draw_line(poly[poly.size() - 1], center, outline, 2.0 if is_highlight else 1.0)
			if is_highlight:
				var label := "%s: Cleave %d (%d dmg)" % [ability.name, ability.cleave_tiles, dmg]
				var l_offset := Vector2(-length_px * 0.7 if facing_left else length_px * 0.3, -length_px * 0.4)
				_draw_debug_label(center + l_offset, label, CLEAVE_COLOR)

		BattleAbility.Style.PIERCING_ARROW:
			var length_px := float(ability.range_tiles) * cell.x
			var hit_radius := ability.hit_radius
			var dir := Vector2.LEFT if facing_left else Vector2.RIGHT
			var perp := Vector2(-dir.y, dir.x)
			var p1 := center + perp * hit_radius
			var p2 := center - perp * hit_radius
			var p3 := center + dir * length_px - perp * hit_radius
			var p4 := center + dir * length_px + perp * hit_radius

			var fill := Color(PIERCE_COLOR.r, PIERCE_COLOR.g, PIERCE_COLOR.b, 0.22 if is_highlight else 0.06)
			var outline := Color(PIERCE_COLOR.r, PIERCE_COLOR.g, PIERCE_COLOR.b, 0.9 if is_highlight else 0.25)
			draw_colored_polygon(PackedVector2Array([p1, p4, p3, p2]), fill)
			draw_polyline(PackedVector2Array([p1, p4, p3, p2, p1]), outline, 2.0 if is_highlight else 1.0)
			draw_line(center, center + dir * length_px, outline, 1.5)
			if is_highlight:
				var label := "%s: Line %d (%d dmg)" % [ability.name, ability.range_tiles, dmg]
				var txt_pos := center + Vector2(-length_px if facing_left else 10.0, -hit_radius - 8.0)
				_draw_debug_label(txt_pos, label, PIERCE_COLOR)

		BattleAbility.Style.SPREAD_SHOT:
			var length_px := float(ability.range_tiles) * cell.x
			var base_angle := PI if facing_left else 0.0
			var half_cone := deg_to_rad(ability.spread_angle) * 0.5
			var start_angle := base_angle - half_cone
			var end_angle := base_angle + half_cone

			var fill := Color(SPREAD_COLOR.r, SPREAD_COLOR.g, SPREAD_COLOR.b, 0.20 if is_highlight else 0.06)
			var outline := Color(SPREAD_COLOR.r, SPREAD_COLOR.g, SPREAD_COLOR.b, 0.9 if is_highlight else 0.25)

			var poly := PackedVector2Array()
			poly.append(center)
			var segs := 16
			for s in range(segs + 1):
				var a := start_angle + (end_angle - start_angle) * (float(s) / float(segs))
				poly.append(center + Vector2(cos(a), sin(a)) * length_px)
			draw_colored_polygon(poly, fill)
			draw_polyline(poly, outline, 1.5 if is_highlight else 1.0)
			draw_line(poly[poly.size() - 1], center, outline, 1.5 if is_highlight else 1.0)

			if ability.projectile_count > 1:
				for p in ability.projectile_count:
					var t := float(p) / float(ability.projectile_count - 1)
					var a := start_angle + (end_angle - start_angle) * t
					draw_line(center, center + Vector2(cos(a), sin(a)) * length_px, outline, 1.0 if not is_highlight else 1.5)
			if is_highlight:
				var label := "%s: Fan %d proj (%d dmg)" % [ability.name, ability.projectile_count, dmg]
				var l_offset := Vector2(-length_px * 0.7 if facing_left else length_px * 0.3, -length_px * 0.4)
				_draw_debug_label(center + l_offset, label, SPREAD_COLOR)

		BattleAbility.Style.ORB_VOLLEY:
			var target_r := float(ability.range_tiles) * cell.x
			var orbit_r := ability.orbit_radius
			var fill := Color(ORB_COLOR.r, ORB_COLOR.g, ORB_COLOR.b, 0.14 if is_highlight else 0.04)
			var outline := Color(ORB_COLOR.r, ORB_COLOR.g, ORB_COLOR.b, 0.9 if is_highlight else 0.25)
			draw_circle(center, target_r, fill)
			draw_arc(center, target_r, 0.0, TAU, 36, outline, 1.5 if is_highlight else 0.8)
			draw_arc(center, orbit_r, 0.0, TAU, 24, outline.lightened(0.3), 2.0 if is_highlight else 1.0)
			for o in ability.orb_count:
				var a := float(o) / float(ability.orb_count) * TAU
				draw_circle(center + Vector2(cos(a), sin(a)) * orbit_r, 3.0, outline.lightened(0.5))
			if is_highlight:
				var label := "%s: %d Orbs (%d dmg)" % [ability.name, ability.orb_count, dmg]
				_draw_debug_label(center + Vector2(-target_r * 0.7, -target_r - 4.0), label, ORB_COLOR)


func _draw_debug_label(pos: Vector2, text: String, color: Color) -> void:
	var font_size := 15
	var text_w := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var bg_rect := Rect2(pos + Vector2(-3, -12), Vector2(text_w + 6, 16))
	draw_rect(bg_rect, Color(0.05, 0.05, 0.08, 0.88), true)
	draw_rect(bg_rect, color, false, 1.0)
	draw_string(FONT, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_unit_hover_info(data: BattleUnitData, mouse_pos: Vector2) -> void:
	if data == null or data.stats == null:
		return
	var ability := data.stats.ability
	var team_str := "PLAYER" if data.team == UnitStats.Team.PLAYER else "ENEMY"
	var team_col := PLAYER_BLOCK.lightened(0.6) if data.team == UnitStats.Team.PLAYER else ENEMY_BLOCK.lightened(0.6)

	var lines := PackedStringArray()
	lines.append("[%s] (%s)" % [data.stats.name, team_str])
	lines.append("HP: %d/%d  Shield: %d  MP: %d/%d" % [
		int(data.hp), int(data.max_hp), int(data.shield), int(data.mp), int(data.max_mp)
	])
	var ad := float(data.stats.get_attack_damage())
	var ap := float(data.stats.ability_power)
	var armor := float(data.stats.get_armor())
	var mr := float(data.stats.magic_resist)
	if data.modifiers != null:
		ad = data.modifiers.get_modified_value(ad, Modifier.Type.UNIT_AD)
		ap = data.modifiers.get_modified_value(ap, Modifier.Type.UNIT_AP)
		armor = data.modifiers.get_modified_value(armor, Modifier.Type.UNIT_ARMOR)
		mr = data.modifiers.get_modified_value(mr, Modifier.Type.UNIT_MAGICRESIST)
	lines.append("AD: %d  AP: %d  Armor: %d  MR: %d" % [
		int(ad), int(ap), int(armor), int(mr)
	])

	if not data.items.is_empty():
		var item_names := PackedStringArray()
		for it in data.items:
			if it != null and it.item != null:
				item_names.append(it.item.name)
		lines.append("Items: %s" % ", ".join(item_names))
	else:
		lines.append("Items: None")

	if ability != null:
		var dmg := _calc_ability_damage(data)
		var style_str := ability.style_name()
		lines.append("Ability: %s [%s]" % [ability.name, style_str])
		lines.append("Dmg: %d | %s" % [dmg, _get_ability_range_desc(ability)])

	var font_size := 14
	var max_w := 0.0
	for line in lines:
		var w := FONT.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if w > max_w:
			max_w = w
	var box_w := max_w + 14.0
	var box_h := float(lines.size()) * 16.0 + 8.0
	var box_pos := mouse_pos + Vector2(16, 16)

	var box_rect := Rect2(box_pos, Vector2(box_w, box_h))
	draw_rect(box_rect, Color(0.04, 0.05, 0.08, 0.92), true)
	draw_rect(box_rect, team_col, false, 1.5)

	for idx in lines.size():
		var col := Color.WHITE
		if idx == 0:
			col = team_col
		elif idx == 1:
			col = Color(0.4, 0.9, 0.4)
		elif idx == 2:
			col = Color(1.0, 0.85, 0.4)
		elif idx == 3:
			col = Color(0.9, 0.7, 1.0)
		elif idx >= 4:
			col = Color(0.4, 0.9, 1.0)
		var line_y := box_pos.y + 14.0 + float(idx) * 16.0
		draw_string(FONT, Vector2(box_pos.x + 7.0, line_y), lines[idx], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)


func _get_ability_range_desc(ability: BattleAbility) -> String:
	match ability.style:
		BattleAbility.Style.AREA_BURST:
			return "AoE %.1f tiles" % ability.burst_radius_tiles
		BattleAbility.Style.CLEAVE:
			return "Cleave %d tiles" % ability.cleave_tiles
		BattleAbility.Style.PIERCING_ARROW:
			return "Line %d tiles" % ability.range_tiles
		BattleAbility.Style.SPREAD_SHOT:
			return "Cone %d proj x %d tiles" % [ability.projectile_count, ability.range_tiles]
		BattleAbility.Style.ORB_VOLLEY:
			return "Orbit + %d tiles range" % ability.range_tiles
	return ""
