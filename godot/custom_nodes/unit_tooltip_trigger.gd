class_name UnitTooltipTrigger
extends Node
## Thay `UnitTooltipHandler` cua khoa hoc S02E14 trong ban DATA-ONLY.
##
## Ho tro 2 che do:
##   1. HOVER (sau delay 0.35s): hien bang thong tin o vi tri co dinh (TFT style)
##      va giu nguyen khi re chuot vao trong popup de xem item.
##   2. CHUOT PHAI (Right-Click nhu TFT): khoa xem 1 unit co dinh duy nhat.
##      Khi dang khoa, re chuot ra ngoai khong bi tat cho toi khi bam chuot phai
##      ra ngoai, bam [X], hoac chuot phai unit khac de chuyen doi tuong.
##
## Node nay do HudBootstrap tao luc chay (khong sua arena.tscn).

@export var unit_field: UnitField
@export var item_field: ItemField
@export var battle_handler: BattleHandler
@export var play_areas: Array[PlayArea] = []

@export_group("Hien thi")
## Hover bao lau moi hien tooltip unit (giay). 0 = hien ngay.
@export_range(0.0, 2.0, 0.05, "suffix:s") var hover_delay := 0.25
## Lech tooltip item so voi con tro (px).
@export var popup_offset := Vector2(18, 12)

var _key := ""
var _hover_time := 0.0
var _shown := false
var _locked_source: Object = null


func _ready() -> void:
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler != null and handler.popup != null:
		handler.popup.visibility_changed.connect(_on_popup_visibility_changed)


func _on_popup_visibility_changed() -> void:
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler != null and handler.popup != null and not handler.popup.visible:
		_locked_source = null
		_key = ""
		_shown = false


func _is_debug_active() -> bool:
	if battle_handler != null and battle_handler.has_method("is_debug_ui_active"):
		return battle_handler.is_debug_ui_active()
	return false


func _unhandled_input(event: InputEvent) -> void:
	if _is_debug_active():
		return
	if not (event is InputEventMouseButton):
		return
	# Dang keo unit: chuot phai la HUY KEO (UnitField), khong mo inspect.
	if unit_field != null and unit_field.is_dragging():
		return
	var mouse := event as InputEventMouseButton
	if not mouse.pressed:
		return
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler == null:
		return

	var screen_pos := mouse.position
	var world_pos := get_viewport().get_canvas_transform().affine_inverse() * screen_pos

	if mouse.button_index == MOUSE_BUTTON_RIGHT:
		# Neu click phai vao icon item cua unit PLAYER co the thao do -> de ItemField xu ly
		var item_icon := _equipped_item_at(world_pos)
		if not item_icon.is_empty():
			var item_owner: Object = item_icon.get("owner", null)
			var is_player_item := false
			if item_owner is UnitRec:
				is_player_item = true
			elif item_owner is BattleUnitData and (item_owner as BattleUnitData).team == UnitStats.Team.PLAYER and (item_owner as BattleUnitData).source_rec != null:
				is_player_item = true
			if is_player_item:
				return

		var target := unit_at(world_pos)
		if not target.is_empty():
			# Chuot phai unit -> Khoa xem unit nay (TFT style)
			_locked_source = target["source"]
			_key = target["key"]
			_shown = true
			handler.show_unit(_locked_source, TooltipHandler.FIXED_UNIT_POS)
			get_viewport().set_input_as_handled()
			return
		elif _locked_source != null:
			# Chuot phai ra ngoai -> dong inspect
			_locked_source = null
			_reset(handler)
			get_viewport().set_input_as_handled()
			return

	elif mouse.button_index == MOUSE_BUTTON_LEFT:
		if _locked_source != null and not handler.is_mouse_over_tooltip():
			_locked_source = null
			_reset(handler)


func _process(delta: float) -> void:
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler == null:
		return

	if _is_debug_active():
		_locked_source = null
		_reset(handler)
		return

	# Dang keo unit -> khong hien tooltip nao.
	if unit_field != null and unit_field.is_dragging():
		_locked_source = null
		_reset(handler)
		return

	# Neu chuot dang o tren tooltip -> khong reset de nguoi choi hover item / xem chi tiet
	if handler.is_mouse_over_tooltip():
		return

	# Dang khoa tren 1 unit (chuot phai TFT) -> giu nguyen, tru khi unit da
	# bi ban/gop/het tran (source khong con ton tai) -> dong inspect.
	if _locked_source != null:
		if _source_still_exists(_locked_source):
			return
		_locked_source = null
		_reset(handler)
		return

	var hovered_ctrl := get_viewport().gui_get_hovered_control()
	if hovered_ctrl != null:
		_reset(handler)
		return

	var screen_pos := get_viewport().get_mouse_position()
	var world_pos := get_viewport().get_canvas_transform().affine_inverse() * screen_pos

	# 1) Icon item dang mac (uu tien hon tooltip unit).
	var icon := _equipped_item_at(world_pos)
	if not icon.is_empty():
		var item_owner: Object = icon["owner"]
		var key := "item:%d:%d" % [item_owner.get_instance_id(), int(icon["index"])]
		if key != _key:
			_key = key
			_hover_time = 0.0
			_shown = false
			handler.hide_unit()
			handler.show_hover_item(icon["stack"].item,
				screen_pos + popup_offset, self)
		return

	# 2) Unit duoi chuot (hover).
	var target := unit_at(world_pos)
	if target.is_empty():
		_reset(handler)
		return
	var unit_key: String = target["key"]
	if unit_key != _key:
		_key = unit_key
		_hover_time = 0.0
		_shown = false
		handler.hide_hover_item(self)
		handler.hide_unit()
	_hover_time += delta
	if not _shown and _hover_time >= hover_delay:
		_shown = true
		handler.show_unit(target["source"], TooltipHandler.FIXED_UNIT_POS)


## Tra ve {"key", "source"} cua unit dang nam duoi `global_pos`, {} neu khong co.
## Public de test goi truc tiep (khong can chuot that).
func unit_at(global_pos: Vector2) -> Dictionary:
	var best := {}
	var best_distance := INF
	for area: PlayArea in play_areas:
		if area == null or area.grid == null:
			continue
		for rec: UnitRec in area.grid.get_all_units():
			if rec == null or rec.stats == null:
				continue
			var distance := rec.distance_to_pick(global_pos)
			if distance > 0.0 or distance >= best_distance:
				continue
			best_distance = distance
			best = {"key": "rec:%d" % rec.id, "source": rec}
	if battle_handler != null:
		best = _check_battle_units(battle_handler.player_units, global_pos, best)
		best = _check_battle_units(battle_handler.enemy_units, global_pos, best)
	return best


func _check_battle_units(units: Array[BattleUnitData], global_pos: Vector2,
		best: Dictionary) -> Dictionary:
	var best_distance := INF
	if not best.is_empty():
		var source: Object = best["source"]
		if source is BattleUnitData:
			best_distance = _battle_unit_distance(source as BattleUnitData, global_pos)
		else:
			return best
	for data: BattleUnitData in units:
		if data == null or data.is_dead() or data.stats == null:
			continue
		var distance := _battle_unit_distance(data, global_pos)
		if distance > 0.0 or distance >= best_distance:
			continue
		best_distance = distance
		best = {"key": "battle:%d" % data.id, "source": data}
	return best


func _battle_unit_distance(data: BattleUnitData, global_pos: Vector2) -> float:
	# 1. Kiem tra vung pick_rect mo rong (grow=8.0) de bao trum ca o co va de click khi unit di chuyen
	var rect := UnitRec.pick_rect_at(data.pos, 8.0)
	if rect.has_point(global_pos):
		return 0.0
	# 2. Kiem tra o tren battle grid ma unit dang dung hoac dang buoc toi
	if battle_handler != null and battle_handler.battle_grid != null and battle_handler.battle_grid.is_valid():
		var click_tile := battle_handler.battle_grid.to_tile(global_pos)
		if click_tile == data.tile or (data.moving and click_tile == data.move_tile):
			return 0.0
	# 3. Kiem tra khoang cach toi tam sprite (tam sprite cao hon chan 20px)
	var sprite_dist := global_pos.distance_to(data.pos + Vector2(0, -20))
	if sprite_dist <= 24.0:
		return 0.0
	var delta := (global_pos - rect.get_center()).abs() - rect.size * 0.5
	return Vector2(maxf(delta.x, 0.0), maxf(delta.y, 0.0)).length()


## Source con tren ban / con trong tran khong? Dung de tu dong dong inspect
## khi unit bi ban, bi gop tier, hoac tran ket thuc.
func _source_still_exists(source: Object) -> bool:
	if source == null or not is_instance_valid(source):
		return false
	if source is UnitRec:
		var rec := source as UnitRec
		for area: PlayArea in play_areas:
			if area != null and area.grid != null \
					and area.grid.get_all_units().has(rec):
				return true
		return false
	if source is BattleUnitData:
		var data := source as BattleUnitData
		if data.is_dead():
			return false
		if battle_handler == null:
			return false
		return battle_handler.player_units.has(data) \
			or battle_handler.enemy_units.has(data)
	return true


func _equipped_item_at(global_pos: Vector2) -> Dictionary:
	if item_field == null:
		return {}
	return item_field.item_at(global_pos)


func _reset(handler: Node) -> void:
	if _locked_source != null:
		return
	if _key == "":
		return
	_key = ""
	_hover_time = 0.0
	_shown = false
	handler.hide_unit()
	handler.hide_hover_item(self)
