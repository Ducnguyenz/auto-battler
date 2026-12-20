class_name RingRingItem
extends Item
## Nhẫn Lửa — item có hiệu ứng riêng: đầu trận bắn quả cầu lửa vào một địch bất kỳ.
## Khác Dao Găm ở chỗ chọn mục tiêu: Dao Găm = gần nhất, Nhẫn Lửa = bất kỳ.
## Chọn mục tiêu theo chỉ số tất định (data.id + số thứ tự đạn) để battle log tái lập được từng trận.

## Sát thương quả cầu lửa.
@export var fireball_damage := 10
## Ảnh quả cầu lửa. Để trống = dùng icon của item.
@export var fireball_texture: Texture2D


## Đầu trận: bắn cầu lửa vào một địch ngẫu nhiên.
func apply_bonus_effect(data: BattleUnitData, sim: BattleSim) -> void:
	if fireball_damage <= 0 or sim == null:
		return
	sim.launch_item_projectile(data, self, float(fireball_damage),
		fireball_texture, true)


## Dòng mô tả hiệu ứng để hiện trong tooltip item.
func get_bonus_text() -> String:
	if fireball_damage <= 0:
		return ""
	return "Đầu trận: cầu lửa tấn công 1 địch ngẫu nhiên gây %d sát thương." % fireball_damage
