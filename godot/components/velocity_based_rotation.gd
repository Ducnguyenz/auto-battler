class_name VelocityBasedRotation
extends Node
## Nghieng nhan vat theo toc do di chuyen ngang (Godot 4.x).
## Cach dung: them node nay lam con cua Unit, keo node can nghieng vao `target`.
## Nen nghieng node PIVOT nam o CHAN nhan vat, khong nghieng thang Sprite2D
## da bi nang len tren, vi no se xoay quanh tam sprite lam dau bi vang.

@export var enabled := true:
	set(value):
		enabled = value
		_reset_state()
		if target and not enabled:
			target.rotation = 0.0
@export var target: Node2D

@export_group("Tilt")
## Goc nghieng toi da (do) khi chay het toc do.
@export_range(0.0, 360.0, 0.5, "suffix:deg") var max_tilt := 18.0
## Toc do (pixel/giay) de dat nghieng toi da. Dat gan toc do keo/chay cua unit.
@export var full_tilt_speed := 1500.0
## Chay cham hon muc nay (pixel/giay) thi khong nghieng. Chong rung khi dung yen.
@export var deadzone_speed := 60.0
## Dao chieu nghieng (neu thay nga ra sau thay vi nga toi truoc).
@export var invert := false

@export_group("Smoothing")
## Thoi gian de cham goc muc tieu. Nho = nhay, lon = muot va cham hon.
@export_range(0.03, 1.0, 0.01, "suffix:s") var smooth_time := 0.12

@export_group("Size Compensation")
## Khoang cach (pixel, da nhan scale) tu diem xoay toi dinh dau.
## 0 = tu uoc luong neu target la Sprite2D (nua chieu cao * scale), neu khong thi khong bu.
@export var head_distance := 0.0
## Khoang cach chuan cua unit "dep" (vd sprite 32x32 -> 16). Unit cao hon se nghieng it lai.
@export var reference_distance := 16.0
## Gioi han he so bu, tranh goc qua nho hoac qua lon.
@export var min_compensation := 0.35
@export var max_compensation := 1.5

var _last_position := Vector2.ZERO
var _has_last := false
var _tilt := 0.0  # goc hien tai (radian)
var _tilt_velocity := 0.0

func _ready() -> void:
	if target == null:
		target = get_parent() as Node2D
	_reset_state()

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

	# Dich chuyen tuc thoi (teleport, spawn): bo qua frame nay de khong giat.
	# Nguong cao (50x) vi keo chuot co the dat vai nghin px/s.
	if velocity.length() > full_tilt_speed * 50.0:
		return

	# 0..1 theo toc do, co deadzone, mem o hai dau; mang dau huong chay.
	var strength := smoothstep(deadzone_speed, maxf(full_tilt_speed, deadzone_speed + 1.0), absf(velocity.x))
	var desired := signf(velocity.x) * strength
	if invert:
		desired = -desired
	desired *= deg_to_rad(max_tilt) * _get_compensation()

	_tilt = _smooth_damp(_tilt, desired, delta)
	target.rotation = _tilt

## Lo xo giam chan toi han: muot, khong vuot qua (khong lac dung dua), moi FPS deu giong nhau.
func _smooth_damp(current: float, goal: float, delta: float) -> float:
	var omega := 2.0 / maxf(smooth_time, 0.001)
	var x := omega * delta
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := current - goal
	var temp := (_tilt_velocity + omega * change) * delta
	_tilt_velocity = (_tilt_velocity - omega * temp) * e
	return goal + (change + temp) * e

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

func _reset_state() -> void:
	_has_last = false
	_tilt = 0.0
	_tilt_velocity = 0.0
