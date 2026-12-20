class_name DragAndDrop
extends Node
## Chỉ lo việc kéo: bật/tắt, đi theo chuột, báo signal. Không tự quyết định thả ở đâu — tất cả nằm ở UnitMover để đổi chỗ (swap) được.
## Signal: drag_started (bắt đầu kéo), dropped(starting_position) (thả), drag_canceled(starting_position) (huỷ bằng Esc).

signal drag_canceled(starting_position: Vector2)
signal drag_started
signal dropped(starting_position: Vector2)

## Bật/tắt kéo-thả.
@export var enabled: bool = true
## Node đích nhận kéo-thả (thường là unit). Bắt buộc có.
@export var target: Area2D

var starting_position: Vector2
var offset := Vector2.ZERO
var dragging := false


## Nối tín hiệu chuột của target để bắt đầu kéo.
func _ready() -> void:
	assert(target, "No target set for DragAndDrop Component!")
	target.input_event.connect(_on_target_input_event.unbind(1))


## Khi đang kéo: di chuyển target theo chuột cộng độ lệch ban đầu.
func _process(_delta: float) -> void:
	if dragging and target:
		target.global_position = target.get_global_mouse_position() + offset

## Đang kéo thì bắt phím huỷ kéo.
func _input(event: InputEvent) -> void:
	if dragging and event.is_action_pressed("cancel_drag"):
		_cancel_dragging()
	elif dragging and event.is_action_released("select"):
		_drop()

## Kết thúc kéo mà không phát signal (xử lý nội bộ).
func _end_dragging() -> void:
	dragging = false
	target.remove_from_group("dragging")
	target.z_index = 0


## Huỷ kéo và báo signal drag_canceled.
func _cancel_dragging() -> void:
	_end_dragging()
	drag_canceled.emit(starting_position)


## Bắt đầu kéo: ghi vị trí xuất phát và độ lệch chuột.
func _start_dragging() -> void:
	dragging = true
	starting_position = target.global_position
	target.add_to_group("dragging")
	target.z_index = 99
	offset = target.global_position - target.get_global_mouse_position()
	drag_started.emit()


## Thả target và báo signal dropped (UnitMover quyết định snap/đổi chỗ/trả về).
func _drop() -> void:
	# Chỉ báo "thả". UnitMover quyết định: snap vào ô / đổi chỗ / trả về chỗ cũ.
	_end_dragging()
	dropped.emit(starting_position)


## Đưa về trạng thái "không kéo", không phát signal. Dùng khi unit bị thu hồi về pool để lần lấy ra sau sạch sẽ.
func reset_state() -> void:
	dragging = false
	offset = Vector2.ZERO
	starting_position = Vector2.ZERO
	if target:
		target.remove_from_group("dragging")


## Nhận chuột trái trên target để bắt đầu kéo.
func _on_target_input_event(_viewport: Node, event: InputEvent) -> void:
	if not enabled:
		return

	var dragging_object := get_tree().get_first_node_in_group("dragging")

	if not dragging and dragging_object:
		return

	if not dragging and event.is_action_pressed("select"):
		_start_dragging()
