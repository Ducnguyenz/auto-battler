@tool
class_name ModifierValue
extends Resource
## Một giá trị cộng vào một loại chỉ số (xem modifier.gd).
## FLAT cộng trước, PERCENT_BASED nhân sau, ZERO thắng tất cả.
## `source` là khoá theo nguồn (item, trait…) để hai vật phẩm cùng loại không ghi đè nhau.

enum Type {PERCENT_BASED, FLAT, ZERO}

## Cách cộng: FLAT cộng thẳng, PERCENT_BASED cộng theo phần trăm, ZERO đặt bằng 0.
@export var type: Type = Type.FLAT
## Cộng thẳng vào chỉ số gốc (ví dụ +6 AD, +25 HP).
@export var flat_value := 0.0
## Cộng vào hệ số nhân (0.15 = +15%, -0.12 = -12%).
## Riêng UNIT_ATTACK_SPEED: phần trăm dương = đánh nhanh hơn (như TFT).
@export var percent_value := 0.0
## Khoá nguồn. Được `UnitModifiers` gán lại khi thêm để tránh trùng.
@export var source := ""


## Bản sao đã gán `source` mới, không sửa resource gốc trong .tres.
func copy_for(new_source: String) -> ModifierValue:
	var out := duplicate() as ModifierValue
	out.source = new_source
	return out


## Chuỗi mô tả giá trị (ví dụ "+6", "+15%", "0").
func describe() -> String:
	match type:
		Type.ZERO:
			return "0"
		Type.PERCENT_BASED:
			return "%+d%%" % roundi(percent_value * 100.0)
		_:
			return "%+d" % roundi(flat_value)
