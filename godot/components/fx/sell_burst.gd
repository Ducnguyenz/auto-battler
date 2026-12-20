class_name SellBurst
extends Node2D
## Hiệu ứng bán unit: con vật tan thành đồng vàng bay lên + số vàng vừa cộng.
## Tách riêng vì lúc bán record bị thu hồi ngay nên phải vẽ một bản sao của con vật bằng node thường trong ~0.45s. Bản sao gồm:
##   Ghost: ColorRect 32x48 + shader sell_dissolve (tan từ chân lên, viền tan to vàng) — không dùng lại MultiMesh/atlas.
##   Coin xN: Sprite2D dùng ảnh coin.png, bay theo quỹ đạo parabol, bẹp ngang theo cos() cho giống đồng xu đang xoay. Giá ≤ 100: N = số vàng vừa bán (1 vàng = 1 đồng), không giới hạn.
##   Kim cương: giá > 100 vàng thì cứ 20 vàng đổi thành một viên kim cương; phần lẻ < 20 vẫn là coin.
##   Gain: Label "+N" trôi lên + mờ dần.
## Cả node tự xoá mình sau LIFETIME giây -> không để rác trong scene. Toạ độ truyền vào là toạ độ local của UnitField.

const DISSOLVE_SHADER := preload("res://shader/sell_dissolve.gdshader")
const COIN_TEXTURE := preload("res://assets/rpg_8x8/rpg_8x8/individual_8x8/coin.png")
## Ảnh viên kim cương, dùng khi giá bán > DIAMOND_GOLD_MIN.
const DIAMOND_TEXTURE := preload("res://assets/rpg_8x8/rpg_8x8/individual_8x8/64bb__azure_water_glyph.png")
const FONT := preload("res://assets/fonts/VT323-Regular.ttf")

## Độ dài cả hiệu ứng (giây) — hết thì node tự xoá.
const LIFETIME := 0.95
## Thời gian con vật tan dần (giây).
const DISSOLVE_TIME := 0.5
## Từ mức vàng này trở lên thì hiệu ứng mới "tung toé" hết cỡ (độ rộng + tốc độ + độ trễ).
## Dưới mức này mọi thứ nhỏ lại theo tỉ lệ số vàng. Mức này chỉ chỉnh độ mạnh hiệu ứng, không giới hạn số coin/kim cương (xem begin()).
const FULL_BURST_GOLD := 10
## Giá bán > mức này mới đổi sang kim cương (100 vàng vẫn bán coin như thường).
const DIAMOND_GOLD_MIN := 100
## Cứ 20 vàng bán được đổi thành một viên kim cương; phần lẻ vẫn là coin.
const GOLD_PER_DIAMOND := 20
## Trọng lực (pixel/giây²) — đồng vàng bay lên rồi rơi xuống.
const GRAVITY := 820.0
## Tốc độ bay lên (pixel/giây): [nhỏ nhất, lớn nhất] khi hiệu ứng "hết cỡ".
const COIN_UP := Vector2(240.0, 400.0)
## Tốc độ bay ngang tối đa (pixel/giây) khi hiệu ứng "hết cỡ".
const COIN_SIDE := 170.0
## Hiệu ứng "nhẹ nhất" (bán 1 vàng) — nội suy lên các số trên theo số vàng bán được.
const COIN_UP_MIN := Vector2(200.0, 230.0)
const COIN_SIDE_MIN := 25.0
## Bán kính vùng này đồng vàng ra lúc đầu (pixel), từ nhỏ nhất (1 vàng) đến hết cỡ.
const COIN_SPREAD_X := Vector2(4.0, 16.0)
const COIN_SPREAD_Y := Vector2(26.0, 48.0)
## Độ trễ rải rác tối đa (giây), từ lúc bán 1 vàng đến lúc hết cỡ.
const COIN_DELAY_MAX := Vector2(0.06, 0.32)
## Độ dài đời một đồng (giây) từ lúc nó hiện ra, từ lúc bán 1 vàng đến lúc hết cỡ.
const COIN_LIFE := Vector2(0.55, 0.75)
const COIN_LIFE_FULL := Vector2(0.4, 0.62)
## Kích thước đồng vàng / kim cương: texture 8x8 × 2 = 16 pixel màn hình.
const COIN_SCALE := 2.0
const DIAMOND_SCALE := 2.0
## Cỡ chữ "+N".
const GAIN_FONT_SIZE := 24
## Độ cao chữ "+N" bay lên (pixel).
const GAIN_RISE := 40.0
## Màu vàng của chữ "+N" (giống viền tan trong shader).
const GOLD := Color(1.0, 0.84, 0.32)
## Màu viền chữ (nâu đậm — để đọc cả trên nền sáng).
const GOLD_DARK := Color(0.16, 0.08, 0.02)

var _t := 0.0
var _started := false
var _rng := RandomNumberGenerator.new()
## Số đồng vàng lẻ của lần bán này (không giới hạn khi giá ≤ DIAMOND_GOLD_MIN).
var _coin_count := 1
## Số viên kim cương: chỉ > 0 khi giá bán > DIAMOND_GOLD_MIN.
var _diamond_count := 0
## Độ "mạnh" của hiệu ứng 0..1 (0 = bán 1 vàng, 1 = bán ≥ FULL_BURST_GOLD vàng).
var _power := 0.0

var _ghost: ColorRect
var _ghost_mat: ShaderMaterial
var _ghost_home := Vector2.ZERO
## Mỗi phần tử: { node:Sprite2D, vel:Vector2, spin:float, phase:float, delay:float, life:float }.
## Gồm cả coin lẫn kim cương (tên "_coins" giữ lại để tương thích test cũ).
var _coins: Array[Dictionary] = []
var _gain: Label
var _gain_home := Vector2.ZERO


## Không tự chạy tiến trình cho đến khi begin() được gọi.
func _ready() -> void:
	set_process(false)


## Bắt đầu hiệu ứng tại `at` (toạ độ local của node cha). `snap` lấy từ UnitField.frame_snapshot(rec) — rỗng thì chỉ còn đồng vàng + số tiền.
func begin(at: Vector2, snap: Dictionary, gold: int) -> void:
	if _started:
		return
	_started = true
	_rng.randomize()
	# Giá ≤ 100: 1 vàng = 1 đồng, không giới hạn. Giá > 100: cứ 20 vàng đổi thành một viên kim cương, còn lẻ < 20 vẫn bán coin như thường.
	var total_gold := maxi(gold, 1)
	_coin_count = total_gold
	_diamond_count = 0
	if total_gold > DIAMOND_GOLD_MIN:
		_diamond_count = floori(float(total_gold) / float(GOLD_PER_DIAMOND))
		_coin_count = total_gold % GOLD_PER_DIAMOND
	_power = clampf(float(total_gold) / float(FULL_BURST_GOLD), 0.0, 1.0)
	_build_ghost(at, snap)
	_build_coins(at)
	_build_gain(at, gold)
	set_process(true)


## Tiến thời gian hiệu ứng và cập nhật từng lớp.
func _process(delta: float) -> void:
	_t += delta
	_tick_ghost()
	_tick_coins(delta)
	_tick_gain()
	if _t >= LIFETIME:
		queue_free()


# ---------------------------------------------------------------------------
# Bản sao con vật
# ---------------------------------------------------------------------------
## Vẽ lại đúng frame đang hiện của con vật (sheet + cột/hàng) rồi cho tan dần.
## Dùng ColorRect (không phải Sprite2D + region) để UV luôn là 0..1 — xem shader.
func _build_ghost(at: Vector2, snap: Dictionary) -> void:
	var sheet: Texture2D = snap.get("sheet")
	if sheet == null:
		return
	var frame_px := Vector2(UnitSkin.FRAME_W, UnitSkin.FRAME_H)
	var sheet_px := Vector2(sheet.get_size())
	if sheet_px.x <= 0.0 or sheet_px.y <= 0.0:
		return
	var cell := Vector2(int(snap.get("col", 0)), int(snap.get("row", 0)))
	var lo := cell * frame_px / sheet_px
	var hi := (cell + Vector2.ONE) * frame_px / sheet_px

	_ghost_mat = ShaderMaterial.new()
	_ghost_mat.shader = DISSOLVE_SHADER
	_ghost_mat.set_shader_parameter("sheet", sheet)
	_ghost_mat.set_shader_parameter("uv_rect", Vector4(lo.x, lo.y, hi.x, hi.y))
	_ghost_mat.set_shader_parameter("frame_px", frame_px)
	_ghost_mat.set_shader_parameter("flip", 1.0 if bool(snap.get("flip", false)) else 0.0)
	_ghost_mat.set_shader_parameter("seed", _rng.randf() * 100.0)
	_ghost_mat.set_shader_parameter("progress", 0.0)

	_ghost = ColorRect.new()
	_ghost.name = "Ghost"
	# Control nằm trong Node2D: phải IGNORE chuột, không thì nó ăn luôn click của unit.
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost.size = frame_px * UnitField.SCALE
	_ghost_home = at + UnitField.SPRITE_OFFSET - _ghost.size * 0.5
	_ghost.position = _ghost_home
	_ghost.material = _ghost_mat
	add_child(_ghost)


## Cập nhật bản sao con vật: nhấc lên + mờ dần ở cuối.
func _tick_ghost() -> void:
	if _ghost == null:
		return
	var p := clampf(_t / DISSOLVE_TIME, 0.0, 1.0)
	_ghost_mat.set_shader_parameter("progress", p)
	# Nhấc lên + mờ dần ở cuối: cảm giác "bay lên khỏi xác".
	_ghost.position = _ghost_home + Vector2(0.0, -14.0 * p)
	_ghost.modulate.a = 1.0 - smoothstep(0.8, 1.0, p)


# ---------------------------------------------------------------------------
# Đồng vàng / kim cương
# ---------------------------------------------------------------------------
## Tạo các đồng vàng/kim cương bay ra từ vị trí bán.
func _build_coins(at: Vector2) -> void:
	# Nội suy từ "bán 1 vàng" đến "bán ≥ FULL_BURST_GOLD vàng" theo `_power`.
	var side := lerpf(COIN_SIDE_MIN, COIN_SIDE, _power)
	var up := Vector2(
		lerpf(COIN_UP_MIN.x, COIN_UP.x, _power),
		lerpf(COIN_UP_MIN.y, COIN_UP.y, _power))
	var spread_x := lerpf(COIN_SPREAD_X.x, COIN_SPREAD_X.y, _power)
	var spread_y := lerpf(COIN_SPREAD_Y.x, COIN_SPREAD_Y.y, _power)
	var delay_max := lerpf(COIN_DELAY_MAX.x, COIN_DELAY_MAX.y, _power)
	var life := Vector2(
		lerpf(COIN_LIFE.x, COIN_LIFE_FULL.x, _power),
		lerpf(COIN_LIFE.y, COIN_LIFE_FULL.y, _power))
	var total := _diamond_count + _coin_count
	for i: int in total:
		var is_diamond := i < _diamond_count
		var index := i if is_diamond else i - _diamond_count
		var node := Sprite2D.new()
		node.name = ("Diamond%d" if is_diamond else "Coin%d") % index
		node.texture = DIAMOND_TEXTURE if is_diamond else COIN_TEXTURE
		node.centered = true
		node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		node.scale = Vector2.ONE * (DIAMOND_SCALE if is_diamond else COIN_SCALE)
		node.z_index = 1
		# Bay ra từ thân con (22x36 quanh gốc chân) chứ không từ một điểm.
		node.position = at + Vector2(
			_rng.randf_range(-spread_x, spread_x),
			_rng.randf_range(-spread_y, -2.0))
		node.visible = false
		add_child(node)
		_coins.append({
			"node": node,
			"vel": Vector2(
				_rng.randf_range(-side, side),
				-_rng.randf_range(up.x, up.y)),
			"spin": _rng.randf_range(7.0, 13.0),
			"phase": _rng.randf_range(0.0, TAU),
			"delay": _rng.randf_range(0.0, delay_max),
			"life": _rng.randf_range(life.x, life.y),
		})


## Cập nhật quỹ đạo parabol của đồng vàng/kim cương.
func _tick_coins(delta: float) -> void:
	for c in _coins:
		var node: Sprite2D = c["node"]
		var age := _t - float(c["delay"])
		if age < 0.0:
			continue
		var life := float(c["life"])
		if age >= life:
			node.visible = false
			continue
		if not node.visible:
			node.visible = true
		var vel: Vector2 = c["vel"]
		vel.y += GRAVITY * delta
		c["vel"] = vel
		node.position += vel * delta
		# Bẹp ngang theo cos -> đồng xu "lật" nhìn thấy hai mặt.
		var sx := absf(cos(age * float(c["spin"]) + float(c["phase"])))
		node.scale = Vector2(COIN_SCALE * (0.18 + 0.82 * sx), COIN_SCALE)
		# Hiện ra nhanh (0.06s) rồi mờ dần ở cuối đời.
		node.modulate.a = minf(age / 0.06, 1.0) * (1.0 - smoothstep(life * 0.55, life, age))


# ---------------------------------------------------------------------------
# Chữ "+N"
# ---------------------------------------------------------------------------
## Tạo nhãn "+N" vàng ở vị trí bán.
func _build_gain(at: Vector2, gold: int) -> void:
	_gain = Label.new()
	_gain.name = "Gain"
	_gain.text = "+%d" % gold
	_gain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gain.z_index = 2
	_gain.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gain.add_theme_font_override("font", FONT)
	_gain.add_theme_font_size_override("font_size", GAIN_FONT_SIZE)
	_gain.add_theme_color_override("font_color", GOLD)
	_gain.add_theme_color_override("font_outline_color", GOLD_DARK)
	_gain.add_theme_constant_override("outline_size", 4)
	add_child(_gain)
	# Phải biết kích thước chữ để canh giữa con vật (1 chữ số / 2 chữ số khác nhau).
	var size := _gain.get_combined_minimum_size()
	if size.x <= 0.0 or size.y <= 0.0:
		size = Vector2(60.0, 26.0)  # font chua nap kip -> kich thuoc tam
	_gain.size = size
	_gain.pivot_offset = size * 0.5
	_gain_home = at + Vector2(-size.x * 0.5, -58.0 - size.y * 0.5)
	_gain.position = _gain_home


## Cập nhật nhãn "+N": hiện ra hơi phồng lên rồi trôi lên đều.
func _tick_gain() -> void:
	if _gain == null:
		return
	# Hiện ra hơi phồng lên rồi co lại (0..0.16s), sau đó trôi lên đều.
	var pop := 1.0 + 0.3 * (1.0 - _ease_out(minf(_t / 0.16, 1.0)))
	_gain.scale = Vector2(pop, pop)
	_gain.position = _gain_home + Vector2(0.0, -GAIN_RISE * _ease_out(minf(_t / 0.7, 1.0)))
	_gain.modulate.a = 1.0 - smoothstep(0.55, 0.95, _t / LIFETIME)


## Giảm tốc kiểu ease-out (nhanh lúc đầu, chậm dần).
func _ease_out(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 2.0)
