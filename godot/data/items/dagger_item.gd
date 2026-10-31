class_name DaggerItem
extends Item
## Dagger — item co BONUS, khong chi cong chi so: dau tran ban 1 vien dao vao
## enemy gan nhat.
##
## Day la vi du mau cho "item bonus script" cua bai giang S02E13
## (`ringring.gd extends Item`): muon them item co hieu ung rieng thi tao 1 file
## nho nhu the nay, override apply_bonus_effect(), roi tro .tres sang script nay.
## BattleSim / BattleHandler khong phai sua gi.

## Sat thuong vien dao ban ra luc vao tran.
@export var battle_start_damage := 15
## Anh vien dan. De trong = dung icon cua item.
@export var battle_start_texture: Texture2D


func apply_bonus_effect(data: BattleUnitData, sim: BattleSim) -> void:
	if battle_start_damage <= 0 or sim == null:
		return
	sim.launch_item_projectile(data, self, float(battle_start_damage),
		battle_start_texture)


func get_bonus_text() -> String:
	if battle_start_damage <= 0:
		return ""
	return "Battle start: deal %d damage to the nearest enemy." % battle_start_damage
