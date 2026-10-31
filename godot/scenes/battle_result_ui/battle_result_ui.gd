class_name BattleResultUI
extends Control
## Banner hien thi ket qua thang/thua sau tran dau (chuan TFT).
##
## Dac tinh kien truc:
##   - Co the gan truc tiep vao HUD hoac tu dong bootstrap boi HUDBootstrap.
##   - Lang nghe tin hieu `battle_resolved` tu BattleHandler hoac duoc goi truc tiep qua API:
##     `show_result(result, summary)`, `show_victory()`, `show_defeat()`.
##   - Hieu ung xuat hien pop-in + fade mượt ma bang Tween, khong chiem chuot (mouse_filter = IGNORE).
##   - San sang mo rong cho he thong chuoi thang/thua, thuong vang, va tru mau nguoi choi.

const FONT_BOLD := preload("res://assets/fonts/abaddon_bold.ttf")
const FONT_REGULAR := preload("res://assets/fonts/m5x7.ttf")

const ICON_VICTORY := preload("res://assets/rpg_8x8/rpg_8x8/individual_8x8/64bd__golden_star_badge.png")
const ICON_DEFEAT := preload("res://assets/rpg_8x8/rpg_8x8/individual_8x8/64bg__skull_banner.png")

const SOUND_VICTORY := preload("res://assets/sound/levelup.mp3")
const SOUND_DEFEAT := preload("res://assets/sound/slash.mp3")

@export var battle_handler: BattleHandler:
	set(value):
		if battle_handler == value:
			return
		if battle_handler != null and battle_handler.battle_resolved.is_connected(_on_battle_resolved):
			battle_handler.battle_resolved.disconnect(_on_battle_resolved)
		battle_handler = value
		if is_inside_tree() and battle_handler != null:
			if not battle_handler.battle_resolved.is_connected(_on_battle_resolved):
				battle_handler.battle_resolved.connect(_on_battle_resolved)

## Thoi gian giu banner truoc khi tu mo dan bien mat (giay).
@export var display_duration := 2.4
@export var auto_hide := true

var is_showing := false
var last_shown_result: GameState.BattleResult = GameState.BattleResult.NONE
var current_title := ""
var current_subtitle := ""

var _panel: PanelContainer
var _stylebox: StyleBoxFlat
var _icon_rect: TextureRect
var _title_label: Label
var _subtitle_label: Label
var _sfx_player: AudioStreamPlayer
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	visible = false
	modulate.a = 0.0

	if battle_handler != null:
		if not battle_handler.battle_resolved.is_connected(_on_battle_resolved):
			battle_handler.battle_resolved.connect(_on_battle_resolved)
	else:
		# Tu tim BattleHandler trong scene tree neu chua duoc gan
		var root := get_tree().current_scene
		if root != null:
			var handler := root.find_child("BattleHandler", true, false) as BattleHandler
			if handler != null:
				battle_handler = handler


func _build_ui() -> void:
	if _panel != null:
		return

	# Dinh vi banner o phan tren trung tam man hinh (X: center, Y: 130..220)
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -160.0
	offset_right = 160.0
	offset_top = 130.0
	offset_bottom = 220.0
	pivot_offset = Vector2(160.0, 45.0)

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_stylebox = StyleBoxFlat.new()
	_stylebox.corner_radius_top_left = 6
	_stylebox.corner_radius_top_right = 6
	_stylebox.corner_radius_bottom_left = 6
	_stylebox.corner_radius_bottom_right = 6
	_stylebox.border_width_left = 2
	_stylebox.border_width_top = 2
	_stylebox.border_width_right = 2
	_stylebox.border_width_bottom = 2
	_stylebox.shadow_size = 6
	_stylebox.shadow_color = Color(0, 0, 0, 0.7)
	_panel.add_theme_stylebox_override("panel", _stylebox)
	add_child(_panel)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_panel.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 12)
	margin.add_child(hbox)

	_icon_rect = TextureRect.new()
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_rect.custom_minimum_size = Vector2(36, 36)
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hbox.add_child(_icon_rect)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_child(vbox)

	_title_label = Label.new()
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.add_theme_font_override("font", FONT_BOLD)
	_title_label.add_theme_font_size_override("font_size", 24)
	_title_label.add_theme_constant_override("shadow_offset_x", 1)
	_title_label.add_theme_constant_override("shadow_offset_y", 2)
	_title_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_label.add_theme_font_override("font", FONT_REGULAR)
	_subtitle_label.add_theme_font_size_override("font_size", 16)
	vbox.add_child(_subtitle_label)

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	add_child(_sfx_player)


func _on_battle_resolved(result: GameState.BattleResult, summary: Dictionary) -> void:
	show_result(result, summary)


## Hien thi banner ket qua tran dau theo du lieu summary.
func show_result(result: GameState.BattleResult, summary: Dictionary = {}) -> void:
	_build_ui()
	last_shown_result = result
	is_showing = true

	match result:
		GameState.BattleResult.VICTORY:
			var survivors: int = summary.get("player_survivors", 0)
			var streak: int = summary.get("streak", 1)
			var sub := "%d units survived" % survivors
			if streak > 1:
				sub += " • %d Win Streak!" % streak
			_apply_style(
				"VICTORY",
				sub,
				Color("#ffd24a"),
				Color("#fff2a8"),
				Color(0.08, 0.08, 0.12, 0.92),
				ICON_VICTORY,
				SOUND_VICTORY
			)

		GameState.BattleResult.DEFEAT:
			var enemy_survivors: int = summary.get("enemy_survivors", 0)
			var streak: int = absi(summary.get("streak", -1))
			var sub := "Defeated by %d enemy units" % enemy_survivors
			if streak > 1:
				sub += " • %d Loss Streak" % streak
			_apply_style(
				"DEFEAT",
				sub,
				Color("#ff4d4d"),
				Color("#f5b0b0"),
				Color(0.12, 0.05, 0.05, 0.92),
				ICON_DEFEAT,
				SOUND_DEFEAT
			)

		_:
			_apply_style(
				"DRAW",
				"No survivors remaining",
				Color("#c0c0d0"),
				Color("#e0e0e0"),
				Color(0.08, 0.08, 0.10, 0.92),
				ICON_VICTORY,
				null
			)

	_play_banner_animation()


## Public helper: bat banner chien thang voi noi dung tuy bien.
func show_victory(custom_title := "VICTORY", custom_sub := "") -> void:
	_build_ui()
	last_shown_result = GameState.BattleResult.VICTORY
	is_showing = true
	_apply_style(
		custom_title,
		custom_sub if custom_sub != "" else "Battle completed successfully!",
		Color("#ffd24a"),
		Color("#fff2a8"),
		Color(0.08, 0.08, 0.12, 0.92),
		ICON_VICTORY,
		SOUND_VICTORY
	)
	_play_banner_animation()


## Public helper: bat banner that bai voi noi dung tuy bien.
func show_defeat(custom_title := "DEFEAT", custom_sub := "") -> void:
	_build_ui()
	last_shown_result = GameState.BattleResult.DEFEAT
	is_showing = true
	_apply_style(
		custom_title,
		custom_sub if custom_sub != "" else "Your team was wiped out!",
		Color("#ff4d4d"),
		Color("#f5b0b0"),
		Color(0.12, 0.05, 0.05, 0.92),
		ICON_DEFEAT,
		SOUND_DEFEAT
	)
	_play_banner_animation()


func hide_banner() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	is_showing = false
	visible = false
	modulate.a = 0.0


func _apply_style(p_title: String, p_subtitle: String, border_col: Color,
		title_col: Color, bg_col: Color, icon: Texture2D, sound: AudioStream) -> void:
	current_title = p_title
	current_subtitle = p_subtitle

	_title_label.text = p_title
	_title_label.add_theme_color_override("font_color", title_col)
	_subtitle_label.text = p_subtitle
	_stylebox.border_color = border_col
	_stylebox.bg_color = bg_col
	_icon_rect.texture = icon

	if sound != null and _sfx_player != null:
		_sfx_player.stream = sound
		_sfx_player.play()


func _play_banner_animation() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()

	visible = true
	modulate.a = 0.0
	scale = Vector2(0.65, 0.65)

	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "scale", Vector2(1.05, 1.05), 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_tween.chain().tween_property(self, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	if auto_hide and display_duration > 0.0:
		_tween.chain().tween_interval(display_duration)
		_tween.chain().tween_property(self, "modulate:a", 0.0, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tween.chain().tween_callback(func() -> void:
			visible = false
			is_showing = false
		)
