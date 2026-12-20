class_name ArenaCamera
extends Camera2D
## Camera cho arena: WASD/mũi tên hoặc giữ chuột giữa để di chuyển,
## lăn chuột để zoom (giữ điểm dưới chuột). Có smoothing nên mượt.

## Tốc độ di chuyển camera bằng phím (pixel/giây).
@export var pan_speed := 600.0
## Mức zoom tối thiểu.
@export var min_zoom := 0.5
## Mức zoom tối đa.
@export var max_zoom := 2.5
## true = tự nâng min_zoom sao cho view không bao giờ rộng hơn arena
## (+ padding). Tắt nếu muốn zoom out thấy toàn cảnh + vùng ngoài.
@export var fit_zoom_to_arena := true
## Khoảng đệm (px world) quanh arena khi fit zoom. 0 = vừa khít.
@export var fit_padding := 0.0
## Bước zoom mỗi nấc lăn chuột (hệ số nhân).
@export var zoom_step := 0.12
## Độ mượt khi zoom tới mức đích.
@export var zoom_smooth := 10.0
## Nút chuột giữ để kéo camera.
@export var drag_button := MOUSE_BUTTON_MIDDLE
## Giới hạn camera trong vùng arena (tọa độ world). Mặc định = full Background 1088x736.
@export var limit_rect := Rect2(0, 0, 1088, 736)
## true = cho phép thấy ngoài limit khi zoom out quá rộng (view lớn hơn cả arena)
## (chỉ có tác dụng khi fit_zoom_to_arena = false)
@export var allow_overscroll := true
var _target_zoom := Vector2.ONE
var _dragging := false

## Bật camera hiện tại và smoothing vị trí.
func _ready() -> void:
	make_current()
	position_smoothing_enabled = true
	position_smoothing_speed = 8.0
	drag_horizontal_enabled = false
	drag_vertical_enabled = false
	_target_zoom = zoom

## Phím/mũi tên di chuyển, chuột giữa kéo, lăn chuột zoom giữ điểm dưới chuột.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_by(zoom_step)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_by(-zoom_step)
		elif mb.button_index == drag_button:
			_dragging = mb.pressed
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		position = _clamp_to_arena(position - mm.relative / zoom.x)

## Zoom thêm một bước, giữ nguyên điểm world dưới con chuột.
func _zoom_by(amount: float) -> void:
	var before := get_global_mouse_position()
	var lo := _effective_min_zoom()
	_target_zoom = (zoom + Vector2(amount, amount)).clamp(
		Vector2(lo, lo), Vector2(max_zoom, max_zoom))
	zoom = _target_zoom
	# Giữ nguyên điểm world dưới con chuột khi zoom
	position += before - get_global_mouse_position()
	position = _clamp_to_arena(position)

## Di chuyển camera theo phím và zoom mượt về mức đích.
func _process(delta: float) -> void:
	var dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if dir == Vector2.ZERO:
		dir = Vector2(
			float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
			float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
		)
	if dir != Vector2.ZERO:
		position = _clamp_to_arena(position + dir.normalized() * pan_speed * delta / zoom.x)
	# Zoom mượt về target (khi dùng wheel đã set trực tiếp, dòng này giữ mượt khi đổi code)
	if zoom != _target_zoom:
		zoom = zoom.lerp(_target_zoom, 1.0 - exp(-zoom_smooth * delta))
		position = _clamp_to_arena(position)

## Zoom nhỏ nhất cho phép: max(min_zoom, mức view vừa khít arena + padding).
## Với arena 1088x736, viewport 1080x720, padding 0 -> min ~1.022 (trục Y).
func _effective_min_zoom() -> float:
	if not fit_zoom_to_arena:
		return min_zoom
	var view := get_viewport_rect().size
	if view.x <= 0.0 or view.y <= 0.0:
		return min_zoom
	var need := maxf(
		view.x / maxf(limit_rect.size.x + fit_padding * 2.0, 1.0),
		view.y / maxf(limit_rect.size.y + fit_padding * 2.0, 1.0))
	return maxf(min_zoom, need)
## Nửa kích thước view = viewport/(2*zoom); kẹp tâm camera sao cho
## 4 mép view không lọt ra ngoài. Nếu view rộng hơn cả limit
## (zoom out quá xa) thì khóa tâm ở giữa (hoặc thả nếu allow_overscroll).
func _clamp_to_arena(p: Vector2) -> Vector2:
	var view := get_viewport_rect().size
	var half := view * 0.5 / zoom.x
	var cx := _clamp_axis(p.x, limit_rect.position.x, limit_rect.end.x, half.x)
	var cy := _clamp_axis(p.y, limit_rect.position.y, limit_rect.end.y, half.y)
	return Vector2(cx, cy)

## Kẹp một trục tâm camera trong giới hạn, trừ khi cho phép overscroll.
func _clamp_axis(c: float, lo: float, hi: float, half: float) -> float:
	# Chỉ thả khi view rộng hơn HẲN arena (cộng epsilon chống float làm tròn).
	# Trường hợp view vừa khít (= nhau) thì kẹp tâm về giữa -> không hở mép.
	if half * 2.0 > hi - lo + 1.0:
		# View rộng hơn cả arena: khóa giữa, trừ khi cho overscroll
		if allow_overscroll:
			return c
		return (lo + hi) * 0.5
	if half * 2.0 >= hi - lo:
		return (lo + hi) * 0.5
	return clampf(c, lo + half, hi - half)
