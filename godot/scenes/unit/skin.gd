@tool
extends Sprite2D
## SpriteAnimator.gd  (Godot 4.x)
## Gắn vào node Sprite2D, kéo ảnh knight.png vào Texture.
## Dùng region_rect để cắt frame (không dùng hframes/vframes).
## @tool: chọn Autoplay bằng dropdown ngay trong Inspector, và thấy frame đầu ngay trong editor.
## Sheet: frame 16x24, 11 cột, 118 hàng. Mỗi hàng = 1 animation.
##
## Dùng:
##   $Sprite2D.play("idle")
##   $Sprite2D.play("die", false)          # ép không lặp
##   $Sprite2D.play("run", true, 12.0)     # loop + fps riêng
##   await $Sprite2D.animation_finished

signal animation_finished(anim_name: String)

const FRAME_W := 16
const FRAME_H := 24
const COLS := 11
const ROWS := 118

## Tên animation: [row (bắt đầu từ 0), số frame]. "# #n" = số thứ tự trong file txt.
const ANIMS := {
	"idle": [0, 4],  # #1
	"run": [1, 4],  # #2
	"hurt": [2, 4],  # #3
	"die": [3, 4],  # #4
	"interact": [4, 5],  # #5
	"jump": [5, 6],  # #6
	"hop": [6, 6],  # #7
	"double_jump": [7, 8],  # #8
	"ninja_run": [8, 6],  # #9
	"run_2": [9, 4],  # #10
	"jog": [10, 4],  # #11
	"rush_run": [11, 6],  # #12
	"slow_run": [12, 6],  # #13
	"duck": [13, 6],  # #14
	"duck_pose": [14, 1],  # #15
	"spawn_from_ground": [15, 6],  # #16
	"teleport_in_air": [16, 4],  # #17
	"warp_from_air": [17, 11],  # #18
	"land": [18, 4],  # #19
	"drop_on_ground": [19, 4],  # #20
	"hard_fall": [20, 4],  # #21
	"squash_hit_ground": [21, 5],  # #22
	"air_float_1": [22, 4],  # #23
	"air_float_2": [23, 4],  # #24
	"air_pose_1": [24, 1],  # #25
	"air_pose_2": [25, 1],  # #26
	"air_pose_3": [26, 1],  # #27
	"air_pose_4": [27, 1],  # #28
	"air_fall_1": [28, 4],  # #29
	"air_fall_2": [29, 4],  # #30
	"knockback_1": [30, 4],  # #31
	"knockback_2": [31, 4],  # #32
	"air_knockback_up_1": [32, 4],  # #33
	"air_knockback_up_2": [33, 4],  # #34
	"rest": [34, 8],  # #35
	"heal": [35, 6],  # #36
	"sleep": [36, 6],  # #37
	"fly_idle_ground": [37, 4],  # #38
	"fly_idle_ground_color": [38, 4],  # #39
	"fly_air": [39, 4],  # #40
	"fly_air_color": [40, 4],  # #41
	"fly_run_ground": [41, 5],  # #42
	"fly_run_ground_color": [42, 5],  # #43
	"dash_1": [43, 4],  # #44
	"dash_2": [44, 4],  # #45
	"dash_pose_1": [45, 1],  # #46
	"dash_pose_2": [46, 1],  # #47
	"flash_step_1": [47, 2],  # #48
	"flash_step_2": [48, 2],  # #49
	"cast_energy_fire": [49, 5],  # #50
	"charge_energy": [50, 7],  # #51
	"charge_staff": [51, 7],  # #52
	"charge_wand": [52, 7],  # #53
	"cast_send": [53, 8],  # #54
	"cast_loop_pose": [54, 1],  # #55
	"hurt_2": [55, 4],  # #56
	"hurt_skull": [56, 4],  # #57
	"hurt_tear": [57, 4],  # #58
	"hurt_blink": [58, 4],  # #59
	"hurt_midair": [59, 1],  # #60
	"hurt_critical_midair": [60, 1],  # #61
	"die_2": [61, 4],  # #62
	"die_shrink": [62, 4],  # #63
	"die_head_fall": [63, 6],  # #64
	"die_skull_fall": [64, 7],  # #65
	"die_poof": [65, 3],  # #66
	"die_smoke": [66, 5],  # #67
	"die_sparkle": [67, 7],  # #68
	"die_explode": [68, 10],  # #69
	"die_melt_skeleton": [69, 8],  # #70
	"die_freeze": [70, 8],  # #71
	"die_soul_rise": [71, 9],  # #72
	"die_drown": [72, 9],  # #73
	"die_sinking": [73, 8],  # #74
	"die_trap": [74, 8],  # #75
	"swim_idle_plain": [75, 6],  # #76
	"swim_idle_outline": [76, 6],  # #77
	"swim_idle_shadow": [77, 6],  # #78
	"swim_idle_bg": [78, 6],  # #79
	"swim_float_deep": [79, 4],  # #80
	"swim_float_shallow": [80, 4],  # #81
	"swim_float_arms": [81, 4],  # #82
	"swim_float_bg": [82, 4],  # #83
	"swim_fast": [83, 4],  # #84
	"swim_slow": [84, 6],  # #85
	"swim_boost": [85, 4],  # #86
	"swim_fast_bg": [86, 4],  # #87
	"swim_rush_1": [87, 4],  # #88
	"swim_rush_2": [88, 4],  # #89
	"swim_rush_3": [89, 4],  # #90
	"swim_rush_updown": [90, 4],  # #91
	"weapon_idle_sword_shield": [91, 4],  # #92
	"weapon_idle_double_shield": [92, 4],  # #93
	"weapon_idle_staff": [93, 4],  # #94
	"weapon_idle_wand": [94, 4],  # #95
	"weapon_idle_bow_tall": [95, 4],  # #96
	"weapon_idle_bow_short": [96, 4],  # #97
	"weapon_run_sword_shield": [97, 4],  # #98
	"weapon_run_double_shield": [98, 4],  # #99
	"weapon_run_staff": [99, 4],  # #100
	"weapon_run_wand": [100, 4],  # #101
	"weapon_run_bow_tall": [101, 4],  # #102
	"weapon_run_bow_short": [102, 4],  # #103
	"weapon_bow_tall_fire_fast": [103, 5],  # #104
	"weapon_bow_tall_fire_fast_bag": [104, 6],  # #105
	"weapon_bow_tall_fire_slow": [105, 5],  # #106
	"weapon_bow_tall_fire_slow_bag": [106, 6],  # #107
	"weapon_bow_short_fire_fast": [107, 5],  # #108
	"weapon_bow_short_fire_fast_bag": [108, 6],  # #109
	"weapon_bow_short_fire_slow": [109, 5],  # #110
	"weapon_bow_short_fire_slow_bag": [110, 6],  # #111
	"weapon_stand_wings": [111, 8],  # #112
	"weapon_attack_sword": [112, 6],  # #113
	"weapon_attack_staff": [113, 6],  # #114
	"weapon_attack_wand": [114, 6],  # #115
	"weapon_attack_shield_bash": [115, 8],  # #116
	"weapon_cast_staff": [116, 5],  # #117
	"weapon_cast_wand": [117, 5],  # #118
}

## Tên gọi tắt -> tên thật
const ALIASES := {
	"walk": "run",
	"attack": "weapon_attack_sword",
	"shoot": "weapon_bow_tall_fire_fast",
	"cast": "cast_send",
	"fall": "air_fall_1",
	"swim": "swim_idle_plain",
}

## Animation không lặp mặc định (khớp theo tiền tố tên)
const NON_LOOP_PREFIX := [
	"die", "hurt", "interact", "land", "drop_on", "hard_fall", "squash",
	"spawn", "teleport", "warp", "flash_step", "cast_energy", "heal",
	"weapon_attack", "weapon_cast", "weapon_bow_tall_fire", "weapon_bow_short_fire",
]

@export var default_fps := 10.0
## Animation chọn sẵn (dropdown trong Inspector). "none" = không tự chạy khi vào game.
## Trong editor sprite luôn hiện frame đầu của animation được chọn.
@export_enum(
	"none", "idle", "run", "hurt", "die", "interact",
	"jump", "hop", "double_jump", "ninja_run", "run_2", "jog",
	"rush_run", "slow_run", "duck", "duck_pose", "spawn_from_ground", "teleport_in_air",
	"warp_from_air", "land", "drop_on_ground", "hard_fall", "squash_hit_ground", "air_float_1",
	"air_float_2", "air_pose_1", "air_pose_2", "air_pose_3", "air_pose_4", "air_fall_1",
	"air_fall_2", "knockback_1", "knockback_2", "air_knockback_up_1", "air_knockback_up_2", "rest",
	"heal", "sleep", "fly_idle_ground", "fly_idle_ground_color", "fly_air", "fly_air_color",
	"fly_run_ground", "fly_run_ground_color", "dash_1", "dash_2", "dash_pose_1", "dash_pose_2",
	"flash_step_1", "flash_step_2", "cast_energy_fire", "charge_energy", "charge_staff", "charge_wand",
	"cast_send", "cast_loop_pose", "hurt_2", "hurt_skull", "hurt_tear", "hurt_blink",
	"hurt_midair", "hurt_critical_midair", "die_2", "die_shrink", "die_head_fall", "die_skull_fall",
	"die_poof", "die_smoke", "die_sparkle", "die_explode", "die_melt_skeleton", "die_freeze",
	"die_soul_rise", "die_drown", "die_sinking", "die_trap", "swim_idle_plain", "swim_idle_outline",
	"swim_idle_shadow", "swim_idle_bg", "swim_float_deep", "swim_float_shallow", "swim_float_arms", "swim_float_bg",
	"swim_fast", "swim_slow", "swim_boost", "swim_fast_bg", "swim_rush_1", "swim_rush_2",
	"swim_rush_3", "swim_rush_updown", "weapon_idle_sword_shield", "weapon_idle_double_shield", "weapon_idle_staff", "weapon_idle_wand",
	"weapon_idle_bow_tall", "weapon_idle_bow_short", "weapon_run_sword_shield", "weapon_run_double_shield", "weapon_run_staff", "weapon_run_wand",
	"weapon_run_bow_tall", "weapon_run_bow_short", "weapon_bow_tall_fire_fast", "weapon_bow_tall_fire_fast_bag", "weapon_bow_tall_fire_slow", "weapon_bow_tall_fire_slow_bag",
	"weapon_bow_short_fire_fast", "weapon_bow_short_fire_fast_bag", "weapon_bow_short_fire_slow", "weapon_bow_short_fire_slow_bag", "weapon_stand_wings", "weapon_attack_sword",
	"weapon_attack_staff", "weapon_attack_wand", "weapon_attack_shield_bash", "weapon_cast_staff", "weapon_cast_wand"
)
var autoplay: String = "idle":
	set(v):
		autoplay = v
		if Engine.is_editor_hint() and is_inside_tree():
			_preview(v)

## Bật = animation trong editor tự chạy (play), tắt = đứng yên ở frame đầu.
## Chỉ có tác dụng trong editor, không ảnh hưởng khi chạy game.
@export var editor_preview_play := false:
	set(v):
		editor_preview_play = v
		if Engine.is_editor_hint() and is_inside_tree():
			_editor_restart()

var current_anim := ""
var playing := false
var loop := true
var fps := 10.0
var _t := 0.0
var _idx := 0


func _ready() -> void:
	hframes = 1
	vframes = 1
	region_enabled = true
	if Engine.is_editor_hint():
		_preview(autoplay)
		return
	if autoplay != "none" and autoplay != "" and has_anim(autoplay):
		play(autoplay)


## Cắt đúng ô (cột, hàng) của sheet bằng region_rect
func _set_cell(row: int, col: int) -> void:
	region_enabled = true
	region_rect = Rect2(col * FRAME_W, row * FRAME_H, FRAME_W, FRAME_H)


## Hiện frame đầu của animation trong editor (mô phỏng đúng loop thật:
## one-shot như die/attack thì chạy 1 lần rồi dừng, loop thì chạy mãi)
func _preview(anim_name: String) -> void:
	var n := _resolve(anim_name)
	playing = false
	_idx = 0
	_t = 0.0
	if ANIMS.has(n) and n != "none":
		current_anim = n
		loop = _default_loop(n)
		fps = default_fps
		_set_cell(ANIMS[n][0], 0)
		if editor_preview_play:
			playing = true
	else:
		current_anim = ""
		_set_cell(0, 0)  # "none": vẫn cắt 1 ô (idle) thay vì hiện cả sheet

## Chạy lại preview trong editor (gọi khi bật tick hoặc đổi animation)
func _editor_restart() -> void:
	_preview(autoplay)


func _resolve(anim_name: String) -> String:
	return ALIASES.get(anim_name, anim_name)


func has_anim(anim_name: String) -> bool:
	return ANIMS.has(_resolve(anim_name))


func get_anim_names() -> Array:
	return ANIMS.keys()


func get_frame_count(anim_name: String) -> int:
	var n := _resolve(anim_name)
	return ANIMS[n][1] if ANIMS.has(n) else 0


func _default_loop(anim_name: String) -> bool:
	for p in NON_LOOP_PREFIX:
		if anim_name.begins_with(p):
			return false
	return true


## loop_override: null = mặc định theo tên, true/false = ép lặp / không lặp
func play(anim_name: String, loop_override = null, speed_fps: float = -1.0, restart := false) -> void:
	var n := _resolve(anim_name)
	if not ANIMS.has(n):
		push_warning("SpriteAnimator: không có animation '%s'" % anim_name)
		return
	if n == current_anim and playing and not restart:
		return  # đang chạy rồi thì không reset
	current_anim = n
	loop = _default_loop(n) if loop_override == null else bool(loop_override)
	fps = default_fps if speed_fps <= 0.0 else speed_fps
	_idx = 0
	_t = 0.0
	playing = true
	_show(0)


func stop() -> void:
	playing = false


func set_flip(left: bool) -> void:
	flip_h = left


func _show(i: int) -> void:
	_set_cell(ANIMS[current_anim][0], i)


func _process(delta: float) -> void:
	if current_anim == "" or not playing:
		return
	
	var count: int = ANIMS[current_anim][1]
	if count <= 1:
		if not loop:
			playing = false
			animation_finished.emit(current_anim)
		return
	_t += delta
	var step := 1.0 / fps
	while _t >= step:
		_t -= step
		_idx += 1
		if _idx >= count:
			if loop:
				_idx = 0
			else:
				_idx = count - 1
				playing = false
				_show(_idx)
				animation_finished.emit(current_anim)
				return
	_show(_idx)
