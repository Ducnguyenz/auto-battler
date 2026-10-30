@tool
class_name ModifierValue
extends Resource
## 1 gia tri cong vao 1 loai chi so (xem components/modifier.gd).
##
## Giong bai giang S02E12: FLAT cong truoc, PERCENT_BASED nhan sau, ZERO thang
## tat ca. `source` la khoa de add/remove theo nguon (item, trait...) — nho vay
## 2 vat pham cung loai khong ghi de len nhau.

enum Type {PERCENT_BASED, FLAT, ZERO}

@export var type: Type = Type.FLAT
## Cong thang vao chi so goc (vd +6 AD, +25 HP).
@export var flat_value := 0.0
## Cong vao he so nhan (0.15 = +15%, -0.12 = -12%). Dung cho attack interval:
## interval * (1 + percent) -> percent am = danh nhanh hon.
@export var percent_value := 0.0
## Khoa nguon. Duoc UnitModifiers gan lai khi add de tranh trung.
@export var source := ""


## Ban sao da gan `source` moi, khong sua resource goc trong .tres.
func copy_for(new_source: String) -> ModifierValue:
	var out := duplicate() as ModifierValue
	out.source = new_source
	return out


func describe() -> String:
	match type:
		Type.ZERO:
			return "0"
		Type.PERCENT_BASED:
			return "%+d%%" % roundi(percent_value * 100.0)
		_:
			return "%+d" % roundi(flat_value)
