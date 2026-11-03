class_name ItemField
extends Node2D
## Ve icon trang bi cua tung unit bang MultiMeshInstance2D — KHONG tao node.
##
## Nguon du lieu:
##   - luc chuan bi: UnitRec.items trong cac PlayArea (arena + bench)
##   - trong tran : BattleUnitData.items cua BattleHandler.player_units
##
## Icon 8x8 lay tu ItemDB, ghep 1 atlas ngang (components/item_icon_atlas.gd),
## nen toan bo item cua ca san van chi 1 draw call.

signal item_right_clicked(owner: Object, item_index: int)

const ICON_SHADER := preload("res://shader/item_icon.gdshader")
const DEFAULT_DB := "res://data/items/item_db.tres"
const ICON_PX := 8.0

@export var item_db: ItemDB
@export var play_areas: Array[PlayArea] = []
@export var battle_handler: BattleHandler
## 1 pixel icon = bao nhieu pixel man hinh (unit cung ti le 2).
@export_range(1.0, 6.0, 0.5) var icon_scale := 2.0
## Khoang cach tam 2 icon (pixel man hinh).
@export var icon_gap := 13.0
## Vi tri hang icon so voi goc unit. -66 nam tren thanh HP (-50).
@export var icon_offset := Vector2(0, -66)

var _atlas: ItemIconAtlas
var _mm: MultiMesh
var _entries: Array[Dictionary] = []


func _ready() -> void:
	if item_db == null:
		item_db = load(DEFAULT_DB) as ItemDB
	if battle_handler == null:
		battle_handler = get_node_or_null("../UnitSpawner/BattleHandler") as BattleHandler
	_atlas = ItemIconAtlas.new(item_db)
	_build_layer()
	for area: PlayArea in play_areas:
		if area != null and area.grid != null:
			if not area.grid.unit_grid_changed.is_connected(mark_dirty):
				area.grid.unit_grid_changed.connect(mark_dirty)
	z_index = 5
	set_process(true)
	mark_dirty()


func _build_layer() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(ICON_PX, ICON_PX)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_2D
	_mm.use_custom_data = true
	_mm.mesh = quad
	_mm.instance_count = 0

	var mat := ShaderMaterial.new()
	mat.shader = ICON_SHADER
	mat.set_shader_parameter("atlas", _atlas.texture())
	mat.set_shader_parameter("icon_count", float(_atlas.count()))

	var layer := MultiMeshInstance2D.new()
	layer.name = "Items"
	layer.multimesh = _mm
	layer.material = mat
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(layer)


func mark_dirty() -> void:
	# Icon it, cu ve lai moi frame la du; ham nay giu API giong UnitField.
	_entries.clear()


func _process(_delta: float) -> void:
	_rebuild()


func _rebuild() -> void:
	if item_db == null or _atlas == null:
		return
	var collected: Array[Dictionary] = []
	for area: PlayArea in play_areas:
		if area == null or area.grid == null:
			continue
		for rec: UnitRec in area.grid.get_all_units():
			if rec == null or rec.items.is_empty():
				continue
			collected.append({"pos": rec.pos, "items": rec.get_items(), "owner": rec})
	if battle_handler != null:
		for data: BattleUnitData in battle_handler.player_units:
			if data == null or data.is_dead() or data.items.is_empty():
				continue
			collected.append({"pos": data.pos, "items": data.items, "owner": data})
		for data: BattleUnitData in battle_handler.enemy_units:
			if data == null or data.is_dead() or data.items.is_empty():
				continue
			collected.append({"pos": data.pos, "items": data.items, "owner": data})

	collected.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["pos"] as Vector2).y < (b["pos"] as Vector2).y)

	var total := 0
	for entry: Dictionary in collected:
		total += (entry["items"] as Array).size()
	if _mm.instance_count != total:
		_mm.instance_count = total

	_entries.clear()
	var i := 0
	for entry: Dictionary in collected:
		var item_owner: Object = entry["owner"]
		var pos: Vector2 = entry["pos"]
		var stacks: Array = entry["items"]
		var count := stacks.size()
		for slot in count:
			var stack: ItemInstance = stacks[slot]
			if stack == null or stack.item == null:
				i += 1
				continue
			var icon_index := item_db.icon_index(stack.item)
			if icon_index < 0:
				i += 1
				continue
			var x := (float(slot) - float(count - 1) * 0.5) * icon_gap
			var icon_pos := pos + icon_offset + Vector2(x, 0)
			_mm.set_instance_transform_2d(i,
				Transform2D(0.0, Vector2(icon_scale, icon_scale), 0.0, icon_pos))
			_mm.set_instance_custom_data(i, Color(float(icon_index), 0, 0, 0))
			_entries.append({
				"rect": Rect2(icon_pos - Vector2.ONE * ICON_PX * icon_scale * 0.5,
					Vector2.ONE * ICON_PX * icon_scale),
				"owner": item_owner,
				"index": slot,
			})
			i += 1


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse := event as InputEventMouseButton
	if not mouse.pressed or mouse.button_index != MOUSE_BUTTON_RIGHT:
		return
	# Neu debug navigation dang bat -> de BattleNavigationDebug xu ly chuot phai
	if battle_handler != null and battle_handler.has_method("is_debug_ui_active") and battle_handler.is_debug_ui_active():
		return
	var at := get_global_mouse_position()
	for entry: Dictionary in _entries:
		if (entry["rect"] as Rect2).has_point(at):
			var owner_obj: Object = entry.get("owner", null)
			# Enemy unit khong the thao do -> khong chan event chuot phai (de UnitTooltipTrigger / NavDebug inspect)
			if owner_obj is BattleUnitData and (owner_obj as BattleUnitData).team == UnitStats.Team.ENEMY:
				continue
			item_right_clicked.emit(entry["owner"], int(entry["index"]))
			get_viewport().set_input_as_handled()
			return


## Icon item dang nam duoi `global_pos` (toa do the gioi), {} neu khong co.
## Ep14: UnitTooltipTrigger dung ham nay de hien tooltip chi tiet khi hover
## icon — khong phai viet lai vong lap _entries lan 2.
func item_at(global_pos: Vector2) -> Dictionary:
	for entry: Dictionary in _entries:
		if not (entry["rect"] as Rect2).has_point(global_pos):
			continue
		var item_owner: Object = entry["owner"]
		var index := int(entry["index"])
		var stack: ItemInstance = null
		if item_owner is UnitRec:
			var rec := item_owner as UnitRec
			if index >= 0 and index < rec.items.size():
				stack = rec.items[index]
		elif item_owner is BattleUnitData:
			var data := item_owner as BattleUnitData
			if index >= 0 and index < data.items.size():
				stack = data.items[index]
		if stack == null or stack.item == null:
			continue
		return {"owner": item_owner, "index": index, "stack": stack}
	return {}
