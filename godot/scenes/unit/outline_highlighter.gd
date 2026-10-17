@tool
class_name OutlineHighlighter
extends Node
## Vien cho CanvasGroup (Visuals): tu theo rarity cua unit + highlight khi
## hover/chon/keo tha (chuan ep03: highlight() / clear_highlight()).
## Cach dung:
##   1. Them node nay lam con cua Unit (ten OutlineHighlighter).
##   2. Keo node Visuals (CanvasGroup) vao `target` (de trong thi tu tim "../Visuals").
##   3. Keo file rarity_outline.gdshader vao `shader`.
##   4. Trong code Unit:  $OutlineHighlighter.apply_stats(stats)
##   5. Hover/chon:  $OutlineHighlighter.highlight()  /  .clear_highlight()
##   6. Mua/gop unit:  $OutlineHighlighter.flash()

@export var target: CanvasGroup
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
## Do day vien khi highlight (pixel man hinh). -1 = giu nguyen cua rarity.
@export_range(-1, 8) var highlight_thickness := -1
## Cuong do vien khi highlight (nhan voi boost hien tai).
@export var highlight_boost := 1.8
## Moi pixel sprite bang bao nhieu pixel man hinh (sprite scale 2 -> 2).
## Do day vien va glow trong PRESETS tinh theo pixel sprite, nhan voi so nay.
@export var pixel_scale := 2.0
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
	if target == null:
		target = get_node_or_null("../Visuals") as CanvasGroup
	if randomize_phase:
		_phase = randf() * 20.0
	if show_on_ready:
		_apply()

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
		_material.set_shader_parameter("thickness", highlight_thickness)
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
	if target != null:
		target.material = null
	_material = null

## Doi cuong do vien, co chuyen muot. 1.0 = binh thuong.
func set_boost(value: float, duration := 0.12) -> void:
	if _material == null:
		_boost = value
		return
	if _tween:
		_tween.kill()
	var from := _boost
	_boost = value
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
	# TODO(tam tat): material tren CanvasGroup khong lay duoc mask sprite
	# (TEXTURE ben trong group da opaque) nen ve ra hop mau thay vi vien.
	# Can doi cach: hoac Sprite2g phu phong to sau Skin, hoac sua lai shader.
	return
	if target == null or shader == null:
		push_warning("OutlineHighlighter: thieu target (CanvasGroup) hoac shader.")
		return
	if _material == null or _material.shader != shader:
		_material = ShaderMaterial.new()  # moi unit 1 material rieng de boost/phase doc lap
		_material.shader = shader
		target.material = _material

func _apply() -> void:
	_ensure_material()
	if _material == null:
		return
	var p: Dictionary = PRESETS[rarity]
	var thickness_px := int(round(float(p["thickness"]) * pixel_scale))
	var glow_px := float(p["glow_size"]) * pixel_scale

	for key in p:
		if key == "thickness" or key == "glow_size":
			continue
		_material.set_shader_parameter(key, p[key])
	_material.set_shader_parameter("thickness", thickness_px)
	_material.set_shader_parameter("glow_size", maxf(glow_px, 1.0))
	_material.set_shader_parameter("boost", _boost)
	_material.set_shader_parameter("phase", _phase)

	# Mo rong vung cua CanvasGroup de vien/glow khong bi cat
	var margin := int(ceil(float(thickness_px) + glow_px)) + 2
	target.fit_margin = margin
	target.clear_margin = margin
	target.use_mipmaps = false
