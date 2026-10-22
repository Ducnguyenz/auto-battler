@tool
class_name Unit
extends Area2D

@export var stats: UnitStats : set = set_stats

@onready var skin: UnitSkin = $Visuals/Skin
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
## Dang hover / dang keo -> ve noi len tren cung (xem refresh_draw_order).
var _z_lifted := false

## Xep lop ve (2.5D) theo HANG: unit o hang DUOI (y lon hon) phai ve DE LEN unit
## hang tren. Khong co cai nay thi unit dat sau de len unit hang duoi, va thanh
## HP/mana cua unit hang duoi tran len de len sprite cua unit hang tren.
##
## Cac khoang z_index dang dung trong arena (Node2D lan Control deu tinh z_index):
##   -2000      : san arena (BakedGround trong arena.tscn)
##   -1000..-1  : unit, tinh theo y (Z_SORT_BASE + y)
##    0         : vien o (TileHighlighter) / vien khu (AreaBorder) / weather overlay
##    99        : unit dang hover hoac dang keo -> luon noi len tren
const Z_SORT_BASE := -1000
const Z_LIFT := 99

func _ready() -> void:
	refresh_draw_order()
	_apply_stats(stats)
	if not Engine.is_editor_hint():
		drag_and_drop.drag_started.connect(_on_drag_started)
		drag_and_drop.drag_canceled.connect(_on_drag_canceled)
		# `dropped`: chi don dep hinh anh; VI TRI do UnitMover lo (custom_nodes/unit_mover.gd).
		drag_and_drop.dropped.connect(_on_dropped)

## Cap nhat lop ve theo vi tri hien tai. Goi moi khi unit doi cho
## (glide_to tu goi; UnitSpawner dat unit qua glide_to nen cung duoc cap nhat).
func refresh_draw_order() -> void:
	if _z_lifted:
		z_index = Z_LIFT
		return
	z_index = clampi(Z_SORT_BASE + roundi(global_position.y), Z_SORT_BASE, -1)


## Dua unit ve trang thai "sach" de tra ve pool roi lay ra dung lai
## (xem components/unit_pool.gd). KHONG doi stats/skin — pool lo phan do.
func reset_state() -> void:
	if _glide_tween and _glide_tween.is_valid():
		_glide_tween.kill()
	_glide_tween = null
	_gliding = false
	_glide_arc = 0.0
	drag_and_drop.reset_state()
	velocity_based_rotation.enabled = false   # setter tu tra goc nghieng ve 0
	clear_highlight()
	_set_z_lifted(false)


## Bat/tat "noi len tren cung" (hover / dang keo). Tat = tra ve lop theo hang.
func _set_z_lifted(value: bool) -> void:
	_z_lifted = value
	refresh_draw_order()

		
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
	_apply_stats(value)


## Ap stats khi node da ready. Setter co the duoc goi truoc luc add_child()
## (scene/Inspector); khi do _ready() se ap lai mot lan, khong dung await.
func _apply_stats(value: UnitStats) -> void:
	if value == null or not is_node_ready():
		return

	# Nap anh sprite sheet tu skin_path trong stats.
	# SpriteAnimator (gan o Skin) tu cat frame theo hang, khong can toa do atlas.
	if is_instance_valid(skin) and value.skin_path != "" and ResourceLoader.exists(value.skin_path):
		skin.texture = load(value.skin_path)
		# Doi sheet -> phai theo lai dong ho animation cua sheet do (xem skin.gd).
		skin.rebind()

	# Vien tu theo rarity trong stats (khong can chon tay).
	if is_instance_valid(rarity_outline) and rarity_outline.has_method("apply_stats"):
		rarity_outline.apply_stats(value)


func _on_mouse_entered() -> void:
	if drag_and_drop.dragging:
		return
	# Hover: sang theo mau rarity (boost manh) + noi len tren cac unit khac.
	outline_highlighter.highlight()
	_set_z_lifted(true)

func _on_mouse_exited() -> void:
	if drag_and_drop.dragging:
		return
	# Chuot ra: tat han vien, tra lop ve theo hang.
	outline_highlighter.clear_highlight()
	_set_z_lifted(false)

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
		refresh_draw_order()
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
	refresh_draw_order()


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
	_set_z_lifted(false)

func _on_drag_started() -> void:
	highlight()
	_set_z_lifted(true)
	velocity_based_rotation.enabled = true

func _on_drag_canceled(_starting_position: Vector2) -> void:
	_clear_drag_visuals()

## Tha xong: chi don dep hinh anh; UnitMover lo vi tri (snap / doi cho / truot).
func _on_dropped(_starting_position: Vector2) -> void:
	_clear_drag_visuals()
