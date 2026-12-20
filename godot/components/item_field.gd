class_name ItemField
extends Node2D
## Vẽ icon trang bị của từng unit bằng MultiMeshInstance2D — không tạo node.
## Nguồn dữ liệu: lúc chuẩn bị từ UnitRec.items trong các PlayArea; trong trận từ BattleUnitData.items.
## Icon 8x8 lấy từ ItemDB, ghép một atlas ngang nên toàn bộ item cả sân chỉ một draw call.

signal item_right_clicked(owner: Object, item_index: int)

const ICON_SHADER := preload("res://shader/item_icon.gdshader")
const DEFAULT_DB := "res://data/items/item_db.tres"
const ICON_PX := 8.0

## Kho dữ liệu item (icon để ghép atlas). Để trống thì tải `item_db.tres` mặc định.
@export var item_db: ItemDB
## Các vùng lưới chứa unit đang mặc item (arena, bench…).
@export var play_areas: Array[PlayArea] = []
## Handler trận đấu; để trống thì tự tìm trong scene.
@export var battle_handler: BattleHandler
## Một pixel icon bằng bao nhiêu pixel màn hình (unit dùng tỉ lệ 2).
@export_range(1.0, 6.0, 0.5) var icon_scale := 2.0
## Khoảng cách tâm hai icon kề nhau (pixel màn hình).
@export var icon_gap := 13.0
## Vị trí hàng icon so với gốc unit. -66 nằm trên thanh HP (-50).
@export var icon_offset := Vector2(0, -66)

var _atlas: ItemIconAtlas
var _mm: MultiMesh
var _entries: Array[Dictionary] = []


## Tải kho item nếu chưa gán, tạo atlas và lớp vẽ.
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


## Tạo lớp MultiMesh để vẽ icon hàng loạt.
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


## Đánh dấu cần vẽ lại (icon ít nên _process dựng lại mỗi frame; hàm giữ API giống UnitField).
func mark_dirty() -> void:
	# Icon ít, cứ vẽ lại mỗi frame là đủ; hàm này giữ API giống UnitField.
	_entries.clear()


## Mỗi frame dựng lại danh sách icon.
func _process(_delta: float) -> void:
	_rebuild()


## Thu thập icon của mọi unit rồi ghi vào MultiMesh.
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


## Chuột phải lên icon: tháo item (trừ khi debug navigation đang bật hoặc đó là unit địch).
func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse := event as InputEventMouseButton
	if not mouse.pressed or mouse.button_index != MOUSE_BUTTON_RIGHT:
		return
	# Nếu debug navigation đang bật -> để BattleNavigationDebug xử lý chuột phải
	if battle_handler != null and battle_handler.has_method("is_debug_ui_active") and battle_handler.is_debug_ui_active():
		return
	var at := get_global_mouse_position()
	for entry: Dictionary in _entries:
		if (entry["rect"] as Rect2).has_point(at):
			var owner_obj: Object = entry.get("owner", null)
			# Unit địch không thể tháo đồ -> không chặn chuột phải (để UnitTooltipTrigger/NavDebug kiểm tra)
			if owner_obj is BattleUnitData and (owner_obj as BattleUnitData).team == UnitStats.Team.ENEMY:
				continue
			item_right_clicked.emit(entry["owner"], int(entry["index"]))
			get_viewport().set_input_as_handled()
			return


## Icon item đang nằm dưới `global_pos` (toạ độ thế giới), {} nếu không có.
## UnitTooltipTrigger dùng hàm này để hiện tooltip chi tiết khi hover icon, khỏi viết lại vòng lặp _entries.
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
