@tool
class_name OutlineHighlighter
extends Node
## Viền cho unit: tự theo rarity + highlight khi hover/chọn/kéo-thả (highlight()/clear_highlight()).
## Không dùng CanvasGroup (tốn một pass offscreen mỗi unit mỗi frame kể cả khi không hover).
## Thay bằng: "Visuals" chỉ là Node2D thường; thêm Sprite2D "Outline" (show_behind_parent, nằm sau "Skin") vẽ viền + glow bằng cách táp chính texture của nó trong vùng region mở rộng `pad` pixel;
## mọi điểm táp màu bị giới hạn trong frame thật nên không lem sang frame bên cạnh. Sprite viền ẩn khi không dùng nên bình thường tốn 0 chi phí.
## Cách dùng: kéo `skin` + `outline` vào node này (để trống thì tự tìm ../Visuals/Skin và ../Visuals/Outline), kéo shader vào `shader`, rồi gọi apply_stats/highlight/clear_highlight/flash.

## Sprite2D nhân vật — nguồn texture/region/flip/vị trí cho viền.
@export var skin: Sprite2D
## Sprite2D vẽ viền (nằm sau Skin trong cây).
@export var outline: Sprite2D
## Shader vẽ viền/glow (`sprite_outline.gdshader`).
@export var shader: Shader
## Độ hiếm quyết định màu viền mặc định.
@export var rarity: UnitStats.Rarity = UnitStats.Rarity.COMMON : set = set_rarity
## Tắt = không hiện viền cho đến khi gọi `highlight()` hoặc `apply_stats()`.
## Bật = hiện viền rarity ngay khi vào game.
@export var show_on_ready := false
## Màu viền khi highlight (hover/chọn), mặc định trắng.
@export var highlight_color := Color(1, 1, 1, 1)
## true = highlight giữ màu rarity (chỉ tăng độ mạnh), false = đổi sang `highlight_color`.
@export var highlight_use_rarity := true
## Độ dày viền khi highlight (pixel màn hình). -1 = giữ độ dày của rarity.
@export_range(-1, 8) var highlight_thickness := -1
## Cường độ viền khi highlight (nhân với boost hiện tại).
@export var highlight_boost := 1.8
## Một pixel sprite bằng bao nhiêu pixel màn hình (unit tỉ lệ 2).
## Chỉ dùng quy đổi `highlight_thickness`; thickness/glow_size trong PRESETS đã tính bằng pixel sprite.
@export var pixel_scale := 2.0
## Vùng region của sprite viền mở rộng tối đa bao nhiêu pixel sprite.
@export_range(1, 16) var max_pad := 8
## Ngẫu nhiên pha hiệu ứng viền khi áp dụng.
@export var randomize_phase := true

## thickness / glow_size tính theo pixel sprite. Màu viền sáng hơn màu rarity trong UnitStats. Muốn đổi màu thì sửa ở đây.
const PRESETS := {
	UnitStats.Rarity.COMMON: {
		"color_a": Color("b7e8c9"), "color_b": Color("b7e8c9"),
		"thickness": 1.0,
		"gradient_amount": 0.0, "gradient_speed": 1.0, "gradient_scale": 1.0,
		"glow_strength": 0.0, "glow_size": 4.0,
		"pulse_amount": 0.0, "pulse_speed": 2.0,
		"shimmer_strength": 0.0, "shimmer_speed": 0.5, "shimmer_width": 0.15,
		"sparkle_amount": 0.0,
	},
	UnitStats.Rarity.UNCOMMON: {
		"color_a": Color("3fa9ff"), "color_b": Color("a6e6ff"),
		"thickness": 1.0,
		"gradient_amount": 0.7, "gradient_speed": 1.2, "gradient_scale": 1.0,
		"glow_strength": 0.35, "glow_size": 3.0,
		"pulse_amount": 0.0, "pulse_speed": 2.0,
		"shimmer_strength": 0.0, "shimmer_speed": 0.5, "shimmer_width": 0.15,
		"sparkle_amount": 0.0,
	},
	UnitStats.Rarity.RARE: {
		"color_a": Color("ff3fc2"), "color_b": Color("a35cff"),
		"thickness": 1.0,
		"gradient_amount": 1.0, "gradient_speed": 1.8, "gradient_scale": 1.0,
		"glow_strength": 0.6, "glow_size": 4.0,
		"pulse_amount": 0.25, "pulse_speed": 2.5,
		"shimmer_strength": 0.5, "shimmer_speed": 0.45, "shimmer_width": 0.12,
		"sparkle_amount": 0.0,
	},
	UnitStats.Rarity.LEGENDARY: {
		"color_a": Color("ffae1a"), "color_b": Color("fff2a8"),
		"thickness": 1.0,
		"gradient_amount": 1.0, "gradient_speed": 2.2, "gradient_scale": 1.5,
		"glow_strength": 0.85, "glow_size": 5.0,
		"pulse_amount": 0.3, "pulse_speed": 3.0,
		"shimmer_strength": 0.9, "shimmer_speed": 0.6, "shimmer_width": 0.1,
		"sparkle_amount": 0.6,
	},
}

var _material: ShaderMaterial
var _boost := 1.0
var _tween: Tween
var _phase := 0.0
var _highlighted := false
var _saved_color_a := Color.WHITE
var _saved_color_b := Color.WHITE
var _saved_thickness := 0

## Tự tìm Skin/Outline nếu chưa gán và áp viền ban đầu nếu cần.
func _ready() -> void:
	if skin == null:
		skin = get_node_or_null("../Visuals/Skin") as Sprite2D
	if outline == null:
		outline = get_node_or_null("../Visuals/Outline") as Sprite2D
	if randomize_phase:
		_phase = randf() * 20.0
	if outline != null:
		outline.visible = false
	if show_on_ready:
		_apply()
	else:
		set_process(false)

## Viền chạy theo frame animation của Skin -> đồng bộ lại khi đang hiện.
func _process(_delta: float) -> void:
	if outline != null and outline.visible:
		_sync()

## Áp viền theo độ hiếm của stats (setter tự áp dụng, luôn hiện kể cả khi show_on_ready tắt).
func apply_stats(stats: UnitStats) -> void:
	rarity = stats.rarity  # setter tu ap dung (luon hien, bat ke show_on_ready)

## Đặt độ hiếm và áp lại viền nếu đang hiện.
func set_rarity(value: UnitStats.Rarity) -> void:
	rarity = value
	if is_node_ready() and (show_on_ready or _material != null):
		_apply()

## Bật viền highlight (hover/chọn/kéo). Mặc định giữ màu rarity, chỉ tăng boost;
## muốn đổi sang màu khác (ví dụ trắng cho ô trống) thì tắt highlight_use_rarity. Tự tạo material nếu chưa có.
func highlight() -> void:
	if _highlighted:
		return
	_ensure_material()
	if _material == null:
		return
	# Chưa có viền rarity (show_on_ready = false) -> dùng màu rarity trước rồi mới highlight, để clear_highlight có cái mà trả về.
	if _material.get_shader_parameter("color_a") == null:
		_apply()
		if _material.get_shader_parameter("color_a") == null:
			return
	_highlighted = true
	_saved_color_a = _material.get_shader_parameter("color_a")
	_saved_color_b = _material.get_shader_parameter("color_b")
	_saved_thickness = _material.get_shader_parameter("thickness")
	if not highlight_use_rarity:
		_material.set_shader_parameter("color_a", highlight_color)
		_material.set_shader_parameter("color_b", highlight_color)
	if highlight_thickness >= 0:
		_material.set_shader_parameter("thickness",
			maxi(1, roundi(float(highlight_thickness) / maxf(pixel_scale, 0.001))))
	_show()
	set_boost(highlight_boost)

## Tắt highlight, tắt hẳn viền (không trả về rarity). Muốn về viền rarity thì gọi apply_stats() hoặc set_rarity().
func clear_highlight() -> void:
	if _material == null or not _highlighted:
		return
	_highlighted = false
	if _tween:
		_tween.kill()
		_tween = null
	_boost = 1.0
	_hide()

## Đổi cường độ viền, có chuyển mượt. 1.0 = bình thường.
func set_boost(value: float, duration := 0.12) -> void:
	if _material == null:
		_boost = value
		return
	if _tween:
		_tween.kill()
	var from := _boost
	_boost = value
	if skin != null and outline != null and skin.texture != null:
		_sync()
	_tween = create_tween()
	_tween.tween_method(func(v: float): _material.set_shader_parameter("boost", v), from, value, duration)

## Chớp sáng rồi về lại (khi mua, gộp, lên cấp…).
func flash(peak := 2.5, duration := 0.35) -> void:
	if _material == null:
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(func(v: float): _material.set_shader_parameter("boost", v), peak, _boost, duration)\
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)

## Đảm bảo đã có material vẽ viền; báo lỗi nếu thiếu outline/shader.
func _ensure_material() -> void:
	if outline == null or shader == null:
		push_warning("OutlineHighlighter: thieu `outline` (Sprite2D) hoac `shader`.")
		return
	if _material == null or _material.shader != shader:
		_material = ShaderMaterial.new()  # moi unit 1 material rieng de boost/phase doc lap
		_material.shader = shader
		outline.material = _material

## Áp thông số viền hiện tại (màu/độ dày/glow) lên material rồi hiện.
func _apply() -> void:
	_ensure_material()
	if _material == null:
		return
	var p: Dictionary = PRESETS[rarity]
	# thickness/glow_size trong PRESETS tính bằng pixel sprite (một pixel sprite = `pixel_scale` pixel màn hình) -> nhìn y như trước.
	var thickness_px := maxi(1, roundi(float(p["thickness"])))
	var glow_px := maxf(float(p["glow_size"]), 1.0)

	for key in p:
		if key == "thickness" or key == "glow_size":
			continue
		_material.set_shader_parameter(key, p[key])
	_material.set_shader_parameter("thickness", thickness_px)
	_material.set_shader_parameter("glow_size", glow_px)
	_material.set_shader_parameter("boost", _boost)
	_material.set_shader_parameter("phase", _phase)
	_show()

## Hiện viền + đồng bộ region/frame cho khớp frame hiện tại của Skin.
func _show() -> void:
	if outline == null:
		return
	_sync()
	outline.visible = true
	set_process(true)

## Ẩn viền.
func _hide() -> void:
	if outline != null:
		outline.material = null
		outline.visible = false
	_material = null
	set_process(false)

## Mở rộng region thêm `pad` pixel sprite để viền/glow vẽ được ra ngoài sprite.
func _pad_px() -> int:
	var thickness := 1
	var glow := 0.0
	if _material != null:
		var v: Variant = _material.get_shader_parameter("thickness")
		if v != null:
			thickness = int(v)
		var g: Variant = _material.get_shader_parameter("glow_size")
		if g != null:
			glow = float(g)
	return clampi(thickness + ceili(glow) + 1, 1, max_pad)

## Đồng bộ transform/region của sprite viền theo Skin hiện tại.
func _sync() -> void:
	if skin == null or outline == null or skin.texture == null:
		return
	var tex_size := skin.texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return
	outline.texture = skin.texture
	outline.flip_h = skin.flip_h
	outline.flip_v = skin.flip_v
	# Copy cả transform (vị trí + góc + scale): Skin bị nghiêng khi kéo/chạy (VelocityBasedRotation) nên viền phải nghiêng theo, không thì lệch.
	outline.transform = skin.transform
	outline.offset = skin.offset
	var frame := skin.region_rect if skin.region_enabled else Rect2(Vector2.ZERO, tex_size)
	var pad := float(_pad_px())
	# Region của sprite viền = frame + pad mỗi bên. Pixel ngoài frame là trong suốt và được shader dùng làm chỗ vẽ viền.
	outline.region_enabled = true
	outline.region_rect = Rect2(frame.position - Vector2(pad, pad), frame.size + Vector2(pad, pad) * 2.0)
	if _material != null:
		_material.set_shader_parameter("frame_rect", Vector4(
			frame.position.x / tex_size.x, frame.position.y / tex_size.y,
			frame.size.x / tex_size.x, frame.size.y / tex_size.y))
