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
	_apply_trait_data()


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
	tooltip_text = _build_tooltip()
	active = trait_data.is_active(unit_count)


## Tooltip: mo ta + hieu ung tung moc (ep12). De trong neu trait chua co bonus.
func _build_tooltip() -> String:
	if trait_data == null:
		return ""
	var lines := PackedStringArray()
	if trait_data.description != "":
		lines.append(trait_data.description)
	for i in mini(trait_data.unit_requirements.size(),
			trait_data.trait_bonuses.size()):
		var bonus: TraitBonus = trait_data.trait_bonuses[i]
		if bonus == null:
			continue
		var effect := bonus.get_effect_text()
		if effect != "":
			lines.append("%d: %s" % [trait_data.unit_requirements[i], effect])
	return "\n".join(lines)
