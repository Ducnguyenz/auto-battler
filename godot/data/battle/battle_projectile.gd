class_name BattleProjectile
extends RefCounted
## Dữ liệu một viên đạn đang bay — không phải node, không có _process riêng.
## BattleSim tick tất cả, BattleField vẽ bằng MultiMesh.
## Điểm đến `to_pos` chốt lúc bắn (không homing); tới nơi mà target còn sống thì trúng, target đã chết/không còn hợp lệ thì trượt.
## Đạn kỹ năng: `pierce` xuyên qua mọi địch trên đoạn bay (mỗi unit một lần);
## `set_hold()` giữ cầu của ORB_VOLLEY đứng yên quanh người bắn một lúc rồi mới bay.

var id := 0
## Người bắn / target. Target có thể đã chết hoặc bị gỡ khỏi trận khi đạn tới nơi.
var source: BattleUnitData
var target: BattleUnitData
var team: UnitStats.Team = UnitStats.Team.PLAYER

var from_pos := Vector2.ZERO
## Điểm nhắm, chốt lúc bắn (pixel thế giới).
var to_pos := Vector2.ZERO
var pos := Vector2.ZERO
var dir := Vector2.RIGHT
var distance := 0.0
var traveled := 0.0
## Pixel/giây (đã đổi từ ô/giây bằng cell_size lúc bắn).
var speed := 0.0
var damage := 0.0

## Hình ảnh: lấy từ UnitStats.get_projectile_* (arrow / orb / texture riêng).
var texture: Texture2D
## Hướng góc của texture so với hướng bay (radian). Mũi tên 28.png chỉ vẽ chéo lên phải nên = -45 độ; orb tròn nên = 0.
var angle_offset := 0.0
var rotates := true
var visual_scale := 1.0

## Đã trúng target (chỉ để test/log).
var hit := false

## Tốc độ tự xoay quanh tâm (radian/giây). Dùng cho phi tiêu Ninja (Shuriken).
var spin_speed := 0.0
var current_spin := 0.0

## ---- Đạn của kỹ năng -------------------------------------------------------
## true = đạn xuyên qua mọi địch trên đường bay (không dừng ở target đầu tiên).
var pierce := false
## Id các unit đã bị viên đạn này trừ HP (mỗi unit chỉ trúng một lần).
var hit_ids := {}
## Số địch tối đa bị xuyên qua. 0 = không giới hạn.
var max_targets := 0
## Bán kính chạm khi bay qua một unit (pixel).
var hit_radius := 13.0
## true = đạn do kỹ năng bắn ra (chỉ để phân biệt trong log/test).
var skill := false
## Tên kiểu kỹ năng để ghi log (ví dụ "PIERCING_ARROW"); rỗng = đạn thường.
var style_name := ""
## Vị trí ở đầu tick trước (để kiểm tra va chạm theo đoạn thẳng khi xuyên).
var prev_pos := Vector2.ZERO

## Các cầu của ORB_VOLLEY được triệu hồi đứng yên quanh người bắn `launch_delay` giây rồi mới bay.
## Trong lúc giữ, pos = hold_center + bán kính × (cos, sin).
var launch_delay := 0.0
var hold_center := Vector2.ZERO
var hold_radius := 0.0
var hold_angle := 0.0


## Khởi tạo viên đạn từ người bắn tới điểm nhắm đã chốt.
func setup(p_id: int, p_source: BattleUnitData, p_target: BattleUnitData,
		p_team: UnitStats.Team, p_from: Vector2, p_to: Vector2,
		p_speed_px: float, p_damage: float) -> void:
	id = p_id
	source = p_source
	target = p_target
	team = p_team
	from_pos = p_from
	to_pos = p_to
	pos = p_from
	var delta := to_pos - from_pos
	distance = delta.length()
	if distance < 0.0001:
		dir = Vector2.RIGHT
		distance = 0.0
	else:
		dir = delta / distance
	speed = maxf(p_speed_px, 1.0)
	damage = p_damage
	hit = false
	traveled = 0.0
	pierce = false
	hit_ids.clear()
	max_targets = 0
	hit_radius = 13.0
	skill = false
	style_name = ""
	prev_pos = p_from
	launch_delay = 0.0
	hold_center = Vector2.ZERO
	hold_radius = 0.0
	hold_angle = 0.0


## Đặt viên đạn đứng yên quanh `center` (góc `angle`, bán kính `radius`) trong `delay` giây
## rồi mới bay tới `to_pos` (đã chốt lúc tạo). Không xoay.
func set_hold(center: Vector2, radius: float, angle: float,
		delay: float) -> void:
	hold_center = center
	hold_radius = maxf(radius, 0.0)
	hold_angle = angle
	launch_delay = maxf(delay, 0.0)
	pos = hold_center + Vector2.from_angle(hold_angle) * hold_radius


## Đạn đang được giữ quanh người bắn (chưa bay).
func is_held() -> bool:
	return launch_delay > 0.0


## Chuyển từ vị trí hiện tại (`pos`, cuối vòng xoay) tới `to_pos` đã chốt.
func _begin_flight() -> void:
	from_pos = pos
	var delta := to_pos - from_pos
	distance = delta.length()
	if distance < 0.0001:
		dir = Vector2.RIGHT
		distance = 0.0
	else:
		dir = delta / distance
	traveled = 0.0


## 0..1 tiến độ bay (1 = đã tới điểm nhắm).
func progress() -> float:
	if distance <= 0.0001:
		return 1.0
	return clampf(traveled / distance, 0.0, 1.0)


## Bay thêm delta giây. Trả về true khi vừa tới điểm nhắm (hoặc hết thời gian chờ xoay).
func tick(delta: float) -> bool:
	prev_pos = pos
	if spin_speed != 0.0:
		current_spin += spin_speed * delta
	if launch_delay > 0.0:
		launch_delay = maxf(0.0, launch_delay - delta)
		pos = hold_center + Vector2.from_angle(hold_angle) * hold_radius
		if launch_delay > 0.0:
			return false
		_begin_flight()
	if distance <= 0.0001:
		pos = to_pos
		return true
	traveled = minf(distance, traveled + speed * delta)
	pos = from_pos + dir * traveled
	return traveled >= distance


## Góc xoay để vẽ texture: hướng bay trừ góc gốc của ảnh (+ spin nếu có).
func visual_rotation() -> float:
	if not rotates:
		return 0.0
	return dir.angle() - angle_offset + current_spin
