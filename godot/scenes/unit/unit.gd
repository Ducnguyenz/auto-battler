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

## Tween dang truot (xem glide_to).
var _glide_tween: Tween
var _gliding := false
var _glide_from := Vector2.ZERO
var _glide_to_pos := Vector2.ZERO
var _glide_arc := 0.0

func _ready() -> void:
	if not Engine.is_editor_hint():
		drag_and_drop.drag_started.connect(_on_drag_started)
		drag_and_drop.drag_canceled.connect(_on_drag_canceled)
		# `dropped`: chi don dep hinh anh; VI TRI do UnitMover lo (components/unit_mover.gd).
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

## Truot toi `target` trong `duration` giay, nhac len `arc` px giua duong (0 = bay thang).
## Bat VelocityBasedRotation trong luc bay -> nhan vat nghieng theo huong di (giong
## luc keo), het bay thi de nghieng tu ve 0 roi moi tat (tat ngay se giat goc).
## duration <= 0 -> nhay tuc thi nhu cu.
func glide_to(target: Vector2, duration: float, arc: float) -> void:
	if _glide_tween and _glide_tween.is_valid():
		_glide_tween.kill()

	if duration <= 0.0:
		_gliding = false
		global_position = target
		velocity_based_rotation.enabled = false
		return

	_glide_from = global_position
	_glide_to_pos = target
	_glide_arc = arc
	_gliding = true
	velocity_based_rotation.enabled = true
	_glide_tween = create_tween()
	_glide_tween.tween_method(_apply_glide, 0.0, 1.0, duration)
	_glide_tween.finished.connect(_on_glide_finished)


func _apply_glide(t: float) -> void:
	var pos := _glide_from.lerp(_glide_to_pos, t)
	# Cung parabol: cao nhat o giua duong -> cam giac nhac len roi roi xuong.
	pos.y -= _glide_arc * 4.0 * t * (1.0 - t)
	global_position = pos


func _on_glide_finished() -> void:
	_gliding = false
	_settle_tilt()


## Cho nghien tu ve 0 roi moi tat (tat ngay se giat goc ve 0).
func _settle_tilt() -> void:
	var wait := maxf(velocity_based_rotation.smooth_time * 2.0, 0.1)
	await get_tree().create_timer(wait).timeout
	if not _gliding and not drag_and_drop.dragging:
		velocity_based_rotation.enabled = false


## Don dep hinh anh sau khi keo (huy hoac tha). KHONG doi vi tri —
## vi tri do UnitMover quyet dinh (co the truot cho muot).
func _clear_drag_visuals() -> void:
	velocity_based_rotation.enabled = false
	clear_highlight()

func _on_drag_started() -> void:
	highlight()
	velocity_based_rotation.enabled = true

func _on_drag_canceled(_starting_position: Vector2) -> void:
	_clear_drag_visuals()

## Tha xong: chi don dep hinh anh; UnitMover lo vi tri (snap / doi cho / truot).
func _on_dropped(_starting_position: Vector2) -> void:
	_clear_drag_visuals()
