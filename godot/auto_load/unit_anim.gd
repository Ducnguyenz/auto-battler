extends Node
## UnitAnim — quan li animation DUNG CHUNG cho cac unit cung loai (autoload).
##
## Vi sao: cac unit cung loai dung cung 1 sheet + cung 1 animation (vd "idle")
## thi chi can 1 dong ho chung. Skin (scenes/unit/skin.gd) chi con la "man hinh":
## dang ki -> nhan frame. Nho vay:
##   - Unit sinh sau (hoac vua lay ra tu pool) hien NGAY frame dang chay — khong
##     con canh 2 con cung loai lech animation.
##   - Chi 1 cho xu li animation cho ca loai (sua fps/loop/frame o 1 noi).
##   - Khong con moi unit 1 _process rieng -> bot viec moi frame.
##
## Khoa dong ho = (duong dan sheet, ten animation): cung loai + cung anim = chung
## 1 dong ho; khac sheet (knight vs archers) = khac dong ho, khong dinh nhau.
##
## Xem them: components/unit_anim_clock.gd

var _clocks: Dictionary = {}


func _process(delta: float) -> void:
	for key in _clocks:
		var c: UnitAnimClock = _clocks[key]
		c.tick(delta)


## Lay (hoac tao) dong ho chung cho 1 cap (sheet, animation).
func clock_for(sheet_key: String, anim: String) -> UnitAnimClock:
	var key := _clock_key(sheet_key, anim)
	var c: UnitAnimClock = _clocks.get(key)
	if c == null:
		c = UnitAnimClock.new()
		_clocks[key] = c
	return c


## Tim dong ho dang co (khong tao). Dung cho test/debug.
func find_clock(sheet_key: String, anim: String) -> UnitAnimClock:
	return _clocks.get(_clock_key(sheet_key, anim))


## Go 1 nguoi dung khoi dong ho (skin, hoac UnitField khi khong con instance nao).
## Dong ho khong con ai dung thi bo luon.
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


func debug_text() -> String:
	var lines: Array[String] = []
	for key in _clocks:
		var c: UnitAnimClock = _clocks[key]
		lines.append("%s: anim=%s frame=%d/%d fps=%.0f loop=%s playing=%s skins=%d"
			% [key, c.anim, c.frame + 1, c.frames, c.fps, c.loop, c.playing, c.skins_count()])
	return "UnitAnim: %d dong ho\n%s" % [_clocks.size(), "\n".join(lines)]


func _clock_key(sheet_key: String, anim: String) -> String:
	return sheet_key + "|" + anim
