class_name TraitUI
extends PanelContainer
## 1 dong toc he trong panel goc trai: icon + ten + so unit + cac moc 2/4/6.

@export var trait_data: Trait : set = _set_trait_data
@export var active := false : set = _set_active

@onready var trait_icon: TextureRect = %TraitIcon
@onready var trait_label: Label = %TraitLabel
@onready var active_units_label: Label = %ActiveUnitsLabel
@onready var trait_level_labels: RichTextLabel = %TraitLevelLabels


func _ready() -> void:
	# Ep14: can nhan hover de hien GamePopup (truoc day chi co tooltip_text native).
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_show_tooltip)
	mouse_exited.connect(_hide_tooltip)
	tree_exited.connect(_hide_tooltip)
	_apply_trait_data()


func _exit_tree() -> void:
	_hide_tooltip()



func _set_trait_data(value: Trait) -> void:
	trait_data = value
	_apply_trait_data()


## Ap header ngay khi node da ready. Setter co the duoc goi truoc luc add_child()
## (vd tu scene/Inspector), khi do _ready() se goi lai mot lan.
func _apply_trait_data() -> void:
	if not is_node_ready() or trait_data == null:
		return
	if trait_data.icon != null:
		trait_icon.texture = trait_data.icon
	trait_label.text = trait_data.name


func _set_active(value: bool) -> void:
	active = value
	modulate.a = 1.0 if active else 0.55


func update(units: Array[UnitRec]) -> void:
	if not is_node_ready() or trait_data == null:
		return
	var unit_count := trait_data.get_unique_unit_count(units)
	active_units_label.text = str(unit_count)
	trait_level_labels.text = trait_data.get_levels_bbcode(unit_count)
	active = trait_data.is_active(unit_count)


## Ep14: hover ca dong trait -> DetailedTooltip (icon + ten + mo ta + moc).
func _show_tooltip() -> void:
	if trait_data == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and is_instance_valid(tree.root):
		var handler := tree.root.get_node_or_null("TooltipHandler")
		if handler != null:
			handler.show_hover_trait(trait_data,
				get_global_rect().end + Vector2(6.0, 0.0), self)


func _hide_tooltip() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and is_instance_valid(tree.root):
		var handler := tree.root.get_node_or_null("TooltipHandler")
		if handler != null:
			handler.hide_hover_item(self)



## Tooltip: mo ta + hieu ung tung moc (ep12). De trong neu trait chua co bonus.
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
			lines.append("%d: Activates %s trait effect" % [req, trait_data.name])
	return "\n".join(lines)

