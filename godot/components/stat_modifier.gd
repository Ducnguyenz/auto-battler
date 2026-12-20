class_name StatModifier
extends Resource
## Một dòng "loại chỉ số + giá trị" trong Item / TraitBonus.
## Tách khỏi Modifier để file .tres đọc được; lúc vào trận mới copy sang UnitModifiers của từng unit.

## Loại chỉ số bị ảnh hưởng (xem `Modifier.Type`).
@export var type: Modifier.Type = Modifier.Type.UNIT_AD
## Giá trị cộng thêm (phẳng hoặc phần trăm).
@export var value: ModifierValue


## Mô tả giá trị (ví dụ "+6", "+15%"); rỗng nếu chưa có giá trị.
func describe() -> String:
	return value.describe() if value != null else ""


## Tên hiển thị của loại chỉ số.
func get_stat_name() -> String:
	match type:
		Modifier.Type.UNIT_MAXHEALTH:
			return "Máu Tối Đa"
		Modifier.Type.UNIT_MAXMANA:
			return "Mana Tối Đa"
		Modifier.Type.UNIT_ATTACK_SPEED:
			return "Tốc Độ Đánh"
		Modifier.Type.UNIT_START_MANA:
			return "Mana Khởi Đầu"
		Modifier.Type.UNIT_AD:
			return "Sát Thương Vật Lý"
		Modifier.Type.UNIT_AP:
			return "Sức Mạnh Phép Thuật"
		Modifier.Type.UNIT_ARMOR:
			return "Giáp"
		Modifier.Type.UNIT_MAGICRESIST:
			return "Kháng Phép"
		_:
			return "Chỉ Số"



## Dòng đầy đủ "tên chỉ số + giá trị" để hiện tooltip/log.
func describe_full() -> String:
	var val := describe()
	if val == "":
		return ""
	return "%s %s" % [get_stat_name(), val]

