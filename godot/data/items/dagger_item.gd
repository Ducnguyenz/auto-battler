class_name DaggerItem
extends Item
## Dao Găm — item có hiệu ứng riêng: đầu trận bắn một viên dao vào địch gần nhất.
## Mẫu cho "item bonus script": muốn item có hiệu ứng riêng thì tạo script con như này,
## override `apply_bonus_effect()`, rồi trỏ .tres sang script đó. BattleSim/BattleHandler không phải sửa gì.

## Sát thương viên dao bắn ra lúc vào trận.
@export var battle_start_damage := 15
## Ảnh viên đạn. Để trống = dùng icon của item.
@export var battle_start_texture: Texture2D


## Đầu trận: bắn viên dao vào địch gần nhất.
func apply_bonus_effect(data: BattleUnitData, sim: BattleSim) -> void:
	if battle_start_damage <= 0 or sim == null:
		return
	sim.launch_item_projectile(data, self, float(battle_start_damage),
		battle_start_texture)


## Dòng mô tả hiệu ứng để hiện trong tooltip item.
func get_bonus_text() -> String:
	if battle_start_damage <= 0:
		return ""
	return "Đầu trận: gây %d sát thương lên địch gần nhất." % battle_start_damage
