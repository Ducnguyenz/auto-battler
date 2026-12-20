class_name BattleAbilityFx
extends RefCounted
## Hiệu ứng hình ảnh của kỹ năng — không phải node: BattleSim tick, BattleField vẽ bằng MultiMesh.
## Chỉ giữ phần cần thiết: `pos` gốc quay, `pivot` điểm quay trong ảnh, `rotation` góc quét theo thời gian,
## `duration` thời gian hiện, `texture` ảnh vết chém. Nhờ vậy đổi hình vết chém chỉ cần đổi .tres.

var id := 0
## Người dùng kỹ năng (có thể null nếu chỉ test hình).
var source: BattleUnitData
var pos := Vector2.ZERO
## Vận tốc di chuyển của hạt hiệu ứng (pixel/giây), dùng cho shockwave/vòng nổ toả ra.
var velocity := Vector2.ZERO
var texture: Texture2D
var visual_scale := 1.0
var duration := 0.3
var elapsed := 0.0
## Góc bắt đầu / kết thúc của vết quét (radian). Bằng nhau = không xoay.
var from_rotation := 0.0
var to_rotation := 0.0
## Điểm quay của ảnh (pixel từ tâm). (0,0) = quay quanh tâm ảnh.
var pivot := Vector2.ZERO


## Khởi tạo hiệu ứng quét từ góc `p_from_rot` tới `p_to_rot` trong `p_duration` giây.
func setup(p_id: int, p_source: BattleUnitData, p_texture: Texture2D,
		p_pos: Vector2, p_from_rot: float, p_to_rot: float,
		p_scale: float, p_duration: float) -> void:
	id = p_id
	source = p_source
	texture = p_texture
	pos = p_pos
	from_rotation = p_from_rot
	to_rotation = p_to_rot
	visual_scale = p_scale
	duration = maxf(p_duration, 0.01)
	elapsed = 0.0


## 0..1 tiến độ hiệu ứng (1 = sắp bị gỡ).
func progress() -> float:
	return clampf(elapsed / duration, 0.0, 1.0)


## Góc hiện tại: quét đều từ from_rotation tới to_rotation.
func rotation() -> float:
	return lerpf(from_rotation, to_rotation, progress())


## Độ đậm của hình: hiện rõ nửa đầu rồi mờ dần (1 -> 0).
func alpha() -> float:
	return 1.0 - smoothstep(0.55, 1.0, progress())


## Tick thêm delta. Trả về true khi hết thời gian (gỡ khỏi danh sách).
func tick(delta: float) -> bool:
	elapsed += delta
	pos += velocity * delta
	return elapsed >= duration
