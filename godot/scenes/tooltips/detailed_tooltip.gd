class_name DetailedTooltip
extends VBoxContainer
## Tooltip chi tiết: icon + tên + mô tả + các dòng chỉ số.
## Dùng cho item (túi đồ/shop/icon trên unit) và trait. Thêm phần `details` để hiện luôn chỉ số/hiệu ứng của item.
## Không phải scene: dùng từ TooltipHandler.make_item_tooltip()/make_trait_tooltip() nên thêm loại tooltip mới chỉ cần tạo data.

const FONT := preload("res://assets/fonts/VT323-Regular.ttf")

const TITLE_COLOR := Color(1.0, 0.84, 0.32)
const DESC_COLOR := Color(0.78, 0.80, 0.84)
const MIN_WIDTH := 160.0


## Dữ liệu một tooltip chi tiết. `details` là BBCode (mỗi dòng một ý).
class DetailedTooltipData:
	var texture: Texture2D
	var title := ""
	var description := ""
	var details := ""
	var min_size_x := 0.0


## Dữ liệu tooltip. Gán trực tiếp cũng được, không bắt buộc gọi setup() — setter tự refresh khi node đã build xong, còn chưa add_child thì _ready() sẽ refresh.
var tooltip_data: DetailedTooltipData: set = _set_tooltip_data

var _built := false
var _icon: TextureRect
var _title: Label
var _description: RichTextLabel
var _details: RichTextLabel


## Dựng giao diện và áp dữ liệu hiện tại.
func _ready() -> void:
	_build()
	_refresh()


## Khi dữ liệu đổi thì làm mới hiển thị.
func _set_tooltip_data(value: DetailedTooltipData) -> void:
	tooltip_data = value
	_refresh()


## `min_x` = bề rộng tối thiểu của phần mô tả (trait cần rộng hơn item để không bị ngắt dòng xấu).
func setup(data: DetailedTooltipData, min_x := 0.0) -> void:
	if data != null and min_x > 0.0:
		data.min_size_x = min_x
	tooltip_data = data
	_build()
	_refresh()


## Dựng header (icon + tên) và hai khối mô tả/chi tiết một lần duy nhất.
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
	_title.add_theme_font_override("font", FONT)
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


## Tạo một RichTextLabel cấu hình sẵn (BBCode, tự xuống dòng, tự khớp chiều cao).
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


## Đổ dữ liệu vào icon/tên/mô tả/chi tiết và đặt bề rộng tối thiểu.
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
