@tool
class_name Unit
extends Area2D

@export var stats: UnitStats : set = set_stats

@onready var skin: Sprite2D = $Visuals/Skin
@onready var health_bar: ProgressBar = $HealthBar
@onready var mana_bar: ProgressBar = $ManaBar
@onready var rarity_outline: Node = $OutlineHighlighter

@onready var drag_and_drop: DragAndDrop = $DragAndDrop
@onready var velocity_based_rotation: VelocityBasedRotation = $VelocityBasedRotation
@onready var outline_highlighter: OutlineHighlighter = $OutlineHighlighter

func _ready() -> void:
	if not Engine.is_editor_hint():
		drag_and_drop.drag_started.connect(_on_drag_started)
		drag_and_drop.drag_canceled.connect(_on_drag_canceled)
		drag_and_drop.dropped.connect(_on_dropped)
		
## Bat vien highlight (hover/chon/keo) — uy thac sang OutlineHighlighter.
func highlight() -> void:
	if rarity_outline != null and rarity_outline.has_method("highlight"):
		rarity_outline.highlight()

## Tat highlight, tra ve vien rarity.
func clear_highlight() -> void:
	if rarity_outline != null and rarity_outline.has_method("clear_highlight"):
		rarity_outline.clear_highlight()


func set_stats(value: UnitStats) -> void:
	stats = value

	if value == null:
		return

	if not is_node_ready():
		await ready

	# Nạp ảnh sprite sheet từ skin_path trong stats.
	# SpriteAnimator (gắn ở Skin) tự cắt frame theo hàng, không cần tọa độ atlas.
	if value.skin_path != "" and ResourceLoader.exists(value.skin_path):
		skin.texture = load(value.skin_path)

	# Viền tự theo rarity trong stats (không cần chọn tay).
	if is_node_ready() and rarity_outline != null and rarity_outline.has_method("apply_stats"):
		rarity_outline.apply_stats(value)


func _on_mouse_entered() -> void:
	if drag_and_drop.dragging:
		return
	# Hover: sang theo mau rarity (boost manh). Chua co vien thi tu dung rarity.
	outline_highlighter.highlight()
	z_index = 1

func _on_mouse_exited() -> void:
	if drag_and_drop.dragging:
		return
	# Chuot ra: tat han vien.
	outline_highlighter.clear_highlight()
	z_index = 0

## Noi duy nhat tra unit ve cho cu sau khi keo (huy hoac de len unit khac).
## DragAndDrop chi bao signal, khong tu doi vi tri de tranh set 2 lan.
func reset_after_dragging(starting_position: Vector2) -> void:
	velocity_based_rotation.enabled = false
	global_position = starting_position
	clear_highlight()

## Bench (nếu scene có) — nơi quân xếp theo ô.
func _get_bench() -> Node:
	return get_tree().get_first_node_in_group("bench")

func _on_drag_started() -> void:
	highlight()
	velocity_based_rotation.enabled = true
	var bench := _get_bench()
	if bench:
		bench.free_slot_for(self)

func _on_drag_canceled(starting_position: Vector2) -> void:
	reset_after_dragging(starting_position)

func _on_dropped(starting_position: Vector2) -> void:
	velocity_based_rotation.enabled = false
	clear_highlight()
	# Thả vào BENCH -> snap về ô trống gần nhất; ngoài bench -> để tự do.
	var bench := _get_bench()
	if bench:
		global_position = bench.place_request(self, global_position, starting_position)
