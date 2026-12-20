@tool
class_name Unit
extends Area2D

## Chỉ số của unit (loại tướng + cấp sao hiện tại).
@export var stats: UnitStats : set = set_stats

@onready var skin: UnitSkin = $Visuals/Skin
@onready var health_bar: ProgressBar = $HealthBar
@onready var mana_bar: ProgressBar = $ManaBar
@onready var rarity_outline: Node = $OutlineHighlighter

@onready var drag_and_drop: DragAndDrop = $DragAndDrop
@onready var velocity_based_rotation: VelocityBasedRotation = $VelocityBasedRotation
@onready var outline_highlighter: OutlineHighlighter = $OutlineHighlighter

## Tween đang trượt (xem glide_to).
var _glide_tween: Tween
var _gliding := false
var _glide_from := Vector2.ZERO
var _glide_to_pos := Vector2.ZERO
var _glide_arc := 0.0
## Đang hover / đang kéo -> vẽ nổi lên trên cùng (xem refresh_draw_order).
var _z_lifted := false

## Xếp lớp vẽ (2.5D) theo hàng: unit ở hàng dưới (y lớn hơn) phải vẽ đè lên unit hàng trên.
## Không có cái này thì unit đặt sau đè lên unit hàng dưới, và thanh HP/mana của unit hàng dưới tràn lên đè sprite của unit hàng trên.
## Các khoảng z_index đang dùng trong arena (Node2D lẫn Control đều tính z_index):
##   -2000: sân arena (BakedGround trong arena.tscn); -1000..-1: unit tính theo y (Z_SORT_BASE + y);
##   0: viền ô/viền khu/weather overlay; 99: unit đang hover/đang kéo -> luôn nổi lên trên.
const Z_SORT_BASE := -1000
const Z_LIFT := 99

## Áp lớp vẽ và stats ban đầu.
func _ready() -> void:
	refresh_draw_order()
	_apply_stats(stats)
	if not Engine.is_editor_hint():
		drag_and_drop.drag_started.connect(_on_drag_started)
		drag_and_drop.drag_canceled.connect(_on_drag_canceled)
		# `dropped`: chỉ dọn dẹp hình ảnh; vị trí do UnitMover lo.
		drag_and_drop.dropped.connect(_on_dropped)

## Cập nhật lớp vẽ theo vị trí hiện tại. Gọi mỗi khi unit đổi chỗ (glide_to tự gọi; UnitSpawner đặt unit qua glide_to nên cũng được cập nhật).
func refresh_draw_order() -> void:
	if _z_lifted:
		z_index = Z_LIFT
		return
	z_index = clampi(Z_SORT_BASE + roundi(global_position.y), Z_SORT_BASE, -1)


## Đưa unit về trạng thái "sạch" để trả về pool rồi lấy ra dùng lại (xem unit_pool.gd). Không đổi stats/skin — pool lo phần đó.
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


## Bật/tắt "nổi lên trên cùng" (hover / đang kéo). Tắt = trả về lớp theo hàng.
func _set_z_lifted(value: bool) -> void:
	_z_lifted = value
	refresh_draw_order()

		
## Bật viền highlight (hover/chọn/kéo) — uỷ thác sang OutlineHighlighter.
func highlight() -> void:
	if rarity_outline != null and rarity_outline.has_method("highlight"):
		rarity_outline.highlight()

## Tắt highlight, trả về viền rarity.
func clear_highlight() -> void:
	if rarity_outline != null and rarity_outline.has_method("clear_highlight"):
		rarity_outline.clear_highlight()


## Đặt stats cho unit rồi áp lên hình ảnh.
func set_stats(value: UnitStats) -> void:
	stats = value
	_apply_stats(value)


## Áp stats khi node đã ready. Setter có thể được gọi trước lúc add_child() (scene/Inspector); khi đó _ready() sẽ áp lại một lần, không dùng await.
func _apply_stats(value: UnitStats) -> void:
	if value == null or not is_node_ready():
		return

	# Nạp ảnh sprite sheet từ skin_path trong stats.
	# SpriteAnimator (gắn ở Skin) tự cắt frame theo hàng, không cần toạ độ atlas.
	if is_instance_valid(skin) and value.skin_path != "" and ResourceLoader.exists(value.skin_path):
		skin.texture = load(value.skin_path)
		# Đổi sheet -> phải theo lại đồng hồ animation của sheet đó (xem skin.gd).
		skin.rebind()

	# Viền tự theo rarity trong stats (không cần chọn tay).
	if is_instance_valid(rarity_outline) and rarity_outline.has_method("apply_stats"):
		rarity_outline.apply_stats(value)


## Hover vào unit: nổi lên và sáng viền theo rarity.
func _on_mouse_entered() -> void:
	if drag_and_drop.dragging:
		return
	# Hover: sáng theo màu rarity (boost mạnh) + nổi lên trên các unit khác.
	outline_highlighter.highlight()
	_set_z_lifted(true)

## Chuột ra khỏi unit: tắt nổi và viền.
func _on_mouse_exited() -> void:
	if drag_and_drop.dragging:
		return
	# Chuột ra: tắt hẳn viền, trả lớp về theo hàng.
	outline_highlighter.clear_highlight()
	_set_z_lifted(false)

## Trượt tới `target` trong `duration` giây, nhấc lên `arc` px giữa đường (0 = bay thẳng).
## Bật VelocityBasedRotation trong lúc bay -> nhân vật nghiêng theo hướng đi (giống lúc kéo), hết bay thì để nghiêng tự về 0 rồi mới tắt (tắt ngay sẽ giật góc). duration <= 0 -> nhảy tức thì như cũ.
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


## Nội suy vị trí trượt theo tiến độ t (kèm nhấc parabol ở giữa đường).
func _apply_glide(t: float) -> void:
	var pos := _glide_from.lerp(_glide_to_pos, t)
	# Cung parabol: cao nhất ở giữa đường -> cảm giác nhấc lên rồi rơi xuống.
	pos.y -= _glide_arc * 4.0 * t * (1.0 - t)
	global_position = pos
	refresh_draw_order()


## Trượt xong: cho độ nghiêng tự về 0.
func _on_glide_finished() -> void:
	_gliding = false
	_settle_tilt()


## Chờ độ nghiêng tự về 0 rồi mới tắt (tắt ngay sẽ giật góc về 0).
func _settle_tilt() -> void:
	var wait := maxf(velocity_based_rotation.smooth_time * 2.0, 0.1)
	await get_tree().create_timer(wait).timeout
	if not _gliding and not drag_and_drop.dragging:
		velocity_based_rotation.enabled = false


## Dọn dẹp hình ảnh sau khi kéo (huỷ hoặc thả). Không đổi vị trí — vị trí do UnitMover quyết định (có thể trượt cho mượt).
func _clear_drag_visuals() -> void:
	velocity_based_rotation.enabled = false
	clear_highlight()
	_set_z_lifted(false)

## Bắt đầu kéo: bật highlight và nổi lên trên cùng.
func _on_drag_started() -> void:
	highlight()
	_set_z_lifted(true)
	velocity_based_rotation.enabled = true

## Huỷ kéo: dọn hình ảnh kéo.
func _on_drag_canceled(_starting_position: Vector2) -> void:
	_clear_drag_visuals()

## Thả xong: chỉ dọn dẹp hình ảnh; UnitMover lo vị trí (snap / đổi chỗ / trượt).
func _on_dropped(_starting_position: Vector2) -> void:
	_clear_drag_visuals()
