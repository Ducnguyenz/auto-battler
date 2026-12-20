extends Node
## UnitAnim — quản lý animation dùng chung cho các unit cùng loại (autoload).
## Các unit cùng loại dùng chung một sheet + một animation (ví dụ "idle") thì chỉ cần một đồng hồ chung. Skin chỉ còn là "màn hình": đăng ký -> nhận frame.
## Nhờ vậy: unit sinh sau (hoặc vừa lấy từ pool) hiện ngay frame đang chạy — không còn cảnh hai con cùng loại lệch animation; chỉ một chỗ xử lý animation cho cả loại; không còn mỗi unit một _process riêng.
## Khoá đồng hồ = (đường dẫn sheet, tên animation): cùng loại + cùng anim = chung một đồng hồ; khác sheet = khác đồng hồ.
## Xem thêm: unit_anim_clock.gd

var _clocks: Dictionary = {}


## Tick mọi đồng hồ animation đang tồn tại.
func _process(delta: float) -> void:
	for key in _clocks:
		var c: UnitAnimClock = _clocks[key]
		c.tick(delta)


## Lấy (hoặc tạo) đồng hồ chung cho một cặp (sheet, animation).
func clock_for(sheet_key: String, anim: String) -> UnitAnimClock:
	var key := _clock_key(sheet_key, anim)
	var c: UnitAnimClock = _clocks.get(key)
	if c == null:
		c = UnitAnimClock.new()
		_clocks[key] = c
	return c


## Tìm đồng hồ đang có (không tạo). Dùng cho test/debug.
func find_clock(sheet_key: String, anim: String) -> UnitAnimClock:
	return _clocks.get(_clock_key(sheet_key, anim))


## Gỡ một người dùng khỏi đồng hồ (skin, hoặc UnitField khi không còn instance nào). Đồng hồ không còn ai dùng thì bỏ luôn.
func release(clock: UnitAnimClock, user: Object) -> void:
	if clock == null:
		return
	clock.unregister(user)
	if not clock.is_empty():
		return
	for key in _clocks.keys():
		if _clocks[key] == clock:
			_clocks.erase(key)
			break


## Bản văn thống kê các đồng hồ đang chạy để soi/debug.
func debug_text() -> String:
	var lines: Array[String] = []
	for key in _clocks:
		var c: UnitAnimClock = _clocks[key]
		lines.append("%s: anim=%s frame=%d/%d fps=%.0f loop=%s playing=%s skins=%d"
			% [key, c.anim, c.frame + 1, c.frames, c.fps, c.loop, c.playing, c.skins_count()])
	return "UnitAnim: %d dong ho\n%s" % [_clocks.size(), "\n".join(lines)]


## Khoá đồng hồ từ cặp (sheet, animation).
func _clock_key(sheet_key: String, anim: String) -> String:
	return sheet_key + "|" + anim
