class_name SellBurst
extends Node2D
## HIEU UNG BAN UNIT: con vat tan thanh dong vang bay len + so vang vua cong.
##
## VI SAO TACH RIENG: luc ban, record bi thu hoi ngay (UnitField khong con ve no
## nua — xem UnitSpawner.despawn) nen phai ve 1 BAN SAO cua con vat bang node
## thuong trong ~0.45s. Ban sao chi gom:
##   Ghost  : ColorRect 32x48 + shader/sell_dissolve.gdshader (tan tu chan len,
##            vien tan to vang) — KHONG dung lai MultiMesh/atlas.
##   Coin xN: Sprite2D dung anh coin.png, bay len theo van parabol, be ngang theo
##            cos() cho giong dong xu dang xoay. Khi gia <= 100: N = SO VANG vua
##            ban (1 vang = 1 dong), khong gioi han — ban 27 vang thi 27 dong.
##   Kim cuong: khi gia ban > 100 vang, cu 20 vang doi thanh 1 vien kim cuong
##            (anh 64bb__azure_water_glyph.png); phan le < 20 van ban coin.png.
##   Gain   : Label "+N" (font assets/fonts/m5x7.ttf) troi len + mo dan.
## Ca node tu xoa minh sau LIFETIME giay -> khong de rac trong scene.
##
## Cach dung (SellPlace lo, xem components/sell_place.gd):
##   var fx := SellBurst.new()
##   add_child(fx)
##   fx.begin(pos_local, UnitField.frame_snapshot(rec), gold)
##
## `pos_local` la toa do LOCAL cua goc chan unit (UnitRec.pos doi sang local):
## hieu ung tu cong SPRITE_OFFSET de ve dung tam nhan vat.

const DISSOLVE_SHADER := preload("res://shader/sell_dissolve.gdshader")
const COIN_TEXTURE := preload("res://assets/rpg_8x8/rpg_8x8/individual_8x8/coin.png")
## Anh vien kim cuong, dung khi gia ban > DIAMOND_GOLD_MIN.
const DIAMOND_TEXTURE := preload("res://assets/rpg_8x8/rpg_8x8/individual_8x8/64bb__azure_water_glyph.png")
const FONT := preload("res://assets/fonts/m5x7.ttf")

## Do dai ca hieu ung (giay) — het thi node tu xoa.
const LIFETIME := 0.95
## Thoi gian con vat tan dan (giay).
const DISSOLVE_TIME := 0.5
## Tu muc vang nay tro len thi hieu ung moi "tung toe" het co (do rong + toc do +
## do tre). Duoi muc nay moi thu nho lai theo ti le so vang. Muc nay chi chinh
## do manh hieu ung, khong gioi han so coin/kim cuong (xem begin()).
const FULL_BURST_GOLD := 10
## Gia ban > muc nay moi doi sang kim cuong (100 vang van ban coin nhu thuong).
const DIAMOND_GOLD_MIN := 100
## Cu 20 vang ban duoc doi thanh 1 vien kim cuong; phan le van la coin.
const GOLD_PER_DIAMOND := 20
## Trong luc (pixel/giay^2) — dong vang bay len roi roi xuong.
const GRAVITY := 820.0
## Toc do bay len (pixel/giay): [nho nhat, lon nhat] khi hieu ung "het co".
const COIN_UP := Vector2(240.0, 400.0)
## Toc do bay ngang toi da (pixel/giay) khi hieu ung "het co".
const COIN_SIDE := 170.0
## Hieu ung "nhe nhat" (ban 1 vang) — noi suy len cac so tren theo so vang ban duoc.
const COIN_UP_MIN := Vector2(200.0, 230.0)
const COIN_SIDE_MIN := 25.0
## Ban kinh vung nay dong vang ra luc dau (pixel), tu nho nhat (1 vang) den het co.
const COIN_SPREAD_X := Vector2(4.0, 16.0)
const COIN_SPREAD_Y := Vector2(26.0, 48.0)
## Do tre rai rac toi da (giay), tu luc ban 1 vang den luc het co.
const COIN_DELAY_MAX := Vector2(0.06, 0.32)
## Do dai doi 1 dong (giay) tu luc no hien ra, tu luc ban 1 vang den luc het co.
const COIN_LIFE := Vector2(0.55, 0.75)
const COIN_LIFE_FULL := Vector2(0.4, 0.62)
## Kich thuoc dong vang / kim cuong: texture 8x8 * 2 = 16 pixel man hinh.
const COIN_SCALE := 2.0
const DIAMOND_SCALE := 2.0
## Co chu "+N".
const GAIN_FONT_SIZE := 24
## Do cao chu "+N" bay len (pixel).
const GAIN_RISE := 40.0
## Mau vang cua chu "+N" (giong vien tan trong shader).
const GOLD := Color(1.0, 0.84, 0.32)
## Mau vien chu (nau dam — de doc ca tren nen sang).
const GOLD_DARK := Color(0.16, 0.08, 0.02)

var _t := 0.0
var _started := false
var _rng := RandomNumberGenerator.new()
## So dong vang le cua lan ban nay (khong gioi han khi gia <= DIAMOND_GOLD_MIN).
var _coin_count := 1
## So vien kim cuong: chi > 0 khi gia ban > DIAMOND_GOLD_MIN.
var _diamond_count := 0
## Do "manh" cua hieu ung 0..1 (0 = ban 1 vang, 1 = ban >= FULL_BURST_GOLD vang).
var _power := 0.0

var _ghost: ColorRect
var _ghost_mat: ShaderMaterial
var _ghost_home := Vector2.ZERO
## Moi phan tu: { node:Sprite2D, vel:Vector2, spin:float, phase:float, delay:float, life:float }
## Gom ca coin lan kim cuong (ten "_coins" giu lai de tuong thich test cu).
var _coins: Array[Dictionary] = []
var _gain: Label
var _gain_home := Vector2.ZERO


func _ready() -> void:
	set_process(false)


## Bat dau hieu ung tai `at` (toa do LOCAL cua node cha). `snap` lay tu
## UnitField.frame_snapshot(rec) — rong thi chi con dong vang + so tien.
func begin(at: Vector2, snap: Dictionary, gold: int) -> void:
	if _started:
		return
	_started = true
	_rng.randomize()
	# Gia <= 100: 1 vang = 1 dong, khong gioi han. Gia > 100: cu 20 vang doi
	# thanh 1 vien kim cuong, con le < 20 van ban coin nhu thuong.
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


func _process(delta: float) -> void:
	_t += delta
	_tick_ghost()
	_tick_coins(delta)
	_tick_gain()
	if _t >= LIFETIME:
		queue_free()


# ---------------------------------------------------------------------------
# Ban sao con vat
# ---------------------------------------------------------------------------
## Ve lai dung frame dang hien cua con vat (sheet + cot/hang) roi cho tan dan.
## Dung ColorRect (khong phai Sprite2D + region) de UV LUON la 0..1 — xem shader.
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
	# Control nam trong Node2D: phai IGNORE chuot, khong thi no an luon click cua unit.
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost.size = frame_px * UnitField.SCALE
	_ghost_home = at + UnitField.SPRITE_OFFSET - _ghost.size * 0.5
	_ghost.position = _ghost_home
	_ghost.material = _ghost_mat
	add_child(_ghost)


func _tick_ghost() -> void:
	if _ghost == null:
		return
	var p := clampf(_t / DISSOLVE_TIME, 0.0, 1.0)
	_ghost_mat.set_shader_parameter("progress", p)
	# Nhac len + mo dan o cuoi: cam giac "bay len khoi xac".
	_ghost.position = _ghost_home + Vector2(0.0, -14.0 * p)
	_ghost.modulate.a = 1.0 - smoothstep(0.8, 1.0, p)


# ---------------------------------------------------------------------------
# Dong vang / kim cuong
# ---------------------------------------------------------------------------
func _build_coins(at: Vector2) -> void:
	# Noi suy tu "ban 1 vang" den "ban >= FULL_BURST_GOLD vang" theo `_power`.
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
		# Bay ra tu THAN con (22x36 quanh goc chan) chu khong tu 1 diem.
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
		# Be ngang theo cos -> dong xu "lat" nhin thay 2 mat.
		var sx := absf(cos(age * float(c["spin"]) + float(c["phase"])))
		node.scale = Vector2(COIN_SCALE * (0.18 + 0.82 * sx), COIN_SCALE)
		# Hien ra nhanh (0.06s) roi mo dan o cuoi doi.
		node.modulate.a = minf(age / 0.06, 1.0) * (1.0 - smoothstep(life * 0.55, life, age))


# ---------------------------------------------------------------------------
# Chu "+N"
# ---------------------------------------------------------------------------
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
	# Phai biet kich thuoc chu de canh GIUA con vat (1 chu so / 2 chu so khac nhau).
	var size := _gain.get_combined_minimum_size()
	if size.x <= 0.0 or size.y <= 0.0:
		size = Vector2(60.0, 26.0)  # font chua nap kip -> kich thuoc tam
	_gain.size = size
	_gain.pivot_offset = size * 0.5
	_gain_home = at + Vector2(-size.x * 0.5, -58.0 - size.y * 0.5)
	_gain.position = _gain_home


func _tick_gain() -> void:
	if _gain == null:
		return
	# Hien ra hoi phong len roi co lai (0..0.16s), sau do troi len deu.
	var pop := 1.0 + 0.3 * (1.0 - _ease_out(minf(_t / 0.16, 1.0)))
	_gain.scale = Vector2(pop, pop)
	_gain.position = _gain_home + Vector2(0.0, -GAIN_RISE * _ease_out(minf(_t / 0.7, 1.0)))
	_gain.modulate.a = 1.0 - smoothstep(0.55, 0.95, _t / LIFETIME)


## Giam toc kieu ease-out (nhanh luc dau, cham dan).
func _ease_out(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 2.0)
