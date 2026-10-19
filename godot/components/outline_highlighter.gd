@tool
class_name OutlineHighlighter
extends Node
## Vien cho unit: tu theo rarity + highlight khi hover/chon/keo tha
## (chuan ep03: highlight() / clear_highlight()).
##
## BAN MOI KHONG DUNG CanvasGroup nua. Ly do: CanvasGroup luon ton 1 pass
## offscreen MOI unit MOI frame, ke ca khi khong hover — do duoc ~6.4ms/unit
## (may khong GPU, 121 unit ~= 827ms). Thay bang:
##   - "Visuals" chi con la Node2D thuong.
##   - Them 1 Sprite2D "Outline" (show_behind_parent = true, nam SAU "Skin"):
##     sprite nay ve vien + glow bang cach tap chinh texture cua no
##     (shader sprite_outline.gdshader) trong 1 vung region mo rong `pad` pixel,
##     nen ve duoc vien RA NGOAI sprite ma khong can group.
##   - Moi diem tap mau deu bi gioi han trong frame that (frame_rect) -> khong
##     lem mau sang frame ben canh trong sheet.
##   - Sprite vien AN khi khong dung -> binh thuong ton 0 chi phi.
##
## Cach dung:
##   1. Unit: Visuals (Node2D) > Skin (Sprite2D) + Outline (Sprite2D, show_behind_parent)
##   2. Keo `skin` + `outline` vao node nay (de trong thi tu tim
##      "../Visuals/Skin" va "../Visuals/Outline").
##   3. Keo file sprite_outline.gdshader vao `shader`.
##   4. Trong code Unit:  $OutlineHighlighter.apply_stats(stats)
##   5. Hover/chon:  $OutlineHighlighter.highlight()  /  .clear_highlight()
##   6. Mua/gop unit:  $OutlineHighlighter.flash()

## Sprite2D cua nhan vat — nguon texture / region / flip / vi tri cho vien.
@export var skin: Sprite2D
## Sprite2D ve vien (nam sau Skin trong cay).
@export var outline: Sprite2D
@export var shader: Shader
@export var rarity: UnitStats.Rarity = UnitStats.Rarity.COMMON : set = set_rarity
## Tat vien mac dinh (khong hien gi cho den khi highlight() hoac apply_stats()).
## Bat = hien vien rarity ngay khi vao game (nhu cu). Tat di de cac component
## khac (hover/chon/keo) tu quyet dinh khi nao hien.
@export var show_on_ready := false
## Vien khi highlight (hover/chon), mac dinh trang. De trong = giu mau rarity.
@export var highlight_color := Color(1, 1, 1, 1)
## true = highlight giu mau rarity (chi tang boost), false = doi sang highlight_color.
@export var highlight_use_rarity := true
## Do day vien khi highlight (pixel MAN HINH). -1 = giu nguyen cua rarity.
@export_range(-1, 8) var highlight_thickness := -1
## Cuong do vien khi highlight (nhan voi boost hien tai).
@export var highlight_boost := 1.8
## Moi pixel sprite bang bao nhieu pixel man hinh (unit scale 2 -> 2).
## Chi dung de quy doi `highlight_thickness` (pixel man hinh -> pixel sprite);
## con thickness/glow_size trong PRESETS da tinh bang PIXEL SPRITE.
@export var pixel_scale := 2.0
## Vung region cua sprite vien mo rong toi da bao nhieu pixel sprite.
@export_range(1, 16) var max_pad := 8
@export var randomize_phase := true

## thickness / glow_size tinh theo PIXEL SPRITE. Mau vien sang hon mau rarity trong UnitStats
## (mau do toi, hop lam nen the). Muon doi mau thi sua o day.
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

## Vien chay theo frame animation cua Skin -> dong bo lai khi dang hien.
func _process(_delta: float) -> void:
	if outline != null and outline.visible:
		_sync()

func apply_stats(stats: UnitStats) -> void:
	rarity = stats.rarity  # setter tu ap dung (luon hien, bat ke show_on_ready)

func set_rarity(value: UnitStats.Rarity) -> void:
	rarity = value
	if is_node_ready() and (show_on_ready or _material != null):
		_apply()

## Bat vien highlight (hover/chon/keo) — chuan ep03.
## Mac dinh GIU mau rarity, chi tang boost (sang manh theo mau von co).
## Muon doi sang mau khac (vd trang cho o trong) thi tat highlight_use_rarity.
## Tu tao material neu chua co (khi show_on_ready = false).
func highlight() -> void:
	if _highlighted:
		return
	_ensure_material()
	if _material == null:
		return
	# Chua co vien rarity (show_on_ready = false) -> dung mau rarity truoc
	# roi moi highlight, de clear_highlight co cai ma tra ve.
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

## Tat highlight, TAT HAN vien (khong tra ve rarity).
## Muon ve vien rarity thi goi apply_stats() hoac set_rarity().
func clear_highlight() -> void:
	if _material == null or not _highlighted:
		return
	_highlighted = false
	if _tween:
		_tween.kill()
		_tween = null
	_boost = 1.0
	_hide()

## Doi cuong do vien, co chuyen muot. 1.0 = binh thuong.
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

## Chop sang roi ve lai (khi mua, gop, len cap...).
func flash(peak := 2.5, duration := 0.35) -> void:
	if _material == null:
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(func(v: float): _material.set_shader_parameter("boost", v), peak, _boost, duration)\
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)

func _ensure_material() -> void:
	if outline == null or shader == null:
		push_warning("OutlineHighlighter: thieu `outline` (Sprite2D) hoac `shader`.")
		return
	if _material == null or _material.shader != shader:
		_material = ShaderMaterial.new()  # moi unit 1 material rieng de boost/phase doc lap
		_material.shader = shader
		outline.material = _material

func _apply() -> void:
	_ensure_material()
	if _material == null:
		return
	var p: Dictionary = PRESETS[rarity]
	# thickness/glow_size trong PRESETS tinh bang PIXEL SPRITE (1 pixel sprite =
	# `pixel_scale` pixel man hinh), giong ban cu -> nhin y nhu truoc.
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

## Hien vien + dong bo region/frame cho khop frame hien tai cua Skin.
func _show() -> void:
	if outline == null:
		return
	_sync()
	outline.visible = true
	set_process(true)

func _hide() -> void:
	if outline != null:
		outline.material = null
		outline.visible = false
	_material = null
	set_process(false)

## Mo rong region them `pad` pixel sprite de vien/glow ve duoc ra ngoai sprite.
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

func _sync() -> void:
	if skin == null or outline == null or skin.texture == null:
		return
	var tex_size := skin.texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return
	outline.texture = skin.texture
	outline.flip_h = skin.flip_h
	outline.flip_v = skin.flip_v
	# Copy ca transform (vi tri + goc + scale): Skin bi nghieng khi keo/chay
	# (VelocityBasedRotation) nen vien phai nghieng theo, khong thi lech.
	outline.transform = skin.transform
	outline.offset = skin.offset
	var frame := skin.region_rect if skin.region_enabled else Rect2(Vector2.ZERO, tex_size)
	var pad := float(_pad_px())
	# Region cua sprite vien = frame + pad moi ben. Pixel ngoai frame la trong
	# suot va duoc shader dung lam cho ve vien.
	outline.region_enabled = true
	outline.region_rect = Rect2(frame.position - Vector2(pad, pad), frame.size + Vector2(pad, pad) * 2.0)
	if _material != null:
		_material.set_shader_parameter("frame_rect", Vector4(
			frame.position.x / tex_size.x, frame.position.y / tex_size.y,
			frame.size.x / tex_size.x, frame.size.y / tex_size.y))
