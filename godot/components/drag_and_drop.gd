class_name DragAndDrop
extends Node

signal drag_canceled(starting_position: Vector2)
signal drag_started
signal dropped(starting_position: Vector2)

@export var enabled: bool = true
@export var target: Area2D

var starting_position: Vector2
var offset := Vector2.ZERO
var dragging := false
## So unit khac dang cham vao unit nay (chan tha chong len nhau)
var _overlapping := 0


func _ready() -> void:
	assert(target, "No target set for DragAndDrop Component!")
	target.input_event.connect(_on_target_input_event.unbind(1))
	target.area_entered.connect(_on_area_entered)
	target.area_exited.connect(_on_area_exited)

## true = dang cham it nhat 1 unit khac -> khong duoc tha o day
func is_overlapping() -> bool:
	return _overlapping > 0

func _on_area_entered(area: Area2D) -> void:
	if area == target:
		return
	_overlapping += 1

func _on_area_exited(area: Area2D) -> void:
	if area == target:
		return
	_overlapping = maxi(_overlapping - 1, 0)


func _process(_delta: float) -> void:
	if dragging and target:
		target.global_position = target.get_global_mouse_position() + offset

func _input(event: InputEvent) -> void:
	if dragging and event.is_action_pressed("cancel_drag"):
		_cancel_dragging()
	elif dragging and event.is_action_released("select"):
		_drop()

func _end_dragging() -> void:
	dragging = false
	target.remove_from_group("dragging")
	target.z_index = 0


func _cancel_dragging() -> void:
	_end_dragging()
	drag_canceled.emit(starting_position)


func _start_dragging() -> void:
	dragging = true
	starting_position = target.global_position
	target.add_to_group("dragging")
	target.z_index = 99
	offset = target.global_position - target.get_global_mouse_position()
	drag_started.emit()


func _drop() -> void:
	# Chi bao tha o dau + co dang de len unit khac khong.
	# Tra ve cho cu do Unit tu quyet dinh (reset_after_dragging),
	# DragAndDrop khong tu doi vi tri de tranh set 2 lan.
	var was_overlapping := is_overlapping()
	_end_dragging()
	if was_overlapping:
		drag_canceled.emit(starting_position)
	else:
		dropped.emit(starting_position)
	

func _on_target_input_event(_viewport: Node, event: InputEvent) -> void:
	if not enabled:
		return

	var dragging_object := get_tree().get_first_node_in_group("dragging")
	
	if not dragging and dragging_object:
		return
	
	if not dragging and event.is_action_pressed("select"):
		_start_dragging()
	
