class_name UnitAnimClock
extends RefCounted
## Mot "dong ho" animation DUNG CHUNG cho tat ca skin cung loai + cung animation.
##
## Truoc day: moi unit co 1 skin.gd tu chay animation rieng (_t, _idx, _process
## rieng) nen 2 unit cung loai sinh ra o 2 thoi diem khac nhau se lech frame.
## Bay gio: moi unit chi con la "man hinh" — dang ki vao dong ho chung roi nhan
## frame -> moi unit cung loai luon hien CUNG 1 frame tai cung 1 thoi diem, va
## chi co 1 cho xu li animation (fps, loop, frame) thay vi N cho.
##
## Doi tuong nay KHONG tu chay: UnitAnim (autoload) goi tick() moi frame.
## Trong editor (khong co autoload) skin tu tao 1 dong ho rieng va tu tick.

## Ten animation (vd "idle").
var anim := ""
## Hang trong sheet.
var row := 0
## So frame.
var frames := 1
var fps := 10.0
var loop := true
## Dang chay hay dung (dung = dung yen o frame dang hien).
var playing := false
## Frame dang hien (0..frames-1).
var frame := 0

var _t := 0.0
## Cac Sprite2D dang theo dong ho nay (skin goi show_cell khi frame doi).
var _skins: Array = []


func setup(p_anim: String, p_row: int, p_frames: int, p_loop: bool, p_fps: float) -> void:
	anim = p_anim
	row = p_row
	frames = maxi(p_frames, 1)
	loop = p_loop
	fps = maxf(p_fps, 1.0)


## Cho 1 skin theo dong ho. Skin vao giua chung (unit sinh sau, unit vua duoc
## lay ra tu pool) se hien NGAY frame dang chay -> khong lech voi cac unit khac.
func register(skin: Sprite2D) -> void:
	if skin == null:
		return
	if not _skins.has(skin):
		_skins.append(skin)
	skin.call("show_cell", row, frame)


func unregister(skin: Sprite2D) -> void:
	_skins.erase(skin)


func is_empty() -> bool:
	for s in _skins:
		if is_instance_valid(s):
			return false
	return true


func skins_count() -> int:
	var n := 0
	for s in _skins:
		if is_instance_valid(s):
			n += 1
	return n


## Bat dau lai tu frame 0 (play(..., restart = true)).
func restart() -> void:
	frame = 0
	_t = 0.0
	playing = true
	_apply()


func tick(delta: float) -> void:
	if not playing:
		return
	if frames <= 1:
		# Animation 1 frame: khong lap thi ket thuc luon (giong ban cu).
		if not loop:
			playing = false
			_finished()
		return

	_t += delta
	var step := 1.0 / fps
	var changed := false
	while _t >= step:
		_t -= step
		frame += 1
		changed = true
		if frame >= frames:
			if loop:
				frame = 0
			else:
				frame = frames - 1
				playing = false
				break
	if changed:
		_apply()
	if not playing and not loop:
		_finished()


## Ep hien frame hien tai cho tat ca skin dang theo (sau restart / khi can dong bo).
func apply_now() -> void:
	_apply()


func _apply() -> void:
	for s in _skins:
		if is_instance_valid(s):
			s.call("show_cell", row, frame)


func _finished() -> void:
	# Bao tung skin de skin tu phat signal animation_finished cua no.
	# Duyet ban sao: listener co the goi play()/unregister ngay trong signal.
	for s in _skins.duplicate():
		if is_instance_valid(s):
			s.call("on_anim_finished", anim)
