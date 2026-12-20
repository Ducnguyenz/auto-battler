class_name Item
extends Resource
## Một vật phẩm (trang bị) — dữ liệu, không phải node.
## Item có thể là linh kiện (mua ở shop) hoặc item ghép (2 linh kiện). Mỗi unit mặc tối đa 3 item.
## Item không tự sửa UnitStats: khi vào trận BattleHandler copy item sang BattleUnitData rồi mới cộng modifier theo source riêng.
## Ba mức hiệu ứng: `modifiers` (chỉ số cộng thêm), `shield_health` (lá chắn), `apply_bonus_effect()` (hiệu ứng riêng qua script con).

## Tên hiển thị của trang bị.
@export var name := ""
## Mã định danh duy nhất (dùng để ghép công thức / tra cứu trong ItemDB).
@export var id: StringName
## Mô tả hiển thị trong tooltip.
@export_multiline var description := ""
## true = mua được ở shop và dùng để ghép. false = kết quả ghép.
@export var component := true
## Ảnh 8x8 pixel trong thư mục individual_8x8.
@export var icon: Texture2D
## Giá mua ở shop (vàng).
@export var gold_cost := 3
## Giá bán lại khi bán cho shop.
@export var sell_value := 1

@export_category("Stats")
## Các dòng chỉ số item cộng vào unit khi vào trận.
@export var modifiers: Array[StatModifier] = []

@export_category("Battle Start Effect")
## > 0: cấp một lớp lá chắn. Sát thương ăn vào lớp này trước khi trừ HP;
## lớp chỉ tồn tại trong trận và reset mỗi trận.
@export var shield_health := 0.0


## VIRTUAL — hiệu ứng riêng của item, ngoài modifier + shield.
## Được gọi một lần cho mỗi item đang mặc khi vào trận, sau khi modifier/trait đã áp xong.
## Item thường không làm gì. Muốn thêm hiệu ứng mới: tạo script con override hàm này
## (xem dagger_item.gd, ring_ring_item.gd), không phải sửa BattleSim.
func apply_bonus_effect(_data: BattleUnitData, _sim: BattleSim) -> void:
	pass


## VIRTUAL — một dòng mô tả bonus cho tooltip. "" = item không có bonus.
func get_bonus_text() -> String:
	return ""


## Cộng toàn bộ modifier của item vào unit trong trận theo `source`.
func apply_modifiers(battle_unit: BattleUnitData, source: String) -> void:
	if battle_unit == null:
		return
	for stat_modifier: StatModifier in modifiers:
		if stat_modifier == null or stat_modifier.value == null:
			continue
		battle_unit.modifiers.add_value(stat_modifier.type,
			stat_modifier.value, source)
	if shield_health > 0.0:
		battle_unit.add_shield(shield_health)


## Gỡ toàn bộ modifier của item khỏi unit trong trận theo `source`.
func remove_modifiers(battle_unit: BattleUnitData, source: String) -> void:
	if battle_unit == null:
		return
	battle_unit.modifiers.remove_source(source)


## Toàn bộ chỉ số cộng thêm gộp một dòng (cho tooltip cũ/log).
func get_modifier_text() -> String:
	return ", ".join(get_stat_lines())


## Từng dòng chỉ số, mỗi dòng một modifier — tooltip chi tiết vẽ từng dòng riêng cho dễ đọc.
func get_stat_lines() -> PackedStringArray:
	var out := PackedStringArray()
	for stat_modifier: StatModifier in modifiers:
		if stat_modifier != null and stat_modifier.value != null:
			out.append(_stat_name(stat_modifier.type) + " " \
				+ stat_modifier.describe())
	return out


## Từng dòng hiệu ứng (lá chắn / bonus script). Rỗng = item chỉ cộng chỉ số.
func get_effect_lines() -> PackedStringArray:
	var out := PackedStringArray()
	if shield_health > 0.0:
		out.append(get_shield_text())
	var bonus := get_bonus_text()
	if bonus != "":
		out.append(bonus)
	return out


## Dòng mô tả lá chắn của item; rỗng nếu item không có lá chắn.
func get_shield_text() -> String:
	if shield_health <= 0.0:
		return ""
	return "Lá chắn: %d (chặn sát thương trước máu)." % roundi(shield_health)


## Toàn bộ tooltip dạng văn bản thuần: tên, mô tả, chỉ số và hiệu ứng.
func get_tooltip() -> String:
	var lines := PackedStringArray([name])
	if description != "":
		lines.append(description)
	lines.append_array(get_stat_lines())
	lines.append_array(get_effect_lines())
	return "\n".join(lines)


## Tên hiển thị của loại chỉ số.
func _stat_name(type: Modifier.Type) -> String:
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
			return "?"


## Chuỗi debug gồm id của item.
func _to_string() -> String:
	return "Item(%s)" % id
