class_name RingRingItem
extends Item
## Ring Ring — item bonus theo dung tinh than bai giang S02E13: cong AP, va khi
## vao tran ban 1 qua cau lua vao MOT enemy bat ky (khong phai enemy gan nhat).
##
## Khac Dagger o cho chon target: Dagger = gan nhat, Ring Ring = bat ky.
## Chon theo chi so TAT DINH (data.id + so thu tu dan) chu khong dung randi(),
## de battle log / test tai lap duoc tung tran (can cho train AI sau nay).

## Sat thuong qua cau lua.
@export var fireball_damage := 10
## Anh qua cau lua. De trong = dung icon cua item.
@export var fireball_texture: Texture2D


func apply_bonus_effect(data: BattleUnitData, sim: BattleSim) -> void:
	if fireball_damage <= 0 or sim == null:
		return
	sim.launch_item_projectile(data, self, float(fireball_damage),
		fireball_texture, true)


func get_bonus_text() -> String:
	if fireball_damage <= 0:
		return ""
	return "Battle start: fireball at a random enemy for %d." % fireball_damage
