class_name VelocityBasedRotation
extends Node
## Nghiêng nhân vật theo tốc độ di chuyển ngang (Godot 4.x).
## Cách dùng: thêm node này làm con của Unit, kéo node cần nghiêng vào `target`.
## Nên nghiêng node pivot nằm ở chân nhân vật, không nghiêng thẳng Sprite2D đã bị nâng lên trên, vì nó sẽ xoay quanh tâm sprite làm đầu bị văng.

## Bật/tắt nghiêng theo tốc độ.
@export var enabled := true:
	set(value):
		enabled = value
		_reset_state()
		if target and not enabled:
			target.rotation = 0.0
## Node cần nghiêng (thường là pivot ở chân nhân vật).
@export var target: Node2D

@export_group("Tilt")
## Góc nghiêng tối đa (độ) khi chạy hết tốc độ.
@export_range(0.0, 360.0, 0.5, "suffix:deg") var max_tilt := 18.0
## Tốc độ (pixel/giây) để đạt góc nghiêng tối đa. Đặt gần tốc độ kéo/chạy của unit.
@export var full_tilt_speed := 1500.0
## Chạy chậm hơn mức này (pixel/giây) thì không nghiêng. Chống rung khi đứng yên.
@export var deadzone_speed := 60.0
## Đảo chiều nghiêng (nếu thấy ngả ra sau thay vì ngả tới trước).
@export var invert := false

@export_group("Smoothing")
## Thời gian để chạm góc mục tiêu. Nhỏ = nhạy, lớn = mượt và chậm hơn.
@export_range(0.03, 1.0, 0.01, "suffix:s") var smooth_time := 0.12

@export_group("Size Compensation")
## Khoảng cách (pixel, đã nhân scale) từ điểm xoay tới đỉnh đầu.
## 0 = tự ước lượng nếu target là Sprite2D (nửa chiều cao × scale), không thì không bù.
@export var head_distance := 0.0
## Khoảng cách chuẩn của unit "đẹp" (ví dụ sprite 32x32 -> 16). Unit cao hơn sẽ nghiêng ít lại.
@export var reference_distance := 16.0
## Giới hạn dưới của hệ số bù, tránh góc quá lớn.
@export var min_compensation := 0.35
## Giới hạn trên của hệ số bù, tránh góc quá nhỏ.
@export var max_compensation := 1.5

var _last_position := Vector2.ZERO
var _has_last := false
var _tilt := 0.0  # góc hiện tại (radian)
var _tilt_velocity := 0.0

## Tự lấy node cha làm target nếu chưa gán.
func _ready() -> void:
	if target == null:
		target = get_parent() as Node2D
	_reset_state()

## Mỗi frame: tính tốc độ ngang, góc nghiêng đích và làm mượt góc hiện tại.
func _process(delta: float) -> void:
	if not enabled or target == null or delta <= 0.0:
		return

	var pos := target.global_position
	if not _has_last:
		_last_position = pos
		_has_last = true
		return

	var velocity := (pos - _last_position) / delta  # pixel/giay, khong phu thuoc FPS
	_last_position = pos

	# Dịch chuyển tức thời (teleport, spawn): bỏ qua frame này để không giật.
	# Ngưỡng cao (50x) vì kéo chuột có thể đạt vài nghìn px/s.
	if velocity.length() > full_tilt_speed * 50.0:
		return

	# 0..1 theo tốc độ, có deadzone, mềm ở hai đầu; mang dấu hướng chạy.
	var strength := smoothstep(deadzone_speed, maxf(full_tilt_speed, deadzone_speed + 1.0), absf(velocity.x))
	var desired := signf(velocity.x) * strength
	if invert:
		desired = -desired
	desired *= deg_to_rad(max_tilt) * _get_compensation()

	_tilt = _smooth_damp(_tilt, desired, delta)
	target.rotation = _tilt

## Lò xo giảm chấn tới hạn: mượt, không vượt quá (không lắc đu đưa), mọi FPS đều giống nhau.
func _smooth_damp(current: float, goal: float, delta: float) -> float:
	var omega := 2.0 / maxf(smooth_time, 0.001)
	var x := omega * delta
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := current - goal
	var temp := (_tilt_velocity + omega * change) * delta
	_tilt_velocity = (_tilt_velocity - omega * temp) * e
	return goal + (change + temp) * e

## Hệ số bù góc nghiêng theo khoảng cách từ điểm xoay tới đỉnh đầu.
func _get_compensation() -> float:
	var dist := head_distance
	if dist <= 0.0 and target is Sprite2D:
		var spr := target as Sprite2D
		if spr.texture:
			var h := spr.region_rect.size.y if spr.region_enabled else float(spr.texture.get_height()) / maxi(spr.vframes, 1)
			dist = h * 0.5 * absf(spr.global_scale.y)
	if dist <= 0.0:
		return 1.0
	return clampf(reference_distance / dist, min_compensation, max_compensation)

## Xoá trạng thái theo dõi vị trí và đưa góc nghiêng về 0.
func _reset_state() -> void:
	_has_last = false
	_tilt = 0.0
	_tilt_velocity = 0.0
