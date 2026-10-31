class_name UnitTooltipTrigger
extends Node
## Thay `UnitTooltipHandler` cua khoa hoc S02E14 trong ban DATA-ONLY.
##
## Khoa hoc: moi unit la 1 Area2D, gan 1 UnitTooltipHandler nghe `input_event`
## (chuot phai -> hien tooltip). Du an khong tao node cho unit, nen chi can 1
## node duy nhat hoi moi frame "chuot dang o dau":
##   1. icon item tren unit  -> tooltip CHI TIET (popup_2)
##   2. unit ngoai tran      -> UnitRec trong cac PlayArea
##   3. unit trong tran      -> BattleUnitData cua BattleHandler
##
## Vi sao HOVER chu khong phai chuot phai: chuot phai trong du an da dung de
## huy keo unit / thao item (ItemField). Hover co delay (`hover_delay`) nen
## khong nhay khi luot chuot qua san, va khong tranh input voi thao tac khac.
##
## Node nay do HudBootstrap tao luc chay (khong sua arena.tscn).

## Chi hoi unit khi chuot nam trong vung bam cua unit (UnitRec.pick_rect) —
## dung CUNG vung voi keo unit / tha item.
@export var unit_field: UnitField
@export var item_field: ItemField
@export var battle_handler: BattleHandler
@export var play_areas: Array[PlayArea] = []

@export_group("Hien thi")
## Hover bao lau moi hien tooltip unit (giay). 0 = hien ngay.
@export_range(0.0, 2.0, 0.05, "suffix:s") var hover_delay := 0.35
## Lech tooltip so voi con tro (px).
@export var popup_offset := Vector2(18, 12)

var _key := ""
var _hover_time := 0.0
var _shown := false


func _process(delta: float) -> void:
	var handler := get_node_or_null("/root/TooltipHandler")
	if handler == null:
		return
	# Dang keo unit / dang hover UI -> khong hien tooltip nao.
	if unit_field != null and unit_field.is_dragging():
		_reset(handler)
		return
	if get_viewport().gui_get_hovered_control() != null:
		_reset(handler)
		return

	var screen_pos := get_viewport().get_mouse_position()
	var world_pos := get_viewport().get_canvas_transform().affine_inverse() \
		* screen_pos

	# 1) Icon item dang mac (uu tien hon tooltip unit).
	var icon := _equipped_item_at(world_pos)
	if not icon.is_empty():
		var owner: Object = icon["owner"]
		var key := "item:%d:%d" % [owner.get_instance_id(), int(icon["index"])]
		if key != _key:
			_key = key
			_hover_time = 0.0
			_shown = false
			handler.hide_unit()
			handler.show_hover_item(icon["stack"].item,
				screen_pos + popup_offset, self)
		return

	# 2) Unit duoi chuot.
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
		handler.show_unit(target["source"], screen_pos + popup_offset)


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
			best_distance = UnitRec.pick_distance((source as BattleUnitData).pos,
				global_pos)
		else:
			# UnitRec da thang o vong truoc -> khong can xet tiep.
			return best
	for data: BattleUnitData in units:
		if data == null or data.is_dead() or data.stats == null:
			continue
		var distance := UnitRec.pick_distance(data.pos, global_pos)
		if distance > 0.0 or distance >= best_distance:
			continue
		best_distance = distance
		best = {"key": "battle:%d" % data.id, "source": data}
	return best


func _equipped_item_at(global_pos: Vector2) -> Dictionary:
	if item_field == null:
		return {}
	return item_field.item_at(global_pos)


func _reset(handler: Node) -> void:
	if _key == "":
		return
	_key = ""
	_hover_time = 0.0
	_shown = false
	# Chi an tooltip do CHINH trigger bat (unit + icon tren unit). Tooltip chi
	# tiet cua o tui / dong trait / the shop do node khac so huu -> no tu tat.
	handler.hide_unit()
	handler.hide_hover_item(self)
