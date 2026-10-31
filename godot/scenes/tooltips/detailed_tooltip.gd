class_name DetailedTooltip
extends VBoxContainer
## Tooltip CHI TIET (S02E14): icon + ten + mo ta + cac dong chi so.
##
## Dung cho item (tui do / shop / icon tren unit) va trait. Khoa hoc chi co
## icon + ten + description; ban nay them phan `details` de hien luon chi so /
## hieu ung cua item (du lieu da co san trong Item, khong phai viet tay).
##
## Khong phai scene: dung tu TooltipHandler.make_item_tooltip() /
## make_trait_tooltip(). Nho vay them loai tooltip moi chi can tao data.

const FONT := preload("res://assets/fonts/m5x7.ttf")

const TITLE_COLOR := Color(1.0, 0.84, 0.32)
const DESC_COLOR := Color(0.78, 0.80, 0.84)
const MIN_WIDTH := 160.0


## Du lieu 1 tooltip chi tiet. `details` la BBCode (moi dong 1 y).
class DetailedTooltipData:
	var texture: Texture2D
	var title := ""
	var description := ""
	var details := ""
	var min_size_x := 0.0


## Du lieu tooltip. Gan TRUC TIEP cung duoc (giong ban cuoi cua khoa hoc:
## `new_tooltip.tooltip_data = data`), khong bat buoc goi setup() — setter tu
## refresh khi node da build xong, con chua add_child thi _ready() se refresh.
var tooltip_data: DetailedTooltipData: set = _set_tooltip_data

var _built := false
var _icon: TextureRect
var _title: Label
var _description: RichTextLabel
var _details: RichTextLabel


func _ready() -> void:
	_build()
	_refresh()


func _set_tooltip_data(value: DetailedTooltipData) -> void:
	tooltip_data = value
	_refresh()


## Giong `setup(data, min_x)` cua khoa hoc: `min_x` = be rong toi thieu cua
## phan mo ta (trait can rong hon item de khong bi ngat dong xau).
func setup(data: DetailedTooltipData, min_x := 0.0) -> void:
	if data != null and min_x > 0.0:
		data.min_size_x = min_x
	tooltip_data = data
	_build()
	_refresh()


func _build() -> void:
	if _built:
		return
	_built = true
	add_theme_constant_override("separation", 3)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 6)
	add_child(header)

	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(24, 24)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_icon)

	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 24)
	_title.add_theme_color_override("font_color", TITLE_COLOR)
	_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_title.add_theme_constant_override("outline_size", 2)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_title)

	_description = _make_rich_text(DESC_COLOR)
	add_child(_description)
	_details = _make_rich_text(Color(0.94, 0.94, 0.90))
	add_child(_details)


func _make_rich_text(color: Color) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("normal_font", FONT)
	label.add_theme_font_size_override("normal_font_size", 20)
	label.add_theme_color_override("default_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _refresh() -> void:
	if not _built or tooltip_data == null:
		return
	var data := tooltip_data
	_icon.texture = data.texture
	_icon.visible = data.texture != null
	_title.text = data.title
	_description.text = data.description
	_description.visible = data.description != ""
	_details.text = data.details
	_details.visible = data.details != ""
	var width := maxf(data.min_size_x, MIN_WIDTH)
	_description.custom_minimum_size.x = width
	_details.custom_minimum_size.x = width
