class_name UnitField
extends Node2D
## Ve TOAN BO unit tren cac PlayArea bang MultiMeshInstance2D — KHONG con node
## cho tung unit (thay Area2D + Skin + Sprite vien + 2 ProgressBar + ShaderMaterial
## cua ban cu).
##
## Vi sao: ban cu moi unit la 1 cay node, 121 unit ~ 35-61 ms/frame tren may
## khong GPU. MultiMesh gom het vao ~4 draw call: do lai mesh ~20-33 ms (ngang
## "chi ve sprite tro"), va chi phi khong tang theo so node.
##
## Du lieu that nam o UnitRec (components/unit_rec.gd) + luoi o cua PlayArea
## (UnitGrid.units). Field chi DOC ra de ve, va lo hover/keo.
##
## Vi sao phai ghep atlas (components/unit_mesh_atlas.gd): 1 MultiMesh chi co 1
## texture. Neu moi loai 1 MultiMesh rieng thi thu tu ve giua cac node la co dinh
## -> mat xep lop (y-sort) dung giua cac loai. Ghep chung => MOI unit trong 1 mesh,
## instance ve sau de len instance truoc, nen chi can sap instance theo y.
##
## Cac lop ve (4 MultiMeshInstance2D, tao trong _ready):
##   Units      : moi unit 1 instance (quad = frame + `outline_pad`, khong vien)
##   Bars       : moi unit 1 quad (hp + stamina + mana), cap 2 slot/unit
##   DragUnit   : DUNG 1 instance — con dang keo, z_index 99 (noi len tren cung)
##   DragBars   : DUNG 1 instance — thanh hp/stamina/mana cua con dang keo
## Con dang keo bi bo khoi lop Units (khong con trong luoi) va ve o lop Drag*,
## dung y "tat o mesh cho do roi hien theo con tro" — xem _try_begin_drag.
##
## Hover: chi bat co trong INSTANCE_CUSTOM cua chinh instance do (sang vien TAI CHO,
## khong nang len lop tren — xem _set_hover). Vien ve bang chinh shader
## shader/unit_mesh.gdshader (cung thuat toan voi shader/sprite_outline.gdshader).

const UNIT_SHADER := preload("res://shader/unit_mesh.gdshader")
const BAR_SHADER := preload("res://shader/unit_bar.gdshader")

## 1 pixel sheet = 2 pixel man hinh (giong Skin cu: Unit scale 2 * Visuals 0.5 *
## Skin scale 2). Moi instance deu dung chung he so nay.
const SCALE := Vector2(2, 2)
## Tam sprite so voi goc unit (Skin.position (0,-24) nam trong Visuals scale 0.5).
const SPRITE_OFFSET := Vector2(0, -24)
## Tam quad thanh hp/mana/stamina so voi goc unit. Giu nguyen canh duoi cua
## thanh cu (cao 7 px) khi giam con 6 px (vien 1 + long 4 + vien 1).
const BAR_OFFSET := Vector2(0, -50)
## Kich thuoc quad thanh hp/mana/stamina, PIXEL SHEET (phai khop `quad_px` cua unit_bar).
const BAR_QUAD := Vector2(16, 6)
## z_index cua lop dang keo (noi len tren cung, giong _set_z_lifted cua ban cu).
const DRAG_Z := 99
## Vung nhan chuot = AABB cua CapsuleShape2D cu (radius 5.5, height 18, o (0,-9),
## Unit scale 2) -> 22x36, tam (0,-18). Dung tam de chuot vao dau nhan vat van bat.
## Lay tu UnitRec de keo unit / hover / tha item dung CUNG 1 vung.
const PICK_SIZE := UnitRec.PICK_SIZE
const PICK_OFFSET := UnitRec.PICK_OFFSET
## Cuong do vien khi hover (giong OutlineHighlighter.highlight_boost).
const HOVER_BOOST := 1.8

## Mau vien thanh mau theo cap gop: dong -> bac -> vang -> kim cuong.
## Khong dung icon tier nua; nguoi choi doc cap qua mau vien thanh HP.
const TIER_BORDER_COLORS := [
	Color("84451c"), # tier 1 - dong sam
	Color("c9c9d2"), # tier 2 - bac
	Color("ffd24a"), # tier 3 - vang
	Color("7fe9ff"), # tier 4 - kim cuong
]

@export_group("Lien ket")
## Cac vung luoi can ve (arena, bench...). Nguon du lieu la grid.units cua tung vung.
@export var play_areas: Array[PlayArea] = []
## Noi nhan keo/tha (logic dat o / doi cho). De trong = unit khong keo duoc.
@export var mover: UnitMover
## Tat = khong hover/keo duoc (van ve binh thuong).
@export var drag_enabled := true

@export_group("Ve")
## Ten animation cho unit dang o tren ban. Phai co trong UnitSkin.ANIMS.
@export var idle_anim := "idle"
## So band cap phat san cho atlas (moi band = 1 hang animation cua 1 sheet).
@export_range(1, 64) var atlas_bands := 16
## Vung dem quanh frame (pixel sheet) de ve duoc vien + glow RA NGOAI nhan vat.
## Vien chi hien khi hover/keo, nhung quad dung chung 1 mesh nen phai dem san cho
## MOI instance. Nho = ton it fill-rate hon (xem bao cao do hieu nang).
@export_range(0, 12) var outline_pad := 6

@export_group("Thanh hp/mana")
## Mau nen cua thanh hp/mana/stamina (#2a120e — nau dam hon ban cu).
## Vien ngoai doi theo cap gop, xem TIER_BORDER_COLORS.
@export var bar_bg_color := Color("2a120e") : set = _set_bar_colors
## Mau phan da day cua thanh hp.
@export var hp_fill_color := Color(0.0, 0.733333, 0.313726) : set = _set_bar_colors
## Mau phan da day cua thanh mana.
@export var mp_fill_color := Color(0.0, 0.654902, 0.937255) : set = _set_bar_colors
## Mau thanh stamina 1 px nam giua hp va mana.
@export var stamina_fill_color := Color(1.0, 0.839216, 0.258824) : set = _set_bar_colors

@export_group("Nghieng khi keo")
## Goc nghieng toi da khi keo nhanh (do) — giong VelocityBasedRotation cua unit.tscn.
@export var drag_max_tilt := 360.0
@export_range(0.03, 1.0, 0.01, "suffix:s") var drag_smooth_time := 0.12

var _atlas: UnitMeshAtlas
## key "<sheet>|<anim>" -> { band:int, clock:UnitAnimClock, slots:Array[int] }
var _bands := {}
## Ban sao danh sach record moi lan ve lai (da sap theo y).
var _recs: Array[UnitRec] = []
## Co "can ve lai" (luoi doi, vi tri doi...). Gop lai de moi frame ve 1 lan.
var _dirty := true

var _hover: UnitRec
var _drag: UnitRec
var _drag_start := Vector2.ZERO
var _drag_offset := Vector2.ZERO
## Con tro "gia" theo doi vi tri con dang keo: no nam trong group "dragging" nen
## PlayArea.get_pointer_global() van biet con tro dang o dau, va no cung la dich
## de VelocityBasedRotation tinh goc nghieng (proxy.rotation).
var _proxy: Node2D
var _tilt: VelocityBasedRotation

## Autoload UnitAnim (co the null khi chay test bang --script).
var _anim: Node
## Dong ho rieng dung khi khong co autoload (giong skin.gd): key -> UnitAnimClock.
var _own_clocks := {}

var _units_mm: MultiMesh
var _units_mat: ShaderMaterial
var _bars_mm: MultiMesh
var _drag_mm: MultiMesh
var _drag_mat: ShaderMaterial
var _drag_bars_mm: MultiMesh
## Cac material thanh hp/mana/stamina da tao (lop thuong + lop keo) — de doi mau ngay khi
## chinh trong Inspector (xem _set_bar_colors).
var _bar_mats: Array[ShaderMaterial] = []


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


func _exit_tree() -> void:
	if _proxy != null and _proxy.is_inside_tree():
		_proxy.remove_from_group("dragging")


## Co "can ve lai". UnitMover / UnitSpawner goi sau khi doi `pos` ma luoi khong doi.
func mark_dirty() -> void:
	_dirty = true


# ---------------------------------------------------------------------------
# Tao cac lop ve
# ---------------------------------------------------------------------------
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
	# z TUYET DOI: field nam o z thap (duoi lop phu thoi tiet) nen +99 theo kieu
	# tuong doi se van nam duoi. Giong ban cu: unit dang keo z_index = 99.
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


func _make_multimesh(w: int, h: int) -> MultiMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(w, h)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = 0
	return mm


func _make_unit_material(pad_px: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = UNIT_SHADER
	_apply_atlas_params(mat, pad_px)
	return mat


## Gan atlas + UV khung vao material. Goi lai khi atlas phai noi them hang (texture moi).
func _apply_atlas_params(mat: ShaderMaterial, pad_px: int) -> void:
	mat.set_shader_parameter("atlas", _atlas.texture())
	mat.set_shader_parameter("frame_uv_size", _atlas.frame_uv_size())
	mat.set_shader_parameter("pad_uv", _atlas.pad_uv(pad_px))


func _refresh_atlas_params() -> void:
	if _units_mat != null:
		_apply_atlas_params(_units_mat, outline_pad)
	if _drag_mat != null:
		_apply_atlas_params(_drag_mat, outline_pad)


func _make_bar_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = BAR_SHADER
	_apply_bar_colors(mat)
	if _bar_mats != null:
		_bar_mats.append(mat)
	return mat


## Mau thanh hp/mana/stamina (chinh duoc ngay trong Inspector luc game dang chay).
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


func _set_bar_colors(_value: Color) -> void:
	if _bar_mats == null:
		return
	for mat in _bar_mats:
		_apply_bar_colors(mat)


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
	# Bu goc giong ban cu: Skin (16x24, global scale 2) -> nua chieu cao = 24.
	_tilt.head_distance = float(UnitSkin.FRAME_H)
	_tilt.enabled = false
	add_child(_tilt)


# ---------------------------------------------------------------------------
# Vong lap moi frame
# ---------------------------------------------------------------------------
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


## Moi band co 1 dong ho chung; frame doi -> chi ghi lai cac instance cua band do
## (khong ve lai ca mesh). Day la phan "animation" cua mesh: dung chung dong ho
## voi skin.gd nen unit mesh va unit node luon cung frame.
func _tick_anim() -> void:
	for key in _bands:
		var b: Dictionary = _bands[key]
		var c: UnitAnimClock = b["clock"]
		if c == null or c.frame == int(b["last_frame"]):
			continue
		b["last_frame"] = c.frame
		var band := int(b["band"])
		for i: int in (b["slots"] as Array):
			# `_recs` duoc dung lai cung luc voi `slots` (xem _rebuild) -> an toan.
			if i >= 0 and i < _recs.size():
				_write_unit(i, _recs[i], band, c.frame)


## Khong co autoload UnitAnim (vd chay test bang --script) -> tu tick dong ho rieng.
func _tick_own_clocks(delta: float) -> void:
	for key in _own_clocks:
		(_own_clocks[key] as UnitAnimClock).tick(delta)


func _tick_slides(delta: float) -> void:
	for r in _recs:
		if r.sliding and r.tick_slide(delta):
			_dirty = true


# ---------------------------------------------------------------------------
# Ve lai
# ---------------------------------------------------------------------------
func _rebuild() -> void:
	_dirty = false
	var all := _collect()
	# Xep theo y: instance ve SAU nam TREN -> unit hang duoi (y lon) de len hang tren.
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


## Gom record tu luoi cua moi vung (nguon su that ve "unit dang o dau").
func _collect() -> Array[UnitRec]:
	var out: Array[UnitRec] = []
	for area: PlayArea in play_areas:
		if area == null or area.grid == null:
			continue
		for r: UnitRec in area.grid.get_all_units():
			# `r.unit != null` = dang co thuc the that (giai doan tran dau sau nay)
			# -> thuc the tu ve, field bo qua.
			if r != null and r.unit == null:
				out.append(r)
	return out


## Bo cac band khong con instance nao (tra dong ho lai cho UnitAnim).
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


func _release_clock(c: UnitAnimClock, key: String) -> void:
	if c == null:
		return
	if _anim != null:
		_anim.release(c, self)
	_own_clocks.erase(key)


func _band_key(r: UnitRec) -> String:
	return r.sheet_key() + "|" + r.anim


func _clock_frame(key: String) -> int:
	if not _bands.has(key):
		return 0
	var c: UnitAnimClock = _bands[key]["clock"]
	return c.frame if c != null else 0


## Lay (hoac tao) band cho record: ghep hang animation vao atlas + lay dong ho chung.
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
		# Atlas phai noi them hang -> texture MOI, material phai tro lai.
		_refresh_atlas_params()
	var clock := _ensure_clock(r.sheet_key(), anim, row, frames)
	_bands[key] = {"band": band, "clock": clock, "slots": [], "last_frame": -1}
	return band


## Dong ho chung (UnitAnim) cho 1 cap (sheet, anim); khong co autoload thi tu tick.
func _ensure_clock(sheet_key: String, anim: String, row: int, frames: int) -> UnitAnimClock:
	if _anim != null:
		var c: UnitAnimClock = _anim.clock_for(sheet_key, anim)
		if c.anim != anim:
			# Dong ho moi (chua ai chay anim nay) -> cau hinh + chay tu frame 0.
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


func _write_unit(i: int, r: UnitRec, band: int, col: int) -> void:
	var flags := 0.0
	if r.flip:
		flags += 1.0
	if r.hovering:
		flags += 2.0
	_units_mm.set_instance_transform_2d(i, Transform2D(0.0, SCALE, 0.0, r.pos + SPRITE_OFFSET))
	_units_mm.set_instance_custom_data(i, Color(col, band, flags, r.phase))


func _write_bars(mm: MultiMesh, i: int, r: UnitRec) -> void:
	mm.set_instance_transform_2d(i, Transform2D(0.0, SCALE, 0.0, r.pos + BAR_OFFSET))
	# Kenh alpha (w) = tier da chuan hoa 0..1 (tier 1..4) de shader doi mau vien.
	# Custom data chi co 8 bit nen dung 0, 1/3, 2/3, 1 thay vi 1..4 (tran 1.0).
	var tier := 0.0
	if r.stats != null:
		tier = float(clampi(r.stats.tier, 1, 4) - 1) / 3.0
	mm.set_instance_custom_data(i, Color(r.hp_ratio(), r.mp_ratio(),
		r.stamina_ratio(), tier))


## Ve lai 1 instance (dung khi frame animation doi hoac khi bat/tat vien hover).
func refresh_slot(r: UnitRec) -> void:
	if r == null or r.slot < 0 or r.slot >= _recs.size():
		return
	# `slot` co the da bi record khac chiem (record nay vua bi thu hoi / doi cho)
	# -> khong ghi de len instance cua nguoi khac.
	if _recs[r.slot] != r:
		return
	var key := _band_key(r)
	if not _bands.has(key):
		return
	_write_unit(r.slot, r, int(_bands[key]["band"]), _clock_frame(key))


# ---------------------------------------------------------------------------
# Lop "dang keo" (z_index 99)
# ---------------------------------------------------------------------------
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
func _update_hover() -> void:
	if not drag_enabled or _drag != null:
		_set_hover(null)
		return
	_set_hover(pick_at(get_global_mouse_position()))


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


## Ap thong so vien theo rarity (giong OutlineHighlighter._apply) + cuong do.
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


## Record dang o duoi 1 diem the gioi (null = khong co). Con nao "gan nguoi xem
## nhat" (y lon nhat) thang, giong thu tu ve.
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
# Keo / tha
# ---------------------------------------------------------------------------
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
	# Thong so vien cua lop keo (material rieng nen khong dung chung voi lop hover).
	_apply_outline_params(_drag_mat, r, HOVER_BOOST)
	# Con nay roi khoi lop mesh chung (va khoi luoi — UnitMover.begin_drag lo) va
	# duoc ve o lop Drag (z_index 99) theo con tro.
	_set_hover(null)
	if _proxy != null:
		_proxy.global_position = r.pos
		_proxy.rotation = 0.0
		_proxy.add_to_group("dragging")
	if _tilt != null:
		_tilt.enabled = true
	if mover != null:
		mover.begin_drag(r)


func _update_drag() -> void:
	# Vi tri su that cua record = theo chuot (+ do lech luc bat dau keo, de khong nhay).
	_drag.pos = get_global_mouse_position() + _drag_offset
	if _proxy != null:
		_proxy.global_position = _drag.pos  # _tilt doc vi tri nay de tinh goc nghieng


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


## Ket thuc hien thi keo khi record da bi thu hoi tu ben ngoai (vi du bam S de
## ban nhanh trong luc keo). KHONG dua record ve cho cu (no da sell/despawn):
## chi don lop drag + proxy va tat highlight de tha chuot sau do khong xu ly lai.
func abort_drag() -> void:
	_drag = null
	if _proxy != null and _proxy.is_inside_tree():
		_proxy.remove_from_group("dragging")
	if _tilt != null:
		_tilt.enabled = false
	_rebuild_drag_layer()
	if mover != null:
		mover.end_drag_after_sell()


## Debug (test/doc nhanh trang thai).
func debug_text() -> String:
	return "UnitField: %d unit, %d band, hover=%s, drag=%s, atlas=%d band" % [
		_recs.size(), _bands.size(),
		str(_hover.id) if _hover != null else "-",
		str(_drag.id) if _drag != null else "-",
		_atlas.band_count(),
	]


# ---------------------------------------------------------------------------
# Truy van trang thai (cho cac node khac doc: vung ban ep7, test)
# ---------------------------------------------------------------------------
## Record dang bi keo (null = khong keo). Vung ban doc `rec.pos` de biet co tha
## vao vung khong (xem components/sell_place.gd).
func drag_record() -> UnitRec:
	return _drag


## Record dang duoc chuot tro (null = khong). LUON null khi dang keo: luc keo field
## da bo hover (xem _update_hover), nen phim ban nhanh khong ban nham con dang keo.
func hover_record() -> UnitRec:
	return _hover


## Dang keo 1 unit khong.
func is_dragging() -> bool:
	return _drag != null


## Anh chup nhanh 1 con dang duoc ve: sheet + hang animation + cot frame dang hien +
## co lat. Dung de ve LAI con vat o cho khac khi no khong con trong luoi (hieu ung
## ban — components/fx/sell_burst.gd). Rong = chua co band (khong ve duoc).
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
