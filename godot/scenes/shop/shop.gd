class_name Shop
extends Control
## Shop — cột bên phải màn hình: vàng + 5 thẻ + cụm nút phẳng.
## UI nằm trong shop.tscn (GoldPanel, GoldLabel, GoldIcon, Cards/Card0..4, Reroll, XpButton, XpBar, Lock); vị trí/size/font/text chỉnh trực tiếp trong Inspector. Script chỉ lo dữ liệu: làm mới, mua, khoá shop, cập nhật vàng/XP/level.
## 5 thẻ là 5 CardView dùng lại (set_unit), không instantiate/queue_free mỗi lần làm mới -> không sinh rác, không giật.
## Lưu ý tier 4: 5 thẻ chỉ là số ô hiển thị, không phải giới hạn số bản. Muốn ghép một unit tier 4 cần 27 bản cùng loại trong bể tướng; chỉnh `UnitStats.pool_count` (mặc định 30) chứ không tăng số CardView.
## Bể tướng là ShopPool: mua -> mất một bản, bán unit -> trả lại một bản, hết độ hiếm -> lấy đại.
## Khoá shop: khoá = không tự đổi thẻ khi sang vòng mới (on_round_start). Đổi thưởng (trả vàng) vẫn bấm được — giống TFT.
## Tiền: mỗi số tiền đều là "số rồi icon xu" (chip vàng, giá làm mới, giá +XP, giá thẻ).

signal unit_bought(stats: UnitStats)
signal locked_changed(is_locked: bool)
signal rolled

# --- Icon khoá (icon +XP / giá tiền nằm trong PixelButton của scene).
const PADLOCK := preload("res://assets/ui/padlock.png")
const PADLOCK_OPEN := preload("res://assets/ui/padlock_open.png")

## Ví vàng/XP/level của người chơi.
@export var player_stats: PlayerStats
## Bể tướng để rút thẻ mỗi lần làm mới.
@export var unit_pool: ShopPool
## Nơi sinh unit khi mua. Để trống = tự tìm trong scene.
@export var spawner: UnitSpawner
## Trạng thái ván đấu; dùng để tự làm mới thẻ đầu vòng mới.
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

@export_group("Costs")
## Vàng để làm mới 5 tướng.
@export var reroll_cost := 2
## Vàng để mua XP.
@export var xp_cost := 4
## Số XP nhận được mỗi lần mua.
@export var xp_amount := 4

@export_group("Sounds")
## Âm thanh khi mua tướng.
@export var buy_sound: AudioStream = AudioCues.BUY
## Âm thanh khi làm mới thẻ.
@export var reroll_sound: AudioStream = AudioCues.REROLL
## Âm mua XP: âm ngắn để giữ nút lặp không bị dồn tiếng.
@export var xp_sound: AudioStream = AudioCues.XP
## Âm lên cấp.
@export var level_up_sound: AudioStream = AudioCues.LEVEL_UP

## Đang khoá shop (giữ nguyên thẻ khi sang vòng mới).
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
# Khởi tạo
# ---------------------------------------------------------------------------
## Nối tín hiệu, tự tìm UnitSpawner nếu chưa gán và làm mới 5 thẻ đầu tiên.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_setup_ui()

	# Kéo Shop vào scene là chạy: tự tìm UnitSpawner nếu chưa gán.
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


## Nối tín hiệu + chỉnh style chữ của các nút nằm trong scene.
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
	_reroll_btn.tooltip_text = "Làm mới 5 tướng (%d vàng)" % reroll_cost
	_style_reroll_text()


## Chữ làm mới: viền 1px, shadow không lệch trên/dưới (offset = 0). Cả chữ "Làm mới" và số vàng đều phủ đúng chiều cao nút.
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
## Đổi toàn bộ 5 thẻ (trả bài chưa mua về bể tướng trước).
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


## Đầu vòng mới: tự đổi thẻ miễn phí, trừ khi đang khoá shop. (Giai đoạn trận đấu sẽ gọi hàm này lúc bắt đầu vòng.)
func on_round_start() -> void:
	if locked:
		_on_lock_toggled(false)
		return
	roll()


## Gắn GameState từ spawner/handler nếu chưa được gán sẵn.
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


## Gắn một BattleHandler để nghe kết quả trận và tự làm mới thẻ sau trận.
func connect_battle_handler(handler: BattleHandler) -> void:
	if handler == null:
		return
	if handler.game_state != null and game_state == null:
		game_state = handler.game_state
	if not handler.battle_resolved.is_connected(_on_battle_resolved):
		handler.battle_resolved.connect(_on_battle_resolved)


## Trận kết thúc: sang vòng chuẩn bị thì xử lý đầu vòng (làm mới nếu không khoá).
func _on_battle_resolved(_result: GameState.BattleResult, _summary: Dictionary) -> void:
	if _last_phase == GameState.Phase.PREPARATION:
		return
	_last_phase = GameState.Phase.PREPARATION
	on_round_start()


## GameState đổi phase: vừa kết thúc trận thì xử lý đầu vòng mới.
func _on_game_state_changed() -> void:
	if game_state == null:
		return
	if game_state.current_phase == _last_phase:
		return
	var old_phase := _last_phase
	_last_phase = game_state.current_phase
	if old_phase == GameState.Phase.BATTLE and game_state.current_phase == GameState.Phase.PREPARATION:
		on_round_start()


## Trả một unit vừa bán về bể tướng (nối với SellPlace.unit_sold). Tham số `_gold` chỉ để khớp chữ ký tín hiệu unit_sold(rec, gold).
func return_unit(rec: UnitRec, _gold: int = 0) -> void:
	if rec == null or unit_pool == null:
		return
	unit_pool.add_unit(rec.stats)


## Rút một tướng từ bể theo tỉ lệ độ hiếm của level hiện tại.
func _draw_unit() -> UnitStats:
	var rarity := player_stats.get_random_rarity_for_level()
	return unit_pool.take_random(rarity)


## Trả các thẻ chưa bán về bể trước khi làm mới.
func _put_back_unbought() -> void:
	if unit_pool == null:
		return
	for card: CardView in cards:
		if card.unit_stats != null and not card.sold:
			unit_pool.add_unit(card.unit_stats)


# ---------------------------------------------------------------------------
# Nút
# ---------------------------------------------------------------------------
## Bấm thẻ: mua tướng (sinh unit trước khi trừ vàng để hết chỗ thì không mất tiền oan).
func _on_card_pressed(card: CardView) -> void:
	if player_stats == null or card == null or not card.is_available():
		return
	# Đang kéo unit thì không cho phép mua tướng để tránh tranh chấp vị trí
	if spawner != null and spawner.mover != null and spawner.mover.is_dragging():
		return
	var stats := card.unit_stats
	if stats == null:
		return

	# Sinh unit trước khi trừ vàng: hết chỗ thì không bán (không mất tiền oan).
	# Bench đầy nhưng mua đủ bộ 3 -> UnitSpawner gộp ngay, giống TFT.
	if spawner != null and spawner.buy_unit(stats) == null:
		push_warning("Shop: het cho va khong the gop -> khong mua duoc.")
		return
	player_stats.gold -= card.get_cost()
	card.set_sold(true)
	unit_bought.emit(stats)
	SFXPlayer.play(buy_sound)
	_refresh()


## Bấm làm mới: trừ vàng rồi đổi toàn bộ 5 thẻ.
func _on_reroll_pressed() -> void:
	if player_stats == null or player_stats.gold < reroll_cost:
		return
	player_stats.gold -= reroll_cost
	SFXPlayer.play(reroll_sound)
	roll()


## Bấm mua XP: trừ vàng, cộng XP và phát âm (giữ nút thì lặp).
func _on_xp_pressed() -> void:
	if player_stats == null or player_stats.is_max_level() or player_stats.gold < xp_cost:
		return
	var level_before := player_stats.level
	player_stats.gold -= xp_cost
	player_stats.add_xp(xp_amount)
	SFXPlayer.play(xp_sound)
	if player_stats.level > level_before:
		SFXPlayer.play(level_up_sound)


## Bật/tắt khoá shop và đổi icon/tooltip khoá tương ứng.
func _on_lock_toggled(is_on: bool) -> void:
	locked = is_on
	_lock_btn.button_pressed = is_on
	_lock_btn.icon = PADLOCK if is_on else PADLOCK_OPEN
	if is_on:
		_lock_btn.tooltip_text = "Đã khóa: giữ cửa hàng này cho vòng tiếp theo (bấm để mở khóa)"
	else:
		_lock_btn.tooltip_text = "Khóa cửa hàng: giữ các lựa chọn này cho vòng tiếp theo"
	locked_changed.emit(is_on)


# ---------------------------------------------------------------------------
# Hiển thị
# ---------------------------------------------------------------------------
## Cập nhật vàng, thanh XP, trạng thái nút và các thẻ theo dữ liệu hiện tại.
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
