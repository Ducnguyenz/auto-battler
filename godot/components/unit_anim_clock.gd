class_name UnitAnimClock
extends RefCounted
## Một "đồng hồ" animation dùng chung cho mọi skin cùng loại + cùng animation.
## Mỗi unit chỉ là "màn hình" đăng ký vào đồng hồ chung rồi nhận frame -> mọi unit cùng loại luôn hiện cùng một frame tại cùng thời điểm,
## và chỉ một chỗ xử lý animation (fps, loop, frame).
## Đối tượng này không tự chạy: autoload UnitAnim gọi tick() mỗi frame. Trong editor (không có autoload) skin tự tạo đồng hồ riêng và tự tick.

## Tên animation (ví dụ "idle").
var anim := ""
## Hàng trong sheet.
var row := 0
## Số frame.
var frames := 1
var fps := 10.0
var loop := true
## Đang chạy hay dừng (dừng = đứng yên ở frame đang hiện).
var playing := false
## Frame đang hiện (0..frames-1).
var frame := 0

var _t := 0.0
## Các Sprite2D đang theo đồng hồ này (skin gọi show_cell khi frame đổi).
var _skins: Array = []


## Cấu hình đồng hồ cho một animation cụ thể.
func setup(p_anim: String, p_row: int, p_frames: int, p_loop: bool, p_fps: float) -> void:
	anim = p_anim
	row = p_row
	frames = maxi(p_frames, 1)
	loop = p_loop
	fps = maxf(p_fps, 1.0)


## Cho một skin theo đồng hồ này. Skin vào giữa chừng (unit sinh sau, lấy từ pool) sẽ hiện ngay frame đang chạy -> không lệch với unit khác.
func register(skin: Sprite2D) -> void:
	if skin == null:
		return
	if not _skins.has(skin):
		_skins.append(skin)
	skin.call("show_cell", row, frame)


## Gỡ một skin khỏi đồng hồ.
func unregister(skin: Object) -> void:
	_skins.erase(skin)


## Không còn skin hợp lệ nào đang theo đồng hồ không.
func is_empty() -> bool:
	for s in _skins:
		if is_instance_valid(s):
			return false
	return true


## Số skin hợp lệ đang theo đồng hồ.
func skins_count() -> int:
	var n := 0
	for s in _skins:
		if is_instance_valid(s):
			n += 1
	return n


## Bắt đầu lại từ frame 0 (play(..., restart = true)).
func restart() -> void:
	frame = 0
	_t = 0.0
	playing = true
	_apply()


## Tiến thời gian theo delta; sang frame mới thì áp cho mọi skin.
func tick(delta: float) -> void:
	if not playing:
		return
	if frames <= 1:
		# Animation 1 frame: không lặp thì kết thúc luôn.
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


## Ép hiện frame hiện tại cho mọi skin đang theo (sau restart/khi cần đồng bộ).
func apply_now() -> void:
	_apply()


## Vẽ frame hiện tại lên mọi skin đang theo.
func _apply() -> void:
	for s in _skins:
		if is_instance_valid(s):
			s.call("show_cell", row, frame)


## Báo từng skin để skin tự phát signal animation_finished của nó.
func _finished() -> void:
	# Báo từng skin để skin tự phát signal animation_finished của nó.
	# Duyệt bản sao: listener có thể gọi play()/unregister ngay trong signal.
	for s in _skins.duplicate():
		if is_instance_valid(s):
			s.call("on_anim_finished", anim)
