@tool
class_name CardView
extends Control
## Một thẻ unit trong shop — phẳng, vuông góc, foil nhẹ theo độ hiếm.
## Bố cục: hai dòng hệ + sprite bên phải, dải tên/giá ở dưới.
## Vẽ bằng một ColorRect shader (card_frame.gdshader) + 3 Label — không Panel/StyleBox/node trang trí.
## `mirror` lật gương: sprite sang trái, hệ/tên sang phải, giá/coin sang trái.
## API: set_unit, refresh, set_sold, set_hover, get_cost, is_available, signal pressed.

signal pressed(card: CardView)

const SHADER := preload("res://shader/card_frame.gdshader")
const TEXT_FOIL := preload("res://shader/card_text_foil.gdshader")
const FONT := preload("res://assets/fonts/VT323-Regular.ttf")
const COIN := preload("res://assets/rpg_8x8/rpg_8x8/individual_8x8/coin.png")

## Thẻ vẽ 1:1 px màn hình (nền phẳng, không pixel-art 2x).
const PIXEL := 1.0
## Độ dày viền (px màn hình).
const BORDER := 4.0
## Chiều cao dải tên + giá.
const STRIP_H := 32.0
## Một px sprite = 2px màn hình (thẻ nhỏ hơn nên sprite cũng nhỏ lại).
const SPRITE_SCALE := 2.0
## Coin 8x8 phóng 3x = 24px, nằm giữa dải tên/giá theo chiều dọc.
const COIN_SCALE := 3.0
## Bề rộng ô giá (đủ cho 2 chữ số ở font 22).
const COST_W := 24.0
## Bề rộng ô hệ (sprite nằm sát phải nên còn nhiều chỗ bên trái).
const TRAIT_W := 84.0
## Khoảng cách từ sprite đến mép phải trong thẻ.
const SPRITE_PAD := 4.0

const NAME_SIZE := 22
const COST_SIZE := 22
const TRAIT_SIZE := 22
const NAME_COLOR := Color(0.97, 0.93, 0.80)
const COST_COLOR := Color(1.0, 0.84, 0.32)
const COST_BAD := Color(0.92, 0.38, 0.32)
const TRAIT_COLOR := Color(0.62, 0.82, 1.0)
const OUTLINE := Color(0.04, 0.03, 0.03)
const EMPTY_BORDER := Color(0.12, 0.15, 0.20)
const EMPTY_BODY := Color(0.04, 0.06, 0.09)
## Placeholder hai dòng hệ khi UnitStats.traits còn trống.
const TRAIT_PLACEHOLDER := "Con Người\nTiên"

## Tốc độ bám theo hover (1/giây) và độ mượt khi nghiêng theo chuột.
const HOVER_RATE := 14.0
const MOUSE_RATE := 20.0
## Lệch pha foil giữa các thẻ trong shop.
const PHASE_STEP := 0.17
## Foil chỉ phủ ở chân dung (1) để dải tên/giá sạch; đổi 2 để phủ cả thẻ.
const FOIL_AREA := 1

## Tướng hiển thị trên thẻ (để trống = thẻ trống).
@export var unit_stats: UnitStats : set = _set_unit_stats
## Lật gương bố cục: sprite sang trái, giá/hệ sang phải (shop bên trái).
@export var mirror := false:
	set(value):
		mirror = value
		if is_inside_tree():
			_layout()

var sold := false
var affordable := true

var _mat: ShaderMaterial
var _name_mat: ShaderMaterial
var _rect: ColorRect
var _name: Label
var _cost: Label
var _traits: Label
var _hover := 0.0
var _hover_target := 0.0
var _mouse_uv := Vector2(0.5, 0.5)
var _mouse_target := Vector2(0.5, 0.5)


## Dựng thẻ lần đầu và áp tướng hiện tại.
func _ready() -> void:
	_build()
	_layout()
	_apply_stats()
	_foil_param("phase", float(maxi(get_index(), 0)) * PHASE_STEP)
	_foil_param("mouse_uv", _mouse_uv)
	set_process(false)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


## Khi đổi kích thước thì bố cục lại.
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


# ---------------------------------------------------------------------------
# Node con (một lần)
# ---------------------------------------------------------------------------
## Tạo ColorRect nền và ba Label (tên/giá/hệ) một lần duy nhất.
func _build() -> void:
	if _mat != null:
		return

	_mat = ShaderMaterial.new()
	_mat.shader = SHADER

	var rect := ColorRect.new()
	rect.name = "Rect"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = _mat
	add_child(rect)
	_rect = rect

	_traits = _label("Traits", TRAIT_SIZE, TRAIT_COLOR, 3)
	_traits.vertical_alignment = VERTICAL_ALIGNMENT_TOP

	_name = _label("Name", NAME_SIZE, NAME_COLOR)
	_name_mat = ShaderMaterial.new()
	_name_mat.shader = TEXT_FOIL
	_name.material = _name_mat
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	_cost = _label("Cost", COST_SIZE, COST_COLOR)
	_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


## Tạo một Label cấu hình sẵn (font, cỡ, viền chữ).
func _label(node_name: String, font_size: int, color: Color, outline: int = 4) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", OUTLINE)
	label.add_theme_constant_override("outline_size", outline)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	add_child(label)
	return label


## Đặt một tham số foil cho cả thẻ và chữ (chữ và thẻ nghiêng đồng bộ).
func _foil_param(key: StringName, value: Variant) -> void:
	_mat.set_shader_parameter(key, value)
	if _name_mat != null:
		_name_mat.set_shader_parameter(key, value)


# ---------------------------------------------------------------------------
# Bố cục
# ---------------------------------------------------------------------------
## Tính vị trí sprite/coin/tên/giá/hệ theo kích thước và chế độ mirror.
func _layout() -> void:
	if _mat == null or size.x < 32.0 or size.y < 32.0:
		return

	var strip_y := size.y - BORDER - STRIP_H
	var coin_size := COIN.get_size() * COIN_SCALE
	var coin_y := strip_y + roundf((STRIP_H - coin_size.y) * 0.5)
	var sprite_size := Vector2(UnitSkin.FRAME_W, UnitSkin.FRAME_H) * SPRITE_SCALE
	var portrait_h := size.y - BORDER * 2.0 - STRIP_H
	var sprite_y := BORDER + roundf((portrait_h - sprite_size.y) * 0.5)

	var coin_pos: Vector2
	var cost_x: float
	var sprite_pos: Vector2
	if mirror:
		# Bản gương: sprite sát trái, hệ/tên sát phải, giá + coin sát trái.
		coin_pos = Vector2(BORDER + 6.0, coin_y)
		cost_x = coin_pos.x + coin_size.x + 4.0
		sprite_pos = Vector2(BORDER + SPRITE_PAD, sprite_y)
		_traits.position = Vector2(size.x - BORDER - 8.0 - TRAIT_W, BORDER + 4.0)
		_traits.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_name.position = Vector2(cost_x + COST_W, strip_y)
		_name.size = Vector2(size.x - BORDER - 6.0 - _name.position.x, STRIP_H)
		_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_cost.position = Vector2(cost_x, strip_y)
		_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	else:
		# Mặc định: sprite sát phải, hệ/tên bên trái, giá + coin bên phải.
		coin_pos = Vector2(size.x - BORDER - 6.0 - coin_size.x, coin_y)
		cost_x = coin_pos.x - 4.0 - COST_W
		sprite_pos = Vector2(size.x - BORDER - SPRITE_PAD - sprite_size.x, sprite_y)
		_traits.position = Vector2(BORDER + 8.0, BORDER + 4.0)
		_traits.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_name.position = Vector2(BORDER + 6.0, strip_y)
		_name.size = Vector2(cost_x - (BORDER + 6.0), STRIP_H)
		_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_cost.position = Vector2(cost_x, strip_y)
		_cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_rect.position = Vector2.ZERO
	_rect.size = size
	_mat.set_shader_parameter("card_px", size)
	_mat.set_shader_parameter("pixel", PIXEL)
	_mat.set_shader_parameter("border", BORDER)
	_mat.set_shader_parameter("strip_h", STRIP_H)
	_mat.set_shader_parameter("sprite_rect",
		Vector4(sprite_pos.x, sprite_pos.y, sprite_size.x, sprite_size.y))
	_mat.set_shader_parameter("icon_rect",
		Vector4(coin_pos.x, coin_pos.y, coin_size.x, coin_size.y))

	_traits.size = Vector2(TRAIT_W, 56.0)
	_cost.size = Vector2(COST_W, STRIP_H)


# ---------------------------------------------------------------------------
# Dữ liệu thẻ
# ---------------------------------------------------------------------------
## Gán tướng cho thẻ (setter lo phần còn lại).
func set_unit(stats: UnitStats) -> void:
	unit_stats = stats


## Khi tướng thay đổi: dựng thẻ nếu cần rồi áp dữ liệu mới.
func _set_unit_stats(value: UnitStats) -> void:
	unit_stats = value
	if not is_inside_tree():
		return
	_build()
	_apply_stats()


## Đổ dữ liệu tướng lên thẻ: chân dung, tên, giá, hệ và viền theo độ hiếm.
func _apply_stats() -> void:
	visible = unit_stats != null
	if unit_stats == null or _mat == null:
		return

	# Chân dung: frame đầu tiên của sheet (hàng 0, cột 0).
	var sheet: Texture2D = null
	if unit_stats.skin_path != "":
		sheet = load(unit_stats.skin_path) as Texture2D
	if sheet != null:
		var sheet_px := sheet.get_size()
		_mat.set_shader_parameter("sheet", sheet)
		_mat.set_shader_parameter("sprite_on", true)
		_mat.set_shader_parameter("frame_px",
			Vector2(UnitSkin.FRAME_W, UnitSkin.FRAME_H))
		_mat.set_shader_parameter("uv_rect",
			Vector4(0.0, 0.0, float(UnitSkin.FRAME_W) / sheet_px.x,
				float(UnitSkin.FRAME_H) / sheet_px.y))
	else:
		_mat.set_shader_parameter("sprite_on", false)
	_mat.set_shader_parameter("sprite_scale", SPRITE_SCALE)
	_mat.set_shader_parameter("icon_tex", COIN)

	var col := _rarity_color()
	_mat.set_shader_parameter("border_color", col)
	_mat.set_shader_parameter("body_color", col.darkened(0.82))
	_mat.set_shader_parameter("strip_color", col.darkened(0.55))
	_mat.set_shader_parameter("empty_border", EMPTY_BORDER)
	_mat.set_shader_parameter("empty_body", EMPTY_BODY)

	_name.text = unit_stats.name
	_cost.text = str(unit_stats.gold_cost)
	tooltip_text = "%s — %d vàng" % [unit_stats.name, unit_stats.gold_cost]
	_apply_traits()
	_paint()


## Hiển thị tối đa hai dòng hệ của tướng (resolve tên hiển thị từ key nội bộ).
func _apply_traits() -> void:
	var lines := PackedStringArray()
	if unit_stats != null:
		for trait_name: String in unit_stats.traits:
			if trait_name.strip_edges() == "":
				continue
			var trait_data := Trait.get_by_name(trait_name)
			lines.append(trait_data.name if trait_data != null and trait_data.name != "" else trait_name)
			if lines.size() >= 2:
				break
	if lines.is_empty():
		_traits.text = TRAIT_PLACEHOLDER
		_traits.modulate = Color(1.0, 1.0, 1.0, 0.85)
	else:
		_traits.text = "\n".join(lines)
		_traits.modulate = Color.WHITE


## Màu viền theo độ hiếm của tướng; thẻ trống dùng màu mặc định.
func _rarity_color() -> Color:
	if unit_stats == null:
		return EMPTY_BORDER
	return UnitStats.RARITY_COLORS.get(unit_stats.rarity, Color.WHITE)


## Độ đậm foil theo độ hiếm (common = không foil).
func _foil_amount() -> float:
	if unit_stats == null:
		return 0.0
	match unit_stats.rarity:
		UnitStats.Rarity.LEGENDARY:
			return 0.70
		UnitStats.Rarity.RARE:
			return 0.38
		UnitStats.Rarity.UNCOMMON:
			return 0.18
		_:
			return 0.0


## Độ lấp lánh theo cấp sao: chỉ legendary nhiều sao, rare ít, uncommon/common tắt.
func _foil_sparkle() -> float:
	if unit_stats == null:
		return 0.0
	match unit_stats.rarity:
		UnitStats.Rarity.LEGENDARY:
			return 1.0
		UnitStats.Rarity.RARE:
			return 0.30
		_:
			return 0.0


## Vẽ lại trạng thái: bình thường / hover / không đủ vàng / hết hàng.
func _paint() -> void:
	if _mat == null:
		return
	if sold or unit_stats == null:
		_mat.set_shader_parameter("empty", 1.0)
		_foil_param("hover", 0.0)
		_foil_param("dim", 0.0)
		_foil_param("foil", 0.0)
		_mat.set_shader_parameter("foil_sparkle", 0.0)
		_mat.set_shader_parameter("icon_on", false)
		_name.visible = false
		_cost.visible = false
		_traits.visible = false
		return

	_mat.set_shader_parameter("empty", 0.0)
	_mat.set_shader_parameter("icon_on", true)
	_foil_param("foil", _foil_amount())
	_mat.set_shader_parameter("foil_sparkle", _foil_sparkle())
	_mat.set_shader_parameter("foil_area", FOIL_AREA)
	_foil_param("foil_style",
		2 if unit_stats.rarity == UnitStats.Rarity.LEGENDARY else 0)
	_foil_param("hover", _hover if affordable else 0.0)
	_foil_param("dim", 0.0 if affordable else 1.0)
	_name.visible = true
	_cost.visible = true
	_traits.visible = true
	_name.add_theme_color_override("font_color", NAME_COLOR)
	_cost.add_theme_color_override("font_color", COST_COLOR if affordable else COST_BAD)


# ---------------------------------------------------------------------------
# Trạng thái (shop gọi)
# ---------------------------------------------------------------------------
## Cập nhật trạng thái mua được theo vàng hiện có.
func refresh(gold: int) -> void:
	if unit_stats == null:
		return
	affordable = sold or gold >= unit_stats.gold_cost
	_paint()


## Đánh dấu thẻ đã bán (mờ trống) hoặc mở bán lại.
func set_sold(value: bool) -> void:
	sold = value
	_paint()


## Test/chụp màn hình: bật hover bằng tay.
func set_hover(value: bool) -> void:
	_hover_target = 1.0 if value else 0.0
	_hover = _hover_target
	if not value:
		_mouse_target = Vector2(0.5, 0.5)
		_mouse_uv = _mouse_target
	if _mat != null:
		_foil_param("mouse_uv", _mouse_uv)
	_paint()
	set_process(false)


## Giá của tướng trên thẻ; 0 nếu thẻ trống.
func get_cost() -> int:
	return unit_stats.gold_cost if unit_stats != null else 0


## Thẻ còn bán được không (có tướng, chưa bán, đủ vàng).
func is_available() -> bool:
	return unit_stats != null and not sold and affordable


# ---------------------------------------------------------------------------
# Chuột
# ---------------------------------------------------------------------------
## Chuột di chuyển: nghiêng foil theo vị trí; chuột trái: chọn thẻ.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if size.x > 0.0 and size.y > 0.0:
			_mouse_target = Vector2(
				clampf(event.position.x / size.x, 0.0, 1.0),
				clampf(event.position.y / size.y, 0.0, 1.0))
			set_process(true)
		return
	if sold:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		pressed.emit(self)
		accept_event()


## Bắt đầu hiệu ứng hover.
func _on_mouse_entered() -> void:
	_hover_target = 1.0
	set_process(true)


## Kết thúc hiệu ứng hover.
func _on_mouse_exited() -> void:
	_hover_target = 0.0
	_mouse_target = Vector2(0.5, 0.5)
	set_process(true)


## Tiến hiệu ứng hover/nghiêng tới đích rồi dừng khi đã khớp.
func _process(delta: float) -> void:
	if _mat == null:
		set_process(false)
		return
	_hover = move_toward(_hover, _hover_target, delta * HOVER_RATE)
	_mouse_uv = _mouse_uv.lerp(_mouse_target,
		clampf(delta * MOUSE_RATE, 0.0, 1.0))
	_foil_param("hover",
		_hover if affordable and not sold and unit_stats != null else 0.0)
	_foil_param("mouse_uv", _mouse_uv)
	if is_equal_approx(_hover, _hover_target) \
			and _mouse_uv.distance_squared_to(_mouse_target) < 0.00001:
		_mouse_uv = _mouse_target
		_foil_param("mouse_uv", _mouse_uv)
		set_process(false)
