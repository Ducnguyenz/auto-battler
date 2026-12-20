class_name UnitField
extends Node2D
## Vẽ toàn bộ unit trên các PlayArea bằng MultiMeshInstance2D — không còn node cho từng unit.
## Dữ liệu thật nằm ở UnitRec + lưới ô của PlayArea (UnitGrid.units). Field chỉ đọc ra để vẽ, và lo hover/kéo.
## Vì sao phải ghép atlas (unit_mesh_atlas.gd): một MultiMesh chỉ có 1 texture. Nếu mỗi loại một MultiMesh riêng thì thứ tự vẽ giữa các node là cố định -> mất xếp lớp (y-sort) đúng giữa các loại. Ghép chung => mọi unit trong 1 mesh, instance vẽ sau đè lên instance trước, nên chỉ cần sắp instance theo y.
## Các lớp vẽ (4 MultiMeshInstance2D, tạo trong _ready): Units (mỗi unit 1 instance, quad = frame + `outline_pad`, không viền); Bars (mỗi unit 1 quad hp + stamina + mana, cấp 2 slot/unit); DragUnit (đúng 1 instance — con đang kéo, z_index 99 nổi lên trên cùng); DragBars (đúng 1 instance — thanh của con đang kéo).
## Con đang kéo bị bỏ khỏi lớp Units (không còn trong lưới) và vẽ ở lớp Drag* — ý "tắt ở mesh chờ đó rồi hiện theo con trỏ" — xem _try_begin_drag.
## Hover: chỉ bật cờ trong INSTANCE_CUSTOM của chính instance đó (sáng viền tại chỗ, không nâng lên lớp trên — xem _set_hover).

const UNIT_SHADER := preload("res://shader/unit_mesh.gdshader")
const BAR_SHADER := preload("res://shader/unit_bar.gdshader")

## Một pixel sheet = 2 pixel màn hình (giống Skin cũ: Unit scale 2 × Visuals 0.5 × Skin scale 2). Mọi instance đều dùng chung hệ số này.
const SCALE := Vector2(2, 2)
## Tâm sprite so với gốc unit (Skin.position (0,-24) nằm trong Visuals scale 0.5).
const SPRITE_OFFSET := Vector2(0, -24)
## Tâm quad thanh HP/mana/stamina so với gốc unit. Giữ nguyên cạnh dưới của thanh cũ (cao 7px) khi giảm còn 6px (viền 1 + lòng 4 + viền 1).
const BAR_OFFSET := Vector2(0, -50)
## Kích thước quad thanh HP/mana/stamina, pixel sheet (phải khớp `quad_px` của unit_bar).
const BAR_QUAD := Vector2(16, 6)
## z_index của lớp đang kéo (nổi lên trên cùng, giống _set_z_lifted của bản cũ).
const DRAG_Z := 99
## Vùng nhận chuột = AABB của CapsuleShape2D cũ (radius 5.5, height 18, ở (0,-9), Unit scale 2) -> 22x36, tâm (0,-18). Dùng tâm để chuột vào đầu nhân vật vẫn bắt. Lấy từ UnitRec để kéo unit/hover/thả item dùng cùng một vùng.
const PICK_SIZE := UnitRec.PICK_SIZE
const PICK_OFFSET := UnitRec.PICK_OFFSET
## Cường độ viền khi hover (giống OutlineHighlighter.highlight_boost).
const HOVER_BOOST := 1.8

## Màu viền thanh máu theo cấp gộp: đồng -> bạc -> vàng -> kim cương. Người chơi đọc cấp qua màu viền thanh HP.
const TIER_BORDER_COLORS := [
	Color("84451c"), # tier 1 - dong sam
	Color("c9c9d2"), # tier 2 - bac
	Color("ffd24a"), # tier 3 - vang
	Color("7fe9ff"), # tier 4 - kim cuong
]

@export_group("Links")
## Các vùng lưới cần vẽ (arena, bench…). Nguồn dữ liệu là `grid.units` của từng vùng.
@export var play_areas: Array[PlayArea] = []
## Nơi nhận kéo/thả (logic đặt ô/đổi chỗ). Để trống = unit không kéo được.
@export var mover: UnitMover
## Tắt = không hover/kéo được (vẫn vẽ bình thường).
@export var drag_enabled := true

@export_group("Drawing")
## Tên animation cho unit đang ở trên bàn. Phải có trong `UnitSkin.ANIMS`.
@export var idle_anim := "idle"
## Số band cấp phát sẵn cho atlas (mỗi band = một hàng animation của một sheet).
@export_range(1, 64) var atlas_bands := 16
## Vùng đệm quanh frame (pixel sheet) để vẽ được viền + glow ra ngoài nhân vật.
## Viền chỉ hiện khi hover/kéo nhưng quad dùng chung một mesh nên phải đệm sẵn cho mọi instance.
@export_range(0, 12) var outline_pad := 6

@export_group("HP/Mana Bars")
## Màu nền thanh HP/mana/stamina. Viền ngoài đổi theo cấp gộp, xem TIER_BORDER_COLORS.
@export var bar_bg_color := Color("2a120e") : set = _set_bar_colors
## Màu phần đã đầy của thanh HP.
@export var hp_fill_color := Color(0.0, 0.733333, 0.313726) : set = _set_bar_colors
## Màu phần đã đầy của thanh mana.
@export var mp_fill_color := Color(0.0, 0.654902, 0.937255) : set = _set_bar_colors
## Màu thanh stamina 1px nằm giữa HP và mana.
@export var stamina_fill_color := Color(1.0, 0.839216, 0.258824) : set = _set_bar_colors

@export_group("Tilt While Dragging")
## Góc nghiêng tối đa khi kéo nhanh (độ) — giống VelocityBasedRotation của unit.tscn.
@export var drag_max_tilt := 360.0
## Thời gian làm mượt độ nghiêng khi kéo (giây).
@export_range(0.03, 1.0, 0.01, "suffix:s") var drag_smooth_time := 0.12

var _atlas: UnitMeshAtlas
## key "<sheet>|<anim>" -> { band:int, clock:UnitAnimClock, slots:Array[int] }
var _bands := {}
## Bản sao danh sách record mỗi lần vẽ lại (đã sắp theo y).
var _recs: Array[UnitRec] = []
## Cờ "cần vẽ lại" (lưới đổi, vị trí đổi…). Gộp lại để mỗi frame vẽ một lần.
var _dirty := true

var _hover: UnitRec
var _drag: UnitRec
var _drag_start := Vector2.ZERO
var _drag_offset := Vector2.ZERO
## Con trỏ "giả" theo dõi vị trí con đang kéo: nó nằm trong group "dragging" nên PlayArea.get_pointer_global() vẫn biết con trỏ đang ở đâu, và nó cũng là đích để VelocityBasedRotation tính góc nghiêng (proxy.rotation).
var _proxy: Node2D
var _tilt: VelocityBasedRotation

## Autoload UnitAnim (có thể null khi chạy test bằng --script).
var _anim: Node
## Đồng hồ riêng dùng khi không có autoload (giống skin.gd): key -> UnitAnimClock.
var _own_clocks := {}

var _units_mm: MultiMesh
var _units_mat: ShaderMaterial
var _bars_mm: MultiMesh
var _drag_mm: MultiMesh
var _drag_mat: ShaderMaterial
var _drag_bars_mm: MultiMesh
## Các material thanh HP/mana/stamina đã tạo (lớp thường + lớp kéo) — để đổi màu ngay khi chỉnh trong Inspector (xem _set_bar_colors).
var _bar_mats: Array[ShaderMaterial] = []


## Tạo atlas, các lớp vẽ và proxy kéo; nối theo dõi thay đổi lưới.
func _ready() -> void:
	_anim = get_node_or_null(^"/root/UnitAnim")
	_atlas = UnitMeshAtlas.new(UnitSkin.COLS, Vector2i(UnitSkin.FRAME_W, UnitSkin.FRAME_H), atlas_bands)
	_build_layers()
	_build_drag_proxy()
	for area: PlayArea in play_areas:
		if area != null and area.grid != null:
			if not area.grid.unit_grid_changed.is_connected(mark_dirty):
				area.grid.unit_grid_changed.connect(mark_dirty)
	_dirty = true
	set_process(true)


## Rời cây: gỡ proxy khỏi group "dragging" để các vùng không còn thấy con trỏ giả.
func _exit_tree() -> void:
	if _proxy != null and _proxy.is_inside_tree():
		_proxy.remove_from_group("dragging")


## Cờ "cần vẽ lại". UnitMover/UnitSpawner gọi sau khi đổi `pos` mà lưới không đổi.
func mark_dirty() -> void:
	_dirty = true


# ---------------------------------------------------------------------------
# Tạo các lớp vẽ
# ---------------------------------------------------------------------------
## Tạo bốn lớp MultiMesh (Units, Bars, DragUnit, DragBars) và các material tương ứng.
func _build_layers() -> void:
	_units_mm = _make_multimesh(UnitSkin.FRAME_W + outline_pad * 2, UnitSkin.FRAME_H + outline_pad * 2)
	_units_mat = _make_unit_material(outline_pad)
	var units := MultiMeshInstance2D.new()
	units.name = "Units"
	units.multimesh = _units_mm
	units.material = _units_mat
	units.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	units.z_index = 0
	add_child(units)

	_bars_mm = _make_multimesh(int(BAR_QUAD.x), int(BAR_QUAD.y))
	var bars := MultiMeshInstance2D.new()
	bars.name = "Bars"
	bars.multimesh = _bars_mm
	bars.material = _make_bar_material()
	bars.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bars.z_index = 0
	add_child(bars)

	_drag_mm = _make_multimesh(UnitSkin.FRAME_W + outline_pad * 2, UnitSkin.FRAME_H + outline_pad * 2)
	_drag_mm.instance_count = 0
	_drag_mat = _make_unit_material(outline_pad)
	var drag := MultiMeshInstance2D.new()
	drag.name = "DragUnit"
	drag.multimesh = _drag_mm
	drag.material = _drag_mat
	drag.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# z tuyệt đối: field nằm ở z thấp (dưới lớp phủ thời tiết) nên +99 theo kiểu tương đối sẽ vẫn nằm dưới. Giống bản cũ: unit đang kéo z_index = 99.
	drag.z_as_relative = false
	drag.z_index = DRAG_Z
	add_child(drag)

	_drag_bars_mm = _make_multimesh(int(BAR_QUAD.x), int(BAR_QUAD.y))
	_drag_bars_mm.instance_count = 0
	var drag_bars := MultiMeshInstance2D.new()
	drag_bars.name = "DragBars"
	drag_bars.multimesh = _drag_bars_mm
	drag_bars.material = _make_bar_material()
	drag_bars.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	drag_bars.z_as_relative = false
	drag_bars.z_index = DRAG_Z
	add_child(drag_bars)


## Tạo một MultiMesh với quad kích thước cho trước.
func _make_multimesh(w: int, h: int) -> MultiMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(w, h)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = 0
	return mm


## Tạo material vẽ unit có đệm viền theo `pad_px`.
func _make_unit_material(pad_px: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = UNIT_SHADER
	_apply_atlas_params(mat, pad_px)
	return mat


## Gán atlas + UV khung vào material. Gọi lại khi atlas phải nối thêm hàng (texture mới).
func _apply_atlas_params(mat: ShaderMaterial, pad_px: int) -> void:
	mat.set_shader_parameter("atlas", _atlas.texture())
	mat.set_shader_parameter("frame_uv_size", _atlas.frame_uv_size())
	mat.set_shader_parameter("pad_uv", _atlas.pad_uv(pad_px))


## Gán lại atlas cho mọi material khi texture atlas đổi.
func _refresh_atlas_params() -> void:
	if _units_mat != null:
		_apply_atlas_params(_units_mat, outline_pad)
	if _drag_mat != null:
		_apply_atlas_params(_drag_mat, outline_pad)


## Tạo material vẽ thanh HP/mana/stamina.
func _make_bar_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = BAR_SHADER
	_apply_bar_colors(mat)
	if _bar_mats != null:
		_bar_mats.append(mat)
	return mat


## Màu thanh HP/mana/stamina (chỉnh được ngay trong Inspector lúc game đang chạy).
func _apply_bar_colors(mat: ShaderMaterial) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("bar_bg", bar_bg_color)
	mat.set_shader_parameter("hp_fill", hp_fill_color)
	mat.set_shader_parameter("mp_fill", mp_fill_color)
	mat.set_shader_parameter("stamina_fill", stamina_fill_color)
	mat.set_shader_parameter("tier1_border", TIER_BORDER_COLORS[0])
	mat.set_shader_parameter("tier2_border", TIER_BORDER_COLORS[1])
	mat.set_shader_parameter("tier3_border", TIER_BORDER_COLORS[2])
	mat.set_shader_parameter("tier4_border", TIER_BORDER_COLORS[3])


## Áp màu thanh mới xuống mọi material thanh đã tạo.
func _set_bar_colors(_value: Color) -> void:
	if _bar_mats == null:
		return
	for mat in _bar_mats:
		_apply_bar_colors(mat)


## Tạo proxy đứng thay cho con đang kéo trong lúc kéo.
func _build_drag_proxy() -> void:
	_proxy = Node2D.new()
	_proxy.name = "DragProxy"
	_proxy.visible = false
	add_child(_proxy)
	_tilt = VelocityBasedRotation.new()
	_tilt.name = "DragTilt"
	_tilt.target = _proxy
	_tilt.max_tilt = drag_max_tilt
	_tilt.smooth_time = drag_smooth_time
	# Bù góc giống bản cũ: Skin (16x24, global scale 2) -> nửa chiều cao = 24.
	_tilt.head_distance = float(UnitSkin.FRAME_H)
	_tilt.enabled = false
	add_child(_tilt)


# ---------------------------------------------------------------------------
# Vòng lặp mỗi frame
# ---------------------------------------------------------------------------
## Tick đồng hồ riêng, tick trượt, cập nhật hover/kéo và dựng lại khi cần.
func _process(delta: float) -> void:
	_tick_own_clocks(delta)
	_tick_slides(delta)
	if _dirty:
		_rebuild()
	_tick_anim()
	_update_hover()
	if _drag != null:
		_update_drag()
	_rebuild_drag_layer()


## Mỗi band có một đồng hồ chung; frame đổi -> chỉ ghi lại các instance của band đó (không vẽ lại cả mesh).
## Đây là phần "animation" của mesh: dùng chung đồng hồ với skin.gd nên unit mesh và unit node luôn cùng frame.
func _tick_anim() -> void:
	for key in _bands:
		var b: Dictionary = _bands[key]
		var c: UnitAnimClock = b["clock"]
		if c == null or c.frame == int(b["last_frame"]):
			continue
		b["last_frame"] = c.frame
		var band := int(b["band"])
		for i: int in (b["slots"] as Array):
			# `_recs` được dùng lại cùng lúc với `slots` (xem _rebuild) -> an toàn.
			if i >= 0 and i < _recs.size():
				_write_unit(i, _recs[i], band, c.frame)


## Không có autoload UnitAnim (ví dụ chạy test bằng --script) -> tự tick đồng hồ riêng.
func _tick_own_clocks(delta: float) -> void:
	for key in _own_clocks:
		(_own_clocks[key] as UnitAnimClock).tick(delta)


## Cập nhật các record đang trượt (snap/đổi chỗ/trả về).
func _tick_slides(delta: float) -> void:
	for r in _recs:
		if r.sliding and r.tick_slide(delta):
			_dirty = true


# ---------------------------------------------------------------------------
# Vẽ lại
# ---------------------------------------------------------------------------
## Dựng lại toàn bộ instance từ danh sách record đã sắp xếp theo y.
func _rebuild() -> void:
	_dirty = false
	var all := _collect()
	# Xếp theo y: instance vẽ sau nằm trên -> unit hàng dưới (y lớn) đè lên hàng trên.
	all.sort_custom(func(a: UnitRec, b: UnitRec) -> bool: return a.pos.y < b.pos.y)
	_recs = all
	var n := all.size()
	if _units_mm.instance_count != n:
		_units_mm.instance_count = n
	if _bars_mm.instance_count != n * 2:
		_bars_mm.instance_count = n * 2

	for key in _bands:
		(_bands[key]["slots"] as Array).clear()

	for i in n:
		var r := all[i]
		var key := _band_key(r)
		var band := _band_for(r)
		r.slot = i
		_write_unit(i, r, band, _clock_frame(key))
		_write_bars(_bars_mm, i * 2, r)
		(_bands[key]["slots"] as Array).append(i)

	_prune_bands()


## Gom record từ lưới của mỗi vùng (nguồn sự thật về "unit đang ở đâu").
func _collect() -> Array[UnitRec]:
	var out: Array[UnitRec] = []
	for area: PlayArea in play_areas:
		if area == null or area.grid == null:
			continue
		for r: UnitRec in area.grid.get_all_units():
			# `r.unit != null` = đang có thực thể thật (giai đoạn trận đấu sau này) -> thực thể tự vẽ, field bỏ qua.
			if r != null and r.unit == null:
				out.append(r)
	return out


## Bỏ các band không còn instance nào (trả đồng hồ lại cho UnitAnim).
func _prune_bands() -> void:
	var keep := ""
	if _drag != null:
		keep = _band_key(_drag)
	for key in _bands.keys():
		if key == keep:
			continue
		var b: Dictionary = _bands[key]
		if (b["slots"] as Array).size() > 0:
			continue
		_release_clock(b["clock"] as UnitAnimClock, key)
		_bands.erase(key)


## Trả một đồng hồ về pool của UnitAnim và xoá band tương ứng.
func _release_clock(c: UnitAnimClock, key: String) -> void:
	if c == null:
		return
	if _anim != null:
		_anim.release(c, self)
	_own_clocks.erase(key)


## Khoá band của một record theo sheet + animation.
func _band_key(r: UnitRec) -> String:
	return r.sheet_key() + "|" + r.anim


## Frame hiện tại của đồng hồ thuộc một band; 0 nếu chưa có band.
func _clock_frame(key: String) -> int:
	if not _bands.has(key):
		return 0
	var c: UnitAnimClock = _bands[key]["clock"]
	return c.frame if c != null else 0


## Lấy (hoặc tạo) band cho record: ghép hàng animation vào atlas + lấy đồng hồ chung.
func _band_for(r: UnitRec) -> int:
	var key := _band_key(r)
	if _bands.has(key):
		return int(_bands[key]["band"])

	var anim := r.anim
	if not UnitSkin.ANIMS.has(anim):
		anim = idle_anim
	var info: Array = UnitSkin.ANIMS[anim]
	var row := int(info[0])
	var frames := int(info[1])
	var tex := load(r.sheet_key()) as Texture2D
	var tex_before := _atlas.texture()
	var band := _atlas.add_band(tex, row, key)
	if _atlas.texture() != tex_before:
		# Atlas phải nối thêm hàng -> texture mới, material phải trỏ lại.
		_refresh_atlas_params()
	var clock := _ensure_clock(r.sheet_key(), anim, row, frames)
	_bands[key] = {"band": band, "clock": clock, "slots": [], "last_frame": -1}
	return band


## Đồng hồ chung (UnitAnim) cho một cặp (sheet, anim); không có autoload thì tự tick.
func _ensure_clock(sheet_key: String, anim: String, row: int, frames: int) -> UnitAnimClock:
	if _anim != null:
		var c: UnitAnimClock = _anim.clock_for(sheet_key, anim)
		if c.anim != anim:
			# Đồng hồ mới (chưa ai chạy anim này) -> cấu hình + chạy từ frame 0.
			c.setup(anim, row, frames, UnitSkin.default_loop(anim), UnitSkin.DEFAULT_FPS)
			c.restart()
		elif not c.playing and c.loop:
			c.restart()
		return c
	var key := sheet_key + "|" + anim
	var own: UnitAnimClock = _own_clocks.get(key)
	if own == null:
		own = UnitAnimClock.new()
		own.setup(anim, row, frames, UnitSkin.default_loop(anim), UnitSkin.DEFAULT_FPS)
		own.restart()
		_own_clocks[key] = own
	return own


## Ghi một instance unit vào MultiMesh tại slot chỉ định.
func _write_unit(i: int, r: UnitRec, band: int, col: int) -> void:
	var flags := 0.0
	if r.flip:
		flags += 1.0
	if r.hovering:
		flags += 2.0
	_units_mm.set_instance_transform_2d(i, Transform2D(0.0, SCALE, 0.0, r.pos + SPRITE_OFFSET))
	_units_mm.set_instance_custom_data(i, Color(col, band, flags, r.phase))


## Ghi thanh HP/mana/stamina của một record vào MultiMesh thanh.
func _write_bars(mm: MultiMesh, i: int, r: UnitRec) -> void:
	mm.set_instance_transform_2d(i, Transform2D(0.0, SCALE, 0.0, r.pos + BAR_OFFSET))
	# Kênh alpha (w) = tier đã chuẩn hoá 0..1 (tier 1..4) để shader đổi màu viền.
	# Custom data chỉ có 8 bit nên dùng 0, 1/3, 2/3, 1 thay vì 1..4 (trần 1.0).
	var tier := 0.0
	if r.stats != null:
		tier = float(clampi(r.stats.tier, 1, 4) - 1) / 3.0
	mm.set_instance_custom_data(i, Color(r.hp_ratio(), r.mp_ratio(),
		r.stamina_ratio(), tier))


## Vẽ lại một instance (dùng khi frame animation đổi hoặc khi bật/tắt viền hover).
func refresh_slot(r: UnitRec) -> void:
	if r == null or r.slot < 0 or r.slot >= _recs.size():
		return
	# `slot` có thể đã bị record khác chiếm (record này vừa bị thu hồi / đổi chỗ) -> không ghi đè lên instance của người khác.
	if _recs[r.slot] != r:
		return
	var key := _band_key(r)
	if not _bands.has(key):
		return
	_write_unit(r.slot, r, int(_bands[key]["band"]), _clock_frame(key))


# ---------------------------------------------------------------------------
# Lớp "đang kéo" (z_index 99)
# ---------------------------------------------------------------------------
## Dựng lại lớp kéo gồm một instance unit đang kéo và thanh của nó.
func _rebuild_drag_layer() -> void:
	var r := _drag
	if r == null:
		if _drag_mm.instance_count != 0:
			_drag_mm.instance_count = 0
		if _drag_bars_mm.instance_count != 0:
			_drag_bars_mm.instance_count = 0
		return
	if _drag_mm.instance_count != 1:
		_drag_mm.instance_count = 1
	if _drag_bars_mm.instance_count != 1:
		_drag_bars_mm.instance_count = 1
	var key := _band_key(r)
	var band := _band_for(r)
	var flags := 1.0 if r.flip else 0.0
	flags += 2.0  # dang keo -> luon ve vien
	var rot := _proxy.rotation if _proxy != null else 0.0
	_drag_mm.set_instance_transform_2d(0, Transform2D(rot, SCALE, 0.0, r.pos + SPRITE_OFFSET))
	_drag_mm.set_instance_custom_data(0, Color(_clock_frame(key), band, flags, r.phase))
	_write_bars(_drag_bars_mm, 0, r)


# ---------------------------------------------------------------------------
# Hover
# ---------------------------------------------------------------------------
## Cập nhật record đang hover theo chuột (khi không kéo và kéo-thả bật).
func _update_hover() -> void:
	if not drag_enabled or _drag != null:
		_set_hover(null)
		return
	_set_hover(pick_at(get_global_mouse_position()))


## Đổi record hover: vẽ lại instance cũ/mới và cập nhật viền/nổi.
func _set_hover(r: UnitRec) -> void:
	if r == _hover:
		return
	if _hover != null:
		_hover.hovering = false
		refresh_slot(_hover)
	_hover = r
	if _hover == null:
		return
	_hover.hovering = true
	_apply_outline_params(_units_mat, _hover)
	refresh_slot(_hover)


## Áp thông số viền theo rarity (giống OutlineHighlighter._apply) + cường độ.
func _apply_outline_params(mat: ShaderMaterial, r: UnitRec, boost := HOVER_BOOST) -> void:
	if mat == null or r == null or r.stats == null:
		return
	var preset: Variant = OutlineHighlighter.PRESETS.get(r.stats.rarity)
	if preset == null:
		return
	var p: Dictionary = preset
	for key in p:
		if key == "thickness" or key == "glow_size":
			continue
		mat.set_shader_parameter(key, p[key])
	mat.set_shader_parameter("thickness", maxi(1, roundi(float(p["thickness"]))))
	mat.set_shader_parameter("glow_size", maxf(float(p["glow_size"]), 1.0))
	mat.set_shader_parameter("boost", boost)


## Record đang ở dưới một điểm thế giới (null = không có). Con nào "gần người xem nhất" (y lớn nhất) thắng, giống thứ tự vẽ.
func pick_at(global_pos: Vector2) -> UnitRec:
	var best: UnitRec = null
	var best_y := -INF
	for r in _recs:
		if r.unit != null:
			continue
		var c := r.pos + PICK_OFFSET
		if absf(global_pos.x - c.x) > PICK_SIZE.x * 0.5:
			continue
		if absf(global_pos.y - c.y) > PICK_SIZE.y * 0.5:
			continue
		if r.pos.y > best_y:
			best_y = r.pos.y
			best = r
	return best


# ---------------------------------------------------------------------------
# Kéo / thả
# ---------------------------------------------------------------------------
## Nhận chuột trái để bắt đầu kéo, nhả để thả, chuột phải/Esc để huỷ kéo.
func _unhandled_input(event: InputEvent) -> void:
	if not drag_enabled:
		return
	if event.is_action_pressed("select"):
		_try_begin_drag()
	elif event.is_action_released("select"):
		if _drag != null:
			_end_drag(false)
	elif event.is_action_pressed("cancel_drag") and _drag != null:
		_end_drag(true)


## Thử bắt đầu kéo unit dưới chuột.
func _try_begin_drag() -> void:
	if _drag != null:
		return
	var mouse := get_global_mouse_position()
	var r := pick_at(mouse)
	if r == null:
		return
	_drag = r
	_drag_start = r.pos
	_drag_offset = r.pos - mouse
	# Thông số viền của lớp kéo (material riêng nên không dùng chung với lớp hover).
	_apply_outline_params(_drag_mat, r, HOVER_BOOST)
	# Con này rời khỏi lớp mesh chung (và khỏi lưới — UnitMover.begin_drag lo) và được vẽ ở lớp Drag (z_index 99) theo con trỏ.
	_set_hover(null)
	if _proxy != null:
		_proxy.global_position = r.pos
		_proxy.rotation = 0.0
		_proxy.add_to_group("dragging")
	if _tilt != null:
		_tilt.enabled = true
	if mover != null:
		mover.begin_drag(r)


## Khi đang kéo: cập nhật vị trí record theo chuột và dựng lại lớp kéo.
func _update_drag() -> void:
	# Vị trí sự thật của record = theo chuột (+ độ lệch lúc bắt đầu kéo, để không nhảy).
	_drag.pos = get_global_mouse_position() + _drag_offset
	if _proxy != null:
		_proxy.global_position = _drag.pos  # _tilt doc vi tri nay de tinh goc nghieng


## Kết thúc kéo (thả hoặc huỷ): dọn lớp kéo và proxy.
func _end_drag(canceled: bool) -> void:
	var r := _drag
	_drag = null
	if _proxy != null and _proxy.is_inside_tree():
		_proxy.remove_from_group("dragging")
	if _tilt != null:
		_tilt.enabled = false  # tra goc ve 0
	_rebuild_drag_layer()      # xoa lop keo ngay (khong doi frame sau)
	if r == null:
		return
	if mover == null:
		return
	if canceled:
		mover.cancel_drag(r, _drag_start)
	else:
		mover.drop_record(r, _drag_start)


## Kết thúc hiển thị kéo khi record đã bị thu hồi từ bên ngoài (ví dụ bấm S để bán nhanh trong lúc kéo).
## Không đưa record về chỗ cũ (nó đã bán/despawn): chỉ dọn lớp drag + proxy và tắt highlight để thả chuột sau đó không xử lý lại.
func abort_drag() -> void:
	_drag = null
	if _proxy != null and _proxy.is_inside_tree():
		_proxy.remove_from_group("dragging")
	if _tilt != null:
		_tilt.enabled = false
	_rebuild_drag_layer()
	if mover != null:
		mover.end_drag_after_sell()


## Debug (test/dõi nhanh trạng thái).
func debug_text() -> String:
	return "UnitField: %d unit, %d band, hover=%s, drag=%s, atlas=%d band" % [
		_recs.size(), _bands.size(),
		str(_hover.id) if _hover != null else "-",
		str(_drag.id) if _drag != null else "-",
		_atlas.band_count(),
	]


# ---------------------------------------------------------------------------
# Truy vấn trạng thái (cho các node khác đọc: vùng bán, test)
# ---------------------------------------------------------------------------
## Record đang bị kéo (null = không kéo). Vùng bán đọc `rec.pos` để biết có thả vào vùng không (xem sell_place.gd).
func drag_record() -> UnitRec:
	return _drag


## Record đang được chuột trỏ (null = không). Luôn null khi đang kéo: lúc kéo field đã bỏ hover (xem _update_hover), nên phím bán nhanh không bán nhầm con đang kéo.
func hover_record() -> UnitRec:
	return _hover


## Đang kéo một unit không.
func is_dragging() -> bool:
	return _drag != null


## Ảnh chụp nhanh một con đang được vẽ: sheet + hàng animation + cột frame đang hiện + cờ lật.
## Dùng để vẽ lại con vật ở chỗ khác khi nó không còn trong lưới (hiệu ứng bán — sell_burst.gd). Rỗng = chưa có band (không vẽ được).
func frame_snapshot(r: UnitRec) -> Dictionary:
	if r == null or r.stats == null:
		return {}
	var anim := r.anim
	if not UnitSkin.ANIMS.has(anim):
		anim = idle_anim
	var info: Array = UnitSkin.ANIMS[anim]
	var sheet := load(r.sheet_key()) as Texture2D
	if sheet == null:
		return {}
	return {
		"sheet": sheet,
		"row": int(info[0]),
		"col": _clock_frame(_band_key(r)),
		"flip": r.flip,
	}
