class_name Shop
extends Control
## SHOP — cot ben phai man hinh, kieu ep8: VANG + 5 the + cum nut phang.
##
## Khac bai giang (ep8 goc):
##   1. 5 the la 5 CardView DUNG LAI (set_unit), khong instantiate/queue_free moi
##      lan roll nhu SceneSpawner -> roll khong sinh rac, khong giat.
##   2. The + nut + thanh XP ve bang shader: khong co Panel/Border/StyleBox
##      cho tung the / tung trang thai.
##   3. Be tuong la ShopPool (data/shop/shop_pool.gd): mua -> mat 1 ban, ban unit
##      -> tra lai 1 ban (SellPlace.unit_sold -> return_unit), het do hiem -> lay dai.
##   4. Khoa shop: khoa = KHONG tu doi tuong khi sang vong moi (on_round_start).
##      Doi thuong (tra vang) van bam duoc — giong TFT.
##   5. Vang + XP + cap hien thi ngay tren shop (bai giang tach 3 scene roi rac:
##      GoldDisplay / XPTracker / RerollButton / XPButton).
##
## Bo cuc (cot 144 px; shop BAM DAY, cach day 8 px; tat ca goc VUONG, vien 1 px):
##   [ 🪙 51 ]                    [LOCK]  <- mac dinh ben phai: gold trai, lock phai
##   [ the 1 ]
##   [ the 2 ]  ... 5 the 144x100, cach 4 px
##   [ the 5 ]
##   [ reroll 144x32                   ]
##   [+XP 4] [ xp bar + lvl: N 144x38 ]  <- +XP ngang nam ngoai cot
##
## `side` = Right/Left: ben trai thi lat guong ca cot (gold/lock, sprite/gia,
## +XP, thanh XP) chu khong chi doi x. Chon trong Inspector truoc khi chay.
##
## Tai sao @export `spawner`: mua the -> sinh unit qua UnitSpawner (bench truoc).
## Khong co spawner thi shop van chay (chi khong sinh unit) — tien loi khi test UI.

signal unit_bought(stats: UnitStats)
signal locked_changed(is_locked: bool)
signal rolled

# --- Vi tri cot shop (px man hinh). Viewport 1080x720, cach mep 8 px.
const MARGIN := 8.0
const SIDE_RIGHT := 0
const SIDE_LEFT := 1
const W := 144.0
const GAP := 4.0

## Chon truoc khi chay (Inspector). Ben trai se lat guong bo cuc ben trong.
@export_enum("Right", "Left") var side := SIDE_RIGHT
var _x := 0.0
var _y := 0.0

# --- Hang tren: chip vang sat trai, nut khoa goc phai.
const GOLD_Y := 4.0
const GOLD_W := 84.0
## Khoa vuong 32x32 nhu cu; chip vang cao bang khoa.
const LOCK_SIZE := 32.0
const GOLD_H := LOCK_SIZE
const HEAD_FONT := 32

# --- 5 the.
const CARD_BODY := Vector2(W, 100.0)
## The ve full rect (khong le bong do) -> pad = 0.
const CARD_PAD := 0.0
const CARD_GAP := 4.0
const CARD_Y := 40.0

# --- Duoi: reroll full ngang, roi thanh XP full ngang.
## +XP la o ngang nam NGOAI cot; gia 32 px nam cung hang.
const BOTTOM_Y := 560.0
const REROLL_H := 32.0
const XP_BAR_Y := BOTTOM_Y + REROLL_H + GAP
const XP_BAR_H := 38.0
const XP_BTN_SIZE := Vector2(66.0, 48.0)
const XP_BTN_Y := XP_BAR_Y + XP_BAR_H - XP_BTN_SIZE.y

const CHIP_BG := Color(0.0, 0.0, 0.0, 0.58)
## Vien mong de chip vang van thay ro tren nen shop.
const CHIP_BORDER := Color(0.18, 0.22, 0.29, 1.0)
const GOLD_COLOR := Color(1.0, 0.8392, 0.3216)
const BTN_BORDER := Color(0.72, 0.76, 0.82)

# --- Icon: lay tu pack res://assets/rpg_8x8 (8x8) + 2 icon o khoa tu ve.
const COIN := preload("res://assets/rpg_8x8/rpg_8x8/individual_8x8/coin.png")
const PADLOCK := preload("res://assets/ui/padlock.png")
const PADLOCK_OPEN := preload("res://assets/ui/padlock_open.png")

const SHADER := preload("res://shader/pixel_frame.gdshader")
const FONT := preload("res://assets/fonts/m5x7.ttf")

@export var player_stats: PlayerStats
@export var unit_pool: ShopPool
@export var spawner: UnitSpawner

@export_group("Gia")
## Vang de doi 5 tuong.
@export var reroll_cost := 2
## Vang de mua XP.
@export var xp_cost := 4
## So XP nhan duoc.
@export var xp_amount := 4

@export_group("The")
@export var cards_count := 5

## Dang khoa shop (giu nguyen the khi sang vong moi).
var locked := false
var cards: Array[CardView] = []

var _gold_label: Label
var _gold_icon: TextureRect
var _xp_bar: XpBar
var _reroll_btn: PixelButton
var _xp_btn: PixelButton
var _lock_btn: PixelButton


# ---------------------------------------------------------------------------
# Khoi tao
# ---------------------------------------------------------------------------
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()

	# Keo Shop vao scene la chay: tu tim UnitSpawner neu chua gan.
	if spawner == null:
		var root := get_tree().current_scene
		if root != null:
			spawner = root.find_child("UnitSpawner", true, false) as UnitSpawner

	if player_stats == null or unit_pool == null:
		push_warning("Shop: thieu `player_stats` hoac `unit_pool` -> khong roll duoc.")
		return

	unit_pool.generate()
	player_stats.changed.connect(_refresh)
	_refresh()
	roll()


func _origin_x() -> float:
	if side == SIDE_LEFT:
		return MARGIN
	return get_viewport_rect().size.x - MARGIN - W


## Shop bam day: top cua hang gold duoc tinh tu day man hinh di len.
func _origin_y() -> float:
	var block_h := (XP_BAR_Y + XP_BAR_H) - GOLD_Y
	return get_viewport_rect().size.y - MARGIN - block_h


func _build_ui() -> void:
	_x = _origin_x()
	_y = _origin_y()

	# --- Hang tren: gold + lock doi ben theo `side`.
	var gold_x := _x if side == SIDE_RIGHT else _x + W - GOLD_W
	_panel(Rect2(Vector2(gold_x, _y), Vector2(GOLD_W, GOLD_H)),
		CHIP_BG, CHIP_BORDER, 1.0)
	var coin_x := gold_x + 6.0
	var gold_label_x := gold_x + 34.0
	var gold_align := HORIZONTAL_ALIGNMENT_LEFT
	if side == SIDE_LEFT:
		coin_x = gold_x + GOLD_W - 6.0 - 24.0
		gold_label_x = gold_x + 4.0
		gold_align = HORIZONTAL_ALIGNMENT_RIGHT
	_gold_icon = _icon(self, COIN,
		Vector2(coin_x, _y + (GOLD_H - 24.0) * 0.5), 3.0)
	_gold_label = _label(Vector2(gold_label_x, _y),
		Vector2(GOLD_W - 34.0 - 4.0, GOLD_H),
		"0", HEAD_FONT, GOLD_COLOR, gold_align)

	# Nut khoa: doi goc theo `side`.
	var lock_x := _x if side == SIDE_LEFT else _x + W - LOCK_SIZE
	_lock_btn = _button(Vector2(lock_x, _y),
		Vector2(LOCK_SIZE, LOCK_SIZE), "", "",
		PADLOCK_OPEN, "Khóa shop: giữ nguyên khi sang vòng mới", true, 3.0)
	_lock_btn.toggle_mode = true
	_lock_btn.toggled.connect(_on_lock_toggled)

	# --- 5 the (dung lai, khong tao moi moi lan roll)
	var step := CARD_BODY.y + CARD_GAP
	for i in cards_count:
		var card := CardView.new()
		card.name = "Card%d" % i
		card.mirror = side == SIDE_LEFT
		card.size = CARD_BODY + Vector2(CARD_PAD, CARD_PAD) * 2.0
		card.position = Vector2(_x - CARD_PAD,
			_y + (CARD_Y - GOLD_Y) + i * step - CARD_PAD)
		card.pressed.connect(_on_card_pressed)
		add_child(card)
		cards.append(card)

	# --- Duoi: reroll full ngang; thanh XP full ngang; +XP nam ngoai cot.
	_reroll_btn = _button(Vector2(_x, _y + (BOTTOM_Y - GOLD_Y)),
		Vector2(W, REROLL_H), "reroll %d" % reroll_cost, "", null,
		"Đổi 5 tướng (%d vàng)" % reroll_cost, false, 2.0, 32)
	_reroll_btn.pressed.connect(_on_reroll_pressed)

	var xp_btn_x := _x + W + GAP if side == SIDE_LEFT else _x - XP_BTN_SIZE.x - GAP
	_xp_btn = _button(Vector2(xp_btn_x, _y + (XP_BTN_Y - GOLD_Y)), XP_BTN_SIZE, "+XP",
		str(xp_cost), null, "Mua %d XP (%d vàng)" % [xp_amount, xp_cost],
		false, 2.0, 32, 32, side == SIDE_LEFT)
	_xp_btn.pressed.connect(_on_xp_pressed)

	_xp_bar = XpBar.new()
	_xp_bar.name = "XpBar"
	_xp_bar.mirror = side == SIDE_LEFT
	_xp_bar.position = Vector2(_x, _y + (XP_BAR_Y - GOLD_Y))
	_xp_bar.size = Vector2(W, XP_BAR_H)
	add_child(_xp_bar)


# ---------------------------------------------------------------------------
# Roll
# ---------------------------------------------------------------------------
## Doi toan bo 5 the (tra bai chua mua ve be tuong truoc).
func roll() -> void:
	if player_stats == null or unit_pool == null:
		return
	_put_back_unbought()
	for card: CardView in cards:
		var stats := _draw_unit()
		card.set_sold(false)
		card.set_unit(stats)
		card.visible = stats != null
		if stats != null:
			card.refresh(player_stats.gold)
	rolled.emit()


## Dau vong moi: tu doi tuong mien phi, TRU KHI dang khoa shop.
## (Giai doan tran dau se goi ham nay luc bat dau vong.)
func on_round_start() -> void:
	if locked:
		return
	roll()


## Tra 1 unit vua ban ve be tuong (noi voi SellPlace.unit_sold).
## Tham so `_gold` la de khop chu ky tin hieu unit_sold(rec, gold).
func return_unit(rec: UnitRec, _gold: int = 0) -> void:
	if rec == null or unit_pool == null:
		return
	unit_pool.add_unit(rec.stats)


func _draw_unit() -> UnitStats:
	var rarity := player_stats.get_random_rarity_for_level()
	return unit_pool.take_random(rarity)


func _put_back_unbought() -> void:
	if unit_pool == null:
		return
	for card: CardView in cards:
		if card.unit_stats != null and not card.sold:
			unit_pool.add_unit(card.unit_stats)


# ---------------------------------------------------------------------------
# Nut
# ---------------------------------------------------------------------------
func _on_card_pressed(card: CardView) -> void:
	if player_stats == null or card == null or not card.is_available():
		return
	var stats := card.unit_stats
	if stats == null:
		return
	# Sinh unit TRUOC khi tru vang: het cho thi khong ban (khong mat tien oan).
	if spawner != null and spawner.spawn_unit(stats) == null:
		push_warning("Shop: het cho (bench + arena deu day) -> khong mua duoc.")
		return
	player_stats.gold -= card.get_cost()
	card.set_sold(true)
	unit_bought.emit(stats)
	_refresh()


func _on_reroll_pressed() -> void:
	if player_stats == null or player_stats.gold < reroll_cost:
		return
	player_stats.gold -= reroll_cost
	roll()


func _on_xp_pressed() -> void:
	if player_stats == null or player_stats.is_max_level() or player_stats.gold < xp_cost:
		return
	player_stats.gold -= xp_cost
	player_stats.add_xp(xp_amount)


func _on_lock_toggled(is_on: bool) -> void:
	locked = is_on
	_lock_btn.button_pressed = is_on
	_lock_btn.icon = PADLOCK if is_on else PADLOCK_OPEN
	if is_on:
		_lock_btn.tooltip_text = "Đang khóa: giữ nguyên shop khi sang vòng (bấm để mở)"
	else:
		_lock_btn.tooltip_text = "Khóa shop: giữ nguyên khi sang vòng mới"
	locked_changed.emit(is_on)


# ---------------------------------------------------------------------------
# Hien thi
# ---------------------------------------------------------------------------
func _refresh() -> void:
	if player_stats == null or _gold_label == null:
		return
	_gold_label.text = str(player_stats.gold)
	_xp_bar.set_value(player_stats.xp, player_stats.get_xp_requirement())
	_xp_bar.set_level(player_stats.level)

	var at_max := player_stats.is_max_level()
	_reroll_btn.disabled = player_stats.gold < reroll_cost
	_xp_btn.disabled = at_max or player_stats.gold < xp_cost
	_xp_btn.text = "MAX" if at_max else "+XP"
	_xp_btn.subtext = "" if at_max else str(xp_cost)

	for card: CardView in cards:
		card.refresh(player_stats.gold)


# ---------------------------------------------------------------------------
# Helper dung UI
# ---------------------------------------------------------------------------
func _panel(rect: Rect2, bg: Color = CHIP_BG, border: Color = Color.TRANSPARENT,
		border_px := 0.0) -> ColorRect:
	var panel := ColorRect.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("frame_px", rect.size)
	mat.set_shader_parameter("pixel", 1.0)
	mat.set_shader_parameter("border", border_px)
	mat.set_shader_parameter("bg_color", bg)
	mat.set_shader_parameter("border_color", border)
	panel.material = mat
	add_child(panel)
	return panel


func _label(pos: Vector2, siz: Vector2, txt: String, font_size: int, color: Color,
		align: int) -> Label:
	var label := Label.new()
	label.position = pos
	label.size = siz
	label.text = txt
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_constant_override("shadow_outline_size", 0)
	add_child(label)
	return label


func _icon(parent: Control, tex: Texture2D, pos: Vector2, scale: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = tex
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_SCALE
	icon.position = pos
	icon.size = tex.get_size() * scale
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon


func _button(pos: Vector2, siz: Vector2, txt: String, sub: String, tex: Texture2D,
		tip: String, vertical: bool, icon_scale := 2.0, font_size := 16,
		sub_size := 14, mirror := false) -> PixelButton:
	var button := PixelButton.new()
	button.position = pos
	button.size = siz
	button.vertical = vertical
	button.mirror = mirror
	button.text = txt
	button.subtext = sub
	button.icon = tex
	button.icon_scale = icon_scale
	button.font_size = font_size
	button.sub_font_size = sub_size
	button.accent = BTN_BORDER
	button.tooltip_text = tip
	add_child(button)
	return button
