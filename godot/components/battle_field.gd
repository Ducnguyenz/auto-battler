class_name BattleField
extends Node2D
## Vẽ unit trong trận bằng MultiMesh (không tạo node cho từng unit).
## Dữ liệu nằm ở BattleUnitData. Field chỉ đọc danh sách đó, ghép atlas theo (sheet, animation) và vẽ:
##   Units: 1 instance/unit; Bars: 2 instance/unit (HP + stamina + mana trong một quad); Shield: 1 instance/unit = lớp giáp trắng đè lên 2 pixel HP;
##   Fx: 1 instance/unit = vết chém melee, vẽ bằng shader thủ tục; Proj: 1 instance/viên đạn, 1 MultiMeshInstance2D/texture; Skill: 1 instance/hiệu ứng kỹ năng (vết chém), 1 lớp/texture.
## Dùng lại shader/atlas của UnitField để giao diện trận và màn chuẩn bị giống nhau. Không có hover/kéo: unit trong trận không phải đối tượng drag.

const UNIT_SHADER := preload("res://shader/unit_mesh.gdshader")
const BAR_SHADER := preload("res://shader/unit_bar.gdshader")
## Lớp giáp (shield) vẽ đè lên thanh HP trong trận. Tách shader riêng để chỉ phủ 2 pixel HP, không đụng viền/stamina/mana của unit_bar.
const SHIELD_SHADER := preload("res://shader/unit_shield_bar.gdshader")
## Vết chém melee vẽ bằng một quad + shader thủ tục, không node.
const FX_SHADER := preload("res://shader/battle_attack_fx.gdshader")
## Viên đạn: chỉ còn dữ liệu BattleProjectile và một quad texture/texture (MultiMesh).
const PROJECTILE_SHADER := preload("res://shader/battle_projectile.gdshader")
## Hiệu ứng kỹ năng: chỉ còn BattleAbilityFx và một quad texture/texture.
const ABILITY_FX_SHADER := preload("res://shader/battle_ability_fx.gdshader")

## Cùng hệ số với UnitField (một pixel sheet = 2 pixel màn hình).
const SCALE := Vector2(2, 2)
const SPRITE_OFFSET := Vector2(0, -24)
const BAR_OFFSET := Vector2(0, -50)
const BAR_QUAD := Vector2(16, 6)
## Vết chém: quad vuông quanh thân unit (pixel màn hình).
const FX_QUAD := 72.0
const FX_OFFSET := Vector2(0, -24)
## Viên đạn: một pixel texture = 2 pixel màn hình, giống tỉ lệ unit.
const PROJECTILE_SCALE := 2.0
const PROJECTILE_Z := 2

const TIER_BORDER_COLORS := [
	Color("84451c"),
	Color("c9c9d2"),
	Color("ffd24a"),
	Color("7fe9ff"),
]

## Tiền tố khoá đồng hồ để trận và màn chuẩn bị không dùng chung clock: khi BattleField bị xoá, UnitField đang dùng clock cùng sheet sẽ không bị dừng theo.
const CLOCK_PREFIX := "battle|"

var _atlas: UnitMeshAtlas
## key "battle|<sheet>|<anim>" -> { band, clock, slots, last_frame }
var _bands := {}
var _data: Array[BattleUnitData] = []
var _dirty := true
## data -> "_band_key" của lần rebuild gần nhất. Dùng để phát hiện anim đổi (ví dụ idle -> run) mà không phải rebuild mỗi frame.
var _last_anim_keys := {}

var _units_mm: MultiMesh
var _bars_mm: MultiMesh
var _shield_mm: MultiMesh
var _fx_mm: MultiMesh
var _units_mat: ShaderMaterial
var _bar_mats: Array[ShaderMaterial] = []
var _shield_mat: ShaderMaterial
var _fx_mat: ShaderMaterial

## texture path -> { "mm": MultiMesh, "node": MultiMeshInstance2D }. Mỗi texture một lớp riêng vì MultiMesh chỉ dùng được 1 texture/material.
var _proj_layers := {}
var _proj_seq := 0

## texture path -> { "mm", "node" } cho hiệu ứng kỹ năng (vết chém).
var _ability_layers := {}
var _ability_seq := 0

## Autoload UnitAnim; null khi chạy test bằng --script.
var _anim: Node
var _own_clocks := {}


## Tạo atlas và các lớp vẽ (unit, thanh, giáp, đạn, kỹ năng).
func _ready() -> void:
	_anim = get_node_or_null(^"/root/UnitAnim")
	_atlas = UnitMeshAtlas.new(UnitSkin.COLS, Vector2i(UnitSkin.FRAME_W, UnitSkin.FRAME_H), 16)
	_build_layers()
	z_index = -390
	visible = false
	set_process(true)


## Tạo các MultiMesh dùng chung cho unit/thanh/giáp trong trận.
func _build_layers() -> void:
	_units_mm = _make_multimesh(UnitSkin.FRAME_W, UnitSkin.FRAME_H)
	_units_mat = _make_unit_material()
	var units := MultiMeshInstance2D.new()
	units.name = "Units"
	units.multimesh = _units_mm
	units.material = _units_mat
	units.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(units)

	_bars_mm = _make_multimesh(int(BAR_QUAD.x), int(BAR_QUAD.y))
	_bar_mats.append(_make_bar_material())
	var bars := MultiMeshInstance2D.new()
	bars.name = "Bars"
	bars.multimesh = _bars_mm
	bars.material = _bar_mats[0]
	bars.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(bars)

	# Lớp giáp: cùng quad với thanh bar, vẽ sau Bars nên nằm đè lên phần HP.
	_shield_mm = _make_multimesh(int(BAR_QUAD.x), int(BAR_QUAD.y))
	_shield_mat = ShaderMaterial.new()
	_shield_mat.shader = SHIELD_SHADER
	_shield_mat.set_shader_parameter("quad_px", BAR_QUAD)
	var shields := MultiMeshInstance2D.new()
	shields.name = "ShieldBars"
	shields.multimesh = _shield_mm
	shields.material = _shield_mat
	shields.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(shields)

	_fx_mm = _make_multimesh(int(FX_QUAD), int(FX_QUAD))
	_fx_mat = ShaderMaterial.new()
	_fx_mat.shader = FX_SHADER
	var fx := MultiMeshInstance2D.new()
	fx.name = "Fx"
	fx.multimesh = _fx_mm
	fx.material = _fx_mat
	fx.z_index = 1
	fx.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(fx)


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


## Tạo material vẽ unit từ atlas dùng chung.
func _make_unit_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = UNIT_SHADER
	_apply_atlas_params(mat)
	mat.set_shader_parameter("thickness", 1)
	mat.set_shader_parameter("boost", 1.0)
	return mat


## Gán atlas/UV vào một shader material.
func _apply_atlas_params(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("atlas", _atlas.texture())
	mat.set_shader_parameter("frame_uv_size", _atlas.frame_uv_size())
	mat.set_shader_parameter("pad_uv", Vector2.ZERO)


## Tạo material vẽ thanh HP/mana/stamina.
func _make_bar_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = BAR_SHADER
	mat.set_shader_parameter("quad_px", BAR_QUAD)
	mat.set_shader_parameter("tier1_border", TIER_BORDER_COLORS[0])
	mat.set_shader_parameter("tier2_border", TIER_BORDER_COLORS[1])
	mat.set_shader_parameter("tier3_border", TIER_BORDER_COLORS[2])
	mat.set_shader_parameter("tier4_border", TIER_BORDER_COLORS[3])
	return mat


## Cập nhật toàn bộ danh sách unit đang có trong trận.
func set_units(units: Array[BattleUnitData]) -> void:
	_data = units.duplicate()
	_dirty = true


## Gọi mỗi frame sau khi BattleSim tick. Chỉ ghi lại transform/thanh bar; nếu animation của unit đổi thì đánh dấu để _rebuild() chạy ở frame sau.
func sync_positions() -> void:
	if _dirty or _data.is_empty() or _units_mm == null:
		return
	var anim_changed := false
	for data: BattleUnitData in _data:
		var key := _band_key(data)
		if _last_anim_keys.get(data, "") == key:
			continue
		anim_changed = true
		# Animation one-shot (ví dụ đánh) đã chạy xong -> quay lại frame 0 cho đòn đánh sau, nếu không clock dừng mãi ở frame cuối.
		_restart_one_shot(key)
	if anim_changed:
		_dirty = true
		return
	for i in _data.size():
		var data := _data[i]
		if data.slot != i:
			continue
		var key := _band_key(data)
		if not _bands.has(key):
			_dirty = true
			return
		var band := int(_bands[key]["band"])
		_write_unit(i, data, band, _clock_frame(key))
		_write_bars(_bars_mm, i * 2, data)
		_write_shield(i, data)
		_write_fx(i, data)


## Chạy lại đồng hồ one-shot nếu nó đã dừng ở frame cuối.
func _restart_one_shot(key: String) -> void:
	if not _bands.has(key):
		return
	var c: UnitAnimClock = _bands[key]["clock"]
	if c == null or c.loop or c.playing:
		return
	c.restart()


## Vẽ đạn đang bay. Gom đạn theo texture, mỗi texture một lớp MultiMeshInstance2D (tạo lần đầu) vì một MultiMesh chỉ dùng 1 texture.
## Đạn nhiều hay ít đều không rebuild unit: chỉ đổi instance_count của lớp đạn.
func set_projectiles(projectiles: Array[BattleProjectile]) -> void:
	if _proj_layers.is_empty() and projectiles.is_empty():
		return
	var groups := {}
	for p: BattleProjectile in projectiles:
		if p == null or p.texture == null:
			continue
		var key := _projectile_key(p.texture)
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(p)

	for key: String in groups:
		if not _proj_layers.has(key):
			_create_projectile_layer(key, (groups[key] as Array)[0].texture)

	for key: String in _proj_layers:
		var mm: MultiMesh = _proj_layers[key]["mm"]
		var list: Array = groups.get(key, [])
		mm.instance_count = list.size()
		for i in list.size():
			_write_projectile(mm, i, list[i] as BattleProjectile)


## Khoá lớp đạn theo đường dẫn texture (path rỗng thì theo instance id).
func _projectile_key(tex: Texture2D) -> String:
	if tex.resource_path != "":
		return tex.resource_path
	return "instance:%d" % tex.get_instance_id()


## Một lớp đạn = một MultiMeshInstance2D + quad đúng kích thước texture gốc.
func _create_projectile_layer(key: String, tex: Texture2D) -> void:
	var size := tex.get_size()
	var mm := _make_multimesh(maxi(int(size.x), 1), maxi(int(size.y), 1))
	var mat := ShaderMaterial.new()
	mat.shader = PROJECTILE_SHADER
	mat.set_shader_parameter("tex", tex)
	_proj_seq += 1
	var layer := MultiMeshInstance2D.new()
	layer.name = "Projectiles%d" % _proj_seq
	layer.multimesh = mm
	layer.material = mat
	layer.z_index = PROJECTILE_Z
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(layer)
	_proj_layers[key] = {"mm": mm, "node": layer}


## Transform đã chứa vị trí + góc xoay (mũi tên) + tỉ lệ; shader chỉ lấy màu.
func _write_projectile(mm: MultiMesh, i: int, p: BattleProjectile) -> void:
	var s := PROJECTILE_SCALE * p.visual_scale
	mm.set_instance_transform_2d(i,
		Transform2D(p.visual_rotation(), Vector2(s, s), 0.0, p.pos))


## Vẽ hiệu ứng kỹ năng (vết chém). Cùng cách gom theo texture như đạn; INSTANCE_CUSTOM.r = độ đậm để shader tự mờ dần trước khi BattleSim gỡ.
func set_ability_fx(effects: Array[BattleAbilityFx]) -> void:
	if _ability_layers.is_empty() and effects.is_empty():
		return
	var groups := {}
	for fx: BattleAbilityFx in effects:
		if fx == null or fx.texture == null:
			continue
		var key := _projectile_key(fx.texture)
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(fx)

	for key: String in groups:
		if not _ability_layers.has(key):
			_create_ability_layer(key, (groups[key] as Array)[0].texture)

	for key: String in _ability_layers:
		var mm: MultiMesh = _ability_layers[key]["mm"]
		var list: Array = groups.get(key, [])
		mm.instance_count = list.size()
		for i in list.size():
			_write_ability_fx(mm, i, list[i] as BattleAbilityFx)


## Tạo một lớp hiệu ứng kỹ năng cho một texture.
func _create_ability_layer(key: String, tex: Texture2D) -> void:
	var size := tex.get_size()
	var mm := _make_multimesh(maxi(int(size.x), 1), maxi(int(size.y), 1))
	var mat := ShaderMaterial.new()
	mat.shader = ABILITY_FX_SHADER
	mat.set_shader_parameter("tex", tex)
	_ability_seq += 1
	var layer := MultiMeshInstance2D.new()
	layer.name = "Abilities%d" % _ability_seq
	layer.multimesh = mm
	layer.material = mat
	layer.z_index = PROJECTILE_Z + 1
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(layer)
	_ability_layers[key] = {"mm": mm, "node": layer}


## Ghi một instance hiệu ứng kỹ năng vào MultiMesh tại vị trí chỉ định.
func _write_ability_fx(mm: MultiMesh, i: int, fx: BattleAbilityFx) -> void:
	var s := PROJECTILE_SCALE * fx.visual_scale
	var rot := fx.rotation()
	# Quay quanh `pivot` (ví dụ cán kiếm) thay vì quanh tâm ảnh: dịch góc để điểm pivot luôn nằm đúng fx.pos.
	var origin := fx.pos - Transform2D(rot, Vector2(s, s), 0.0, Vector2.ZERO) \
		* fx.pivot
	mm.set_instance_transform_2d(i,
		Transform2D(rot, Vector2(s, s), 0.0, origin))
	mm.set_instance_custom_data(i, Color(fx.alpha(), 1.0, 1.0, 1.0))


## Xoá sạch lớp trận (khi kết thúc trận).
func clear() -> void:
	_data.clear()
	_last_anim_keys.clear()
	if _units_mm != null:
		_units_mm.instance_count = 0
	if _bars_mm != null:
		_bars_mm.instance_count = 0
	if _shield_mm != null:
		_shield_mm.instance_count = 0
	if _fx_mm != null:
		_fx_mm.instance_count = 0
	for key in _proj_layers:
		var layer: Node = _proj_layers[key]["node"]
		if is_instance_valid(layer):
			layer.queue_free()
	_proj_layers.clear()
	for key in _ability_layers:
		var ability_layer: Node = _ability_layers[key]["node"]
		if is_instance_valid(ability_layer):
			ability_layer.queue_free()
	_ability_layers.clear()
	for key in _bands.keys():
		_release_clock(_bands[key]["clock"] as UnitAnimClock, key)
	_bands.clear()
	visible = false
	_dirty = false


## Rời cây: trả mọi đồng hồ animation về cho UnitAnim dùng chung.
func _exit_tree() -> void:
	for key in _bands.keys():
		_release_clock(_bands[key]["clock"] as UnitAnimClock, key)
	_bands.clear()
	_last_anim_keys.clear()
	_proj_layers.clear()
	_ability_layers.clear()


## Tick đồng hồ riêng nếu có và dựng lại khi danh sách unit thay đổi.
func _process(delta: float) -> void:
	_tick_own_clocks(delta)
	if _dirty:
		_rebuild()
	_tick_anim()


## Tick các đồng hồ riêng (khi thiếu autoload UnitAnim).
func _tick_own_clocks(delta: float) -> void:
	for key in _own_clocks:
		(_own_clocks[key] as UnitAnimClock).tick(delta)


## Đồng bộ frame hiện tại của từng band lên các instance.
func _tick_anim() -> void:
	for key in _bands:
		var b: Dictionary = _bands[key]
		var c: UnitAnimClock = b["clock"]
		if c == null or c.frame == int(b["last_frame"]):
			continue
		b["last_frame"] = c.frame
		var band := int(b["band"])
		for i: int in (b["slots"] as Array):
			if i >= 0 and i < _data.size():
				_write_unit(i, _data[i], band, c.frame)


## Dựng lại toàn bộ instance unit/thanh/giáp/fx theo danh sách hiện tại.
func _rebuild() -> void:
	_dirty = false
	_data.sort_custom(func(a: BattleUnitData, b: BattleUnitData) -> bool:
		return a.pos.y < b.pos.y)
	var n := _data.size()
	if _units_mm.instance_count != n:
		_units_mm.instance_count = n
	if _bars_mm.instance_count != n * 2:
		_bars_mm.instance_count = n * 2
	if _shield_mm.instance_count != n:
		_shield_mm.instance_count = n
	if _fx_mm.instance_count != n:
		_fx_mm.instance_count = n

	for key in _bands:
		(_bands[key]["slots"] as Array).clear()
	_last_anim_keys.clear()

	for i in n:
		var data := _data[i]
		var key := _band_key(data)
		var band := _band_for(data)
		data.slot = i
		_last_anim_keys[data] = key
		_write_unit(i, data, band, _clock_frame(key))
		_write_bars(_bars_mm, i * 2, data)
		_write_shield(i, data)
		_write_fx(i, data)
		(_bands[key]["slots"] as Array).append(i)

	_prune_bands()


## Khoá band của một unit theo sheet + animation đã phân giải.
func _band_key(data: BattleUnitData) -> String:
	var path := data.stats.skin_path if data.stats != null else ""
	return CLOCK_PREFIX + path + "|" + UnitSkin.resolve_anim(data.anim)


## Frame hiện tại của đồng hồ thuộc một band; 0 nếu chưa có band.
func _clock_frame(key: String) -> int:
	if not _bands.has(key):
		return 0
	var c: UnitAnimClock = _bands[key]["clock"]
	return c.frame if c != null else 0


## Lấy (hoặc tạo mới) band cho một unit theo sheet/animation của nó.
func _band_for(data: BattleUnitData) -> int:
	var key := _band_key(data)
	if _bands.has(key):
		return int(_bands[key]["band"])

	var anim := UnitSkin.resolve_anim(data.anim)
	if not UnitSkin.ANIMS.has(anim):
		anim = "idle"
	var info: Array = UnitSkin.ANIMS[anim]
	var row := int(info[0])
	var frames := int(info[1])
	var path := data.stats.skin_path if data.stats != null else ""
	var tex := load(path) as Texture2D
	var tex_before := _atlas.texture()
	var band := _atlas.add_band(tex, row, key)
	if _atlas.texture() != tex_before:
		_apply_atlas_params(_units_mat)
	var clock := _ensure_clock(CLOCK_PREFIX + path, anim, row, frames)
	_bands[key] = {"band": band, "clock": clock, "slots": [], "last_frame": -1}
	return band


## Lấy đồng hồ chung của một sheet/animation, hoặc tự tạo đồng hồ riêng nếu thiếu autoload.
func _ensure_clock(sheet_key: String, anim: String, row: int, frames: int) -> UnitAnimClock:
	if _anim != null:
		var c: UnitAnimClock = _anim.clock_for(sheet_key, anim)
		if c.anim != anim:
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


## Ghi một instance unit (vị trí, band, cột frame, cờ lật/chớp) vào MultiMesh.
func _write_unit(i: int, data: BattleUnitData, band: int, col: int) -> void:
	# Bit 0 = lật, bit 1 = viền (trận không dùng), bit 2..5 = độ chớp đỏ 0..15.
	var flash_step := flash_step_for(data.hurt_flash_ratio())
	var flags := 1.0 if data.flip else 0.0
	flags += float(flash_step) * 4.0
	_units_mm.set_instance_transform_2d(i,
		Transform2D(0.0, SCALE, 0.0, data.pos + SPRITE_OFFSET))
	_units_mm.set_instance_custom_data(i, Color(col, band, flags, data.phase))


## Độ chớp đỏ 0..1 -> 0..15 để nhét vào 4 bit cao của `flags` (custom data unit).
static func flash_step_for(ratio: float) -> int:
	return clampi(roundi(clampf(ratio, 0.0, 1.0) * 15.0), 0, 15)


## Ghi thanh HP/mana/stamina của một unit vào MultiMesh thanh.
func _write_bars(mm: MultiMesh, i: int, data: BattleUnitData) -> void:
	mm.set_instance_transform_2d(i,
		Transform2D(0.0, SCALE, 0.0, data.pos + BAR_OFFSET))
	var tier := 0.0
	if data.stats != null:
		tier = float(clampi(data.stats.tier, 1, 4) - 1) / 3.0
	mm.set_instance_custom_data(i,
		Color(data.hp_ratio(), data.mp_ratio(), data.stamina_ratio(), tier))


## Lớp giáp trắng đè lên thanh HP. INSTANCE_CUSTOM.x = tỉ lệ giáp còn lại; 0 = shader trả về trong suốt (unit không có item giáp).
func _write_shield(i: int, data: BattleUnitData) -> void:
	_shield_mm.set_instance_transform_2d(i,
		Transform2D(0.0, SCALE, 0.0, data.pos + BAR_OFFSET))
	_shield_mm.set_instance_custom_data(i,
		Color(data.shield_ratio(), 0.0, 0.0, 1.0))


## Vết chém melee. INSTANCE_CUSTOM = (dir_x, dir_y, progress, active):
## hướng được mã hoá 0..1 (dir × 0.5 + 0.5), active = 0 khi unit không đánh nên shader trả về trong suốt. Không đổi instance_count khi bật/tắt -> không rebuild.
func _write_fx(i: int, data: BattleUnitData) -> void:
	var active := 0.0
	var progress := 1.0
	if data.attack_fx_left > 0.0:
		active = 1.0
		progress = data.attack_fx_progress()
	var dir := data.attack_fx_dir
	_fx_mm.set_instance_transform_2d(i,
		Transform2D(0.0, Vector2.ONE, 0.0, data.pos + FX_OFFSET))
	_fx_mm.set_instance_custom_data(i, Color(
		dir.x * 0.5 + 0.5, dir.y * 0.5 + 0.5, progress, active))


## Bỏ các band không còn unit nào dùng và trả đồng hồ của chúng.
func _prune_bands() -> void:
	for key in _bands.keys():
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
