class_name Shop
extends Control
## SHOP — cot ben phai man hinh, kieu ep8: VANG + 5 the + cum nut phang.
##
## UI nam trong `shop.tscn` (GoldPanel, GoldLabel, GoldIcon, Cards/Card0..4,
## Reroll, XpButton, XpBar, Lock) -> chinh vi tri / size / font / text truc
## tiep trong Inspector. Script chi lo du lieu: roll, mua, khoa shop,
## cap nhat vang/XP/level.
## CardView / PixelButton / XpBar tu dung node con ben trong (label/icon/nen);
## phan khung, vi tri, size va cac property @export chinh duoc trong scene.
##
## 5 the la 5 CardView DUNG LAI (set_unit), khong instantiate/queue_free moi lan
## roll -> roll khong sinh rac, khong giat.
##
## LUU Y tier 4: 5 the chi la so o hien thi, KHONG phai gioi han so ban.
## Muon ghep 1 unit tier 4 can 27 ban cung loai trong be tuong; chinh
## `UnitStats.pool_count` (mac dinh 30) chu khong phai tang so CardView.
##
## Be tuong la ShopPool (data/shop/shop_pool.gd): mua -> mat 1 ban, ban unit
## -> tra lai 1 ban (SellPlace.unit_sold -> return_unit), het do hiem -> lay dai.
##
## Khoa shop: khoa = KHONG tu doi tuong khi sang vong moi (on_round_start).
## Doi thuong (tra vang) van bam duoc — giong TFT.
##
## TIEN: moi so tien deu la "so roi icon xu" (chip vang, gia reroll, gia +XP, gia the).

signal unit_bought(stats: UnitStats)
signal locked_changed(is_locked: bool)
signal rolled

# --- Icon khoa (icon +XP / gia tien nam trong PixelButton cua scene).
const PADLOCK := preload("res://assets/ui/padlock.png")
const PADLOCK_OPEN := preload("res://assets/ui/padlock_open.png")

@export var player_stats: PlayerStats
@export var unit_pool: ShopPool
@export var spawner: UnitSpawner
@export var game_state: GameState:
	set(value):
		if game_state == value:
			return
		if game_state != null and game_state.changed.is_connected(_on_game_state_changed):
			game_state.changed.disconnect(_on_game_state_changed)
		game_state = value
		if is_inside_tree() and game_state != null:
			_last_phase = game_state.current_phase
			if not game_state.changed.is_connected(_on_game_state_changed):
				game_state.changed.connect(_on_game_state_changed)

@export_group("Gia")
## Vang de doi 5 tuong.
@export var reroll_cost := 2
## Vang de mua XP.
@export var xp_cost := 4
## So XP nhan duoc.
@export var xp_amount := 4

@export_group("Am thanh")
## Mua tuong: tam dung coin_drop.
@export var buy_sound: AudioStream = AudioCues.BUY
@export var reroll_sound: AudioStream = AudioCues.REROLL
## Mua XP: am ngan de giu nut lap khong bi don tieng.
@export var xp_sound: AudioStream = AudioCues.XP
@export var level_up_sound: AudioStream = AudioCues.LEVEL_UP

## Dang khoa shop (giu nguyen the khi sang vong moi).
var locked := false
var cards: Array[CardView] = []
var _last_phase: GameState.Phase = GameState.Phase.PREPARATION

@onready var _gold_label: Label = $GoldLabel
@onready var _cards_root: Control = $Cards
@onready var _reroll_btn: PixelButton = $Reroll
@onready var _xp_btn: PixelButton = $XpButton
@onready var _xp_bar: XpBar = $XpBar
@onready var _lock_btn: PixelButton = $Lock


# ---------------------------------------------------------------------------
# Khoi tao
# ---------------------------------------------------------------------------
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_setup_ui()

	# Keo Shop vao scene la chay: tu tim UnitSpawner neu chua gan.
	if spawner == null:
		var root := get_tree().current_scene
		if root != null:
			spawner = root.find_child("UnitSpawner", true, false) as UnitSpawner

	_setup_game_state()
	_setup_game_state.call_deferred()

	if player_stats == null or unit_pool == null:
		push_warning("Shop: thieu `player_stats` hoac `unit_pool` -> khong roll duoc.")
		return

	unit_pool.generate()
	player_stats.changed.connect(_refresh)
	_refresh()
	roll()


## Noi tin hieu + chinh style chu cua cac nut nam trong scene.
func _setup_ui() -> void:
	for child in _cards_root.get_children():
		if child is CardView:
			var card := child as CardView
			cards.append(card)
			card.pressed.connect(_on_card_pressed)

	_lock_btn.toggle_mode = true
	_lock_btn.toggled.connect(_on_lock_toggled)
	_reroll_btn.pressed.connect(_on_reroll_pressed)
	_xp_btn.pressed.connect(_on_xp_pressed)

	_reroll_btn.subtext = str(reroll_cost)
	_reroll_btn.tooltip_text = "Reroll 5 champions (%d gold)" % reroll_cost
	_style_reroll_text()


## Chu reroll: vien 1 px, shadow khong lech tren/duoi (offset = 0).
## Ca chu "reroll" va so vang deu phu dung chieu cao nut.
func _style_reroll_text() -> void:
	_reroll_btn._label.add_theme_color_override("font_outline_color", Color.BLACK)
	_reroll_btn._label.add_theme_constant_override("outline_size", 1)
	_reroll_btn._label.add_theme_constant_override("shadow_offset_x", 0)
	_reroll_btn._label.add_theme_constant_override("shadow_offset_y", 0)
	for label in [_reroll_btn._label, _reroll_btn._sub]:
		label.anchor_top = 0.0
		label.anchor_bottom = 0.0
		label.offset_top = 0.0
		label.offset_bottom = 0.0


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
		_on_lock_toggled(false)
		return
	roll()


func _setup_game_state() -> void:
	if game_state == null:
		if spawner != null and spawner.game_state != null:
			game_state = spawner.game_state
		else:
			var root := get_tree().current_scene
			if root != null:
				var sp := root.find_child("UnitSpawner", true, false) as UnitSpawner
				if sp != null and sp.game_state != null:
					game_state = sp.game_state
				else:
					var bh := root.find_child("BattleHandler", true, false) as BattleHandler
					if bh != null and bh.game_state != null:
						game_state = bh.game_state

	if game_state != null:
		_last_phase = game_state.current_phase
		if not game_state.changed.is_connected(_on_game_state_changed):
			game_state.changed.connect(_on_game_state_changed)

	var root := get_tree().current_scene
	if root != null:
		var bh := root.find_child("BattleHandler", true, false) as BattleHandler
		if bh != null:
			connect_battle_handler(bh)


func connect_battle_handler(handler: BattleHandler) -> void:
	if handler == null:
		return
	if handler.game_state != null and game_state == null:
		game_state = handler.game_state
	if not handler.battle_resolved.is_connected(_on_battle_resolved):
		handler.battle_resolved.connect(_on_battle_resolved)


func _on_battle_resolved(_result: GameState.BattleResult, _summary: Dictionary) -> void:
	if _last_phase == GameState.Phase.PREPARATION:
		return
	_last_phase = GameState.Phase.PREPARATION
	on_round_start()


func _on_game_state_changed() -> void:
	if game_state == null:
		return
	if game_state.current_phase == _last_phase:
		return
	var old_phase := _last_phase
	_last_phase = game_state.current_phase
	if old_phase == GameState.Phase.BATTLE and game_state.current_phase == GameState.Phase.PREPARATION:
		on_round_start()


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
	# S02E15 Bugfix 4: Dang keo unit thi khong cho phep mua tuong de tranh tranh chap vi tri
	if spawner != null and spawner.mover != null and spawner.mover.is_dragging():
		return
	var stats := card.unit_stats
	if stats == null:
		return

	# Sinh unit TRUOC khi tru vang: het cho thi khong ban (khong mat tien oan).
	# Bench day nhung mua du bo 3 -> UnitSpawner gop ngay, giong TFT.
	if spawner != null and spawner.buy_unit(stats) == null:
		push_warning("Shop: het cho va khong the gop -> khong mua duoc.")
		return
	player_stats.gold -= card.get_cost()
	card.set_sold(true)
	unit_bought.emit(stats)
	SFXPlayer.play(buy_sound)
	_refresh()


func _on_reroll_pressed() -> void:
	if player_stats == null or player_stats.gold < reroll_cost:
		return
	player_stats.gold -= reroll_cost
	SFXPlayer.play(reroll_sound)
	roll()


func _on_xp_pressed() -> void:
	if player_stats == null or player_stats.is_max_level() or player_stats.gold < xp_cost:
		return
	var level_before := player_stats.level
	player_stats.gold -= xp_cost
	player_stats.add_xp(xp_amount)
	SFXPlayer.play(xp_sound)
	if player_stats.level > level_before:
		SFXPlayer.play(level_up_sound)


func _on_lock_toggled(is_on: bool) -> void:
	locked = is_on
	_lock_btn.button_pressed = is_on
	_lock_btn.icon = PADLOCK if is_on else PADLOCK_OPEN
	if is_on:
		_lock_btn.tooltip_text = "Locked: keep this shop for the next round (click to unlock)"
	else:
		_lock_btn.tooltip_text = "Lock shop: keep these offers for the next round"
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
