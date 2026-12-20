class_name TraitUI
extends PanelContainer
## Một dòng hệ trong panel góc trái: icon + tên + số unit + các mốc 2/4/6.

## Hệ trait của dòng này.
@export var trait_data: Trait : set = _set_trait_data
## true = hệ đang đạt mốc kích hoạt.
@export var active := false : set = _set_active

@onready var trait_icon: TextureRect = %TraitIcon
@onready var trait_label: Label = %TraitLabel
@onready var active_units_label: Label = %ActiveUnitsLabel
@onready var trait_level_labels: RichTextLabel = %TraitLevelLabels


## Nhận hover để hiện tooltip và áp dữ liệu hệ hiện tại.
func _ready() -> void:
	# Cần nhận hover để hiện GamePopup (trước đây chỉ có tooltip_text native).
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_show_tooltip)
	mouse_exited.connect(_hide_tooltip)
	tree_exited.connect(_hide_tooltip)
	_apply_trait_data()


## Rời cây thì ẩn tooltip đang hiện.
func _exit_tree() -> void:
	_hide_tooltip()



## Đặt dữ liệu hệ rồi áp lên giao diện.
func _set_trait_data(value: Trait) -> void:
	trait_data = value
	_apply_trait_data()


## Áp header ngay khi node đã ready. Setter có thể được gọi trước lúc add_child() (ví dụ từ scene/Inspector), khi đó _ready() sẽ gọi lại một lần.
func _apply_trait_data() -> void:
	if not is_node_ready() or trait_data == null:
		return
	if trait_data.icon != null:
		trait_icon.texture = trait_data.icon
	trait_label.text = trait_data.name


## Đặt trạng thái đạt mốc (đậm/mờ) cho dòng hệ.
func _set_active(value: bool) -> void:
	active = value
	modulate.a = 1.0 if active else 0.55


## Cập nhật số unit khác tên và các mốc cho một danh sách unit.
func update(units: Array[UnitRec]) -> void:
	if not is_node_ready() or trait_data == null:
		return
	var unit_count := trait_data.get_unique_unit_count(units)
	active_units_label.text = str(unit_count)
	trait_level_labels.text = trait_data.get_levels_bbcode(unit_count)
	active = trait_data.is_active(unit_count)


## Hover cả dòng trait -> DetailedTooltip (icon + tên + mô tả + mốc).
func _show_tooltip() -> void:
	if trait_data == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and is_instance_valid(tree.root):
		var handler := tree.root.get_node_or_null("TooltipHandler")
		if handler != null:
			handler.show_hover_trait(trait_data,
				get_global_rect().end + Vector2(6.0, 0.0), self)


## Ẩn tooltip chi tiết của dòng này.
func _hide_tooltip() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and is_instance_valid(tree.root):
		var handler := tree.root.get_node_or_null("TooltipHandler")
		if handler != null:
			handler.hide_hover_item(self)



## Tooltip: mô tả + hiệu ứng từng mốc. Để trống nếu trait chưa có thưởng.
func _build_tooltip() -> String:
	if trait_data == null:
		return ""
	var lines := PackedStringArray()
	if trait_data.description != "":
		lines.append(trait_data.description)
	for i in trait_data.unit_requirements.size():
		var req := trait_data.unit_requirements[i]
		var effect := ""
		if i < trait_data.trait_bonuses.size() and trait_data.trait_bonuses[i] != null:
			effect = trait_data.trait_bonuses[i].get_effect_text()
		if effect != "":
			lines.append("%d: %s" % [req, effect])
		else:
			lines.append("%d: Kích hoạt hiệu ứng hệ %s" % [req, trait_data.name])
	return "\n".join(lines)

