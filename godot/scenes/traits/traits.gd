class_name Traits
extends Control
## Panel hệ góc trái trên: tự cập nhật khi lưới arena thay đổi.

## Lưới arena để quét các hệ đang có trên bàn.
@export var arena_grid: UnitGrid

@onready var trait_container: VBoxContainer = %TraitContainer
@onready var trait_ui_spawner: SceneSpawner = $TraitUISpawner

var current_traits := {}
var active_traits: Array[Trait] = []
var traits_to_update: Array = []


## Nối tín hiệu thay đổi lưới arena và cập nhật lần đầu.
func _ready() -> void:
	if arena_grid == null:
		push_warning("Traits: chua gan arena_grid.")
		return
	if trait_ui_spawner == null:
		push_warning("Traits: thieu SceneSpawner TraitUISpawner.")
		return
	arena_grid.unit_grid_changed.connect(_update_traits)
	_update_traits()


## Đồng bộ các dòng hệ với tập hệ đang có trên bàn (tạo mới/cập nhật/xoá thừa).
func _update_traits() -> void:
	if arena_grid == null:
		return
	traits_to_update = current_traits.keys()
	active_traits = []
	var units := arena_grid.get_all_units()
	var traits := Trait.get_unique_traits_for_units(units)

	for trait_data: Trait in traits:
		traits_to_update.erase(trait_data)
		if current_traits.has(trait_data):
			_update_trait_ui(trait_data, units)
		else:
			_create_trait_ui(trait_data, units)

	_delete_orphan_traits()
	_move_active_traits_to_top()


## Tạo một dòng hệ mới trong panel.
func _create_trait_ui(trait_data: Trait, units: Array[UnitRec]) -> void:
	var trait_ui := trait_ui_spawner.spawn_scene(trait_container) as TraitUI
	if trait_ui == null:
		return
	trait_ui.trait_data = trait_data
	trait_ui.update(units)
	current_traits[trait_data] = trait_ui

	if trait_ui.active:
		active_traits.append(trait_data)


## Cập nhật số lượng/mốc cho một dòng hệ đã có.
func _update_trait_ui(trait_data: Trait, units: Array[UnitRec]) -> void:
	var trait_ui: TraitUI = current_traits[trait_data]
	trait_ui.update(units)
	if trait_ui.active:
		active_traits.append(trait_data)


## Đưa các hệ đang đạt mốc lên đầu panel.
func _move_active_traits_to_top() -> void:
	var sorted_traits: Array = []
	for trait_data: Trait in active_traits:
		if current_traits.has(trait_data):
			sorted_traits.append(current_traits[trait_data])
	for trait_data: Trait in current_traits:
		if not active_traits.has(trait_data):
			sorted_traits.append(current_traits[trait_data])
	for i in sorted_traits.size():
		trait_container.move_child(sorted_traits[i], i)


## Xoá các dòng hệ không còn unit nào giữ.
func _delete_orphan_traits() -> void:
	for trait_data in traits_to_update:
		if not current_traits.has(trait_data):
			continue
		var trait_ui: TraitUI = current_traits[trait_data]
		current_traits.erase(trait_data)
		if is_instance_valid(trait_ui):
			trait_ui.queue_free()
