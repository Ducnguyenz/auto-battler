class_name UnitRec
extends RefCounted
## 1 unit tren ban = DU LIEU, khong phai node.
##
## Vi sao: giai doan nay unit chi can "co mat + hien dung animation + keo tha duoc",
## chua can 1 thuc the that (Area2D + Collision + 2 ProgressBar + ShaderMaterial +
## _process rieng cho tung con). Moi thu hien thi do components/unit_field.gd ve
## bang MultiMeshInstance2D; con vi tri / o / trang thai nam o day.
##
## Du lieu TRAN DAU la BattleUnitData (data/battle/battle_unit_data.gd): cung la
## RefCounted, khong tao node. `unit` o duoi la duong cu, giu lai cho test ep10.
##
## Vong doi 1 record:
##   UnitSpawner.spawn_unit(stats)  -> tao record + xep vao o trong (PlayArea)
##   UnitGrid.units                 -> giu record theo o (nguon su that ve O)
##   UnitField                      -> ve record bang mesh, bat hover/keo
##   UnitMover                      -> doi cho / snap / tra ve cho cu (doi `pos`)
##   UnitSpawner.despawn(rec)       -> bo khoi luoi (khong con duoc ve)

## So thu tu (tang dan) — de doc log / dung lam id khi can.
var id := 0
var stats: UnitStats

## Vung dang giu record (null = dang bi keo ra khoi moi vung).
var area: PlayArea
## O trong luoi cua `area` (INVALID neu khong thuoc vung nao).
var tile := Vector2i(-1, -1)

## Vi tri HIEN TAI (toa do the gioi). Day la "vi tri su that" — mesh ve theo day,
## nen truot/snap/doi cho chi can doi `pos` (xem slide_to / UnitField._process).
var pos := Vector2.ZERO

## Lat nguoc hinh (flip_h cua skin cu).
var flip := false
## Ten animation dang chay (khoa vao dong ho chung UnitAnim theo (sheet, anim)).
var anim := "idle"
## Dang duoc chuot tro (chi de ve vien).
var hovering := false
## Lech thoi gian cho hieu ung vien (nhu `phase` ngau nhien cua OutlineHighlighter).
var phase := 0.0

## Thanh HP/mana/stamina. HP/mana lay tu UnitStats (max_health theo tier,
## starting_mana) — cung bo gia tri voi tran dau (ep6), stamina tam giu 100.
var hp := 67.0
var hp_max := 100.0
var mp := 45.0
var mp_max := 100.0
## Stamina: hien 1 px vang giua HP va mana (chua co gameplay tieu hao -> day).
var stamina := 100.0
var stamina_max := 100.0

## Trang bi dang mac (toi da MAX_ITEMS). Item chi la du lieu; khi vao tran
## BattleRoster copy sang BattleUnitData roi moi cong modifier.
const MAX_ITEMS := 3
var items: Array[ItemInstance] = []

## Vung bam chuot cua unit (giong UnitField.PICK_SIZE / PICK_OFFSET): AABB cua
## CapsuleShape2D cu (radius 5.5, height 18, scale 2) -> 22x36, tam (0, -18).
## Dung CHUNG cho keo unit, hover, va tha item (ItemShopUI) de moi thu khop nhau.
const PICK_SIZE := Vector2(22, 36)
const PICK_OFFSET := Vector2(0, -18)

## Thuc the that (unit.tscn). Giai doan hien tai LUON null — de danh cho tran dau.
## Khi gan node sau khi record da nam trong luoi, bao luoi theo doi `tree_exited`
## de o tu trong neu node bi xoa truc tiep (giong ep10).
var unit: Unit : set = _set_unit

## Chi so instance trong luoi mesh cua UnitField (field cap nhat moi lan ve lai).
## Dung de chi ghi lai 1 instance khi hover / khi frame animation doi.
var slot := -1

## --- Truot (snap / doi cho / tra ve cho cu) ---
var _slide_from := Vector2.ZERO
var _slide_to := Vector2.ZERO
var _slide_t := 0.0
var _slide_dur := 0.0
var _slide_arc := 0.0
## true = dang truot -> UnitField phai tick moi frame.
var sliding := false

var _sheet_key := ""


func _init(p_stats: UnitStats = null) -> void:
	# Moi record phai co ban sao rieng: tier cua 1 con duoc nang khi gop se khong
	# lam doi tier cua cac con khac / the shop dang dung chung resource goc.
	stats = p_stats.duplicate() as UnitStats if p_stats != null else null
	if stats != null:
		_grab_sheet_key()
		reset_battle_stats()


## Nap lai HP/mana tu stats (max_health theo tier, starting_mana). Goi khi tao
## record va sau khi len tier: ngoai tran chua bi tru HP nen luon day.
## (Tran dau reset lan nua khi vao tran — xem BattleRoster.build.)
func reset_battle_stats() -> void:
	if stats == null:
		return
	hp_max = float(stats.get_max_health())
	hp = hp_max
	mp_max = float(stats.max_mana)
	mp = float(stats.starting_mana)


## Gan/go node that -> nho luoi noi lai signal `tree_exited` cho dung o hien tai.
func _set_unit(value: Unit) -> void:
	if unit == value:
		return
	unit = value
	if area != null and is_instance_valid(area) and is_instance_valid(area.grid):
		area.grid.sync_unit_watch(self)


func _grab_sheet_key() -> void:
	var path := stats.skin_path if stats != null else ""
	if path == "":
		return
	# Load 1 lan roi nho lai: texture da nam trong cache cua ResourceLoader, nhung
	# goi lai moi lan ve lai (121 con * moi lan) thi ton vo ich.
	var tex := load(path) as Texture2D
	if tex != null and tex.resource_path != "":
		_sheet_key = tex.resource_path
	else:
		_sheet_key = path


## Khoa "bo skin": 1 sheet = 1 nhom animation (giong UnitSkin._sheet_key).
func sheet_key() -> String:
	if _sheet_key == "":
		_grab_sheet_key()
	return _sheet_key


func hp_ratio() -> float:
	return clampf(hp / maxf(hp_max, 0.001), 0.0, 1.0)


func mp_ratio() -> float:
	return clampf(mp / maxf(mp_max, 0.001), 0.0, 1.0)


func stamina_ratio() -> float:
	return clampf(stamina / maxf(stamina_max, 0.001), 0.0, 1.0)


func is_valid() -> bool:
	return stats != null


## Ban sao danh sach item (khong cho noi khac sua mang goc).
func get_items() -> Array[ItemInstance]:
	var out: Array[ItemInstance] = []
	out.append_array(items)
	return out


func item_count() -> int:
	return items.size()


func can_equip_item() -> bool:
	return items.size() < MAX_ITEMS


## Gan 1 item vao o cuoi. Tra false khi da du 3.
func equip_item(stack: ItemInstance) -> bool:
	if stack == null or not can_equip_item():
		return false
	items.append(stack)
	return true


func remove_item_at(index: int) -> ItemInstance:
	if index < 0 or index >= items.size():
		return null
	return items.pop_at(index)


## Tim item component dang mac de ghep (ItemShopUI dung ItemDB de xac nhan recipe).
func find_item_index(item: Item) -> int:
	if item == null:
		return -1
	for i in items.size():
		var stack := items[i]
		if stack != null and stack.item != null and stack.item.id == item.id:
			return i
	return -1


## Vung nhan chuot cua unit trong the gioi. `grow` = no rong them 2 ben (pixel)
## de tha item de trung hon (dau / chan / icon).
func pick_rect(grow := 0.0) -> Rect2:
	return pick_rect_at(pos, grow)


## Nhu pick_rect nhung cho 1 vi tri bat ky (vd BattleUnitData.pos trong tran).
static func pick_rect_at(anchor: Vector2, grow := 0.0) -> Rect2:
	var size := PICK_SIZE + Vector2.ONE * grow * 2.0
	var center := anchor + PICK_OFFSET
	return Rect2(center - size * 0.5, size)


## Khoang cach tu 1 diem the gioi toi vung nhan chuot (0 = nam trong vung).
func distance_to_pick(global_pos: Vector2) -> float:
	return pick_distance(pos, global_pos)


## Khoang cach tu 1 diem toi vung nhan chuot dat tai `anchor` (0 = trong vung).
static func pick_distance(anchor: Vector2, global_pos: Vector2) -> float:
	var rect := pick_rect_at(anchor)
	var delta := (global_pos - rect.get_center()).abs() - rect.size * 0.5
	return Vector2(maxf(delta.x, 0.0), maxf(delta.y, 0.0)).length()


## Truot toi `target` trong `duration` giay, nhac len `arc` px giua duong
## (giong Unit.glide_to). duration <= 0 = dat ngay.
func slide_to(target: Vector2, duration: float, arc: float) -> void:
	if duration <= 0.0:
		sliding = false
		pos = target
		return
	_slide_from = pos
	_slide_to = target
	_slide_arc = arc
	_slide_dur = maxf(duration, 0.0001)
	_slide_t = 0.0
	sliding = true


## UnitField goi moi frame cho cac record dang truot. Tra ve true neu `pos` doi.
func tick_slide(delta: float) -> bool:
	if not sliding:
		return false
	_slide_t += delta
	var t := clampf(_slide_t / _slide_dur, 0.0, 1.0)
	var p := _slide_from.lerp(_slide_to, t)
	# Cung parabol: cao nhat o giua duong -> cam giac nhac len roi roi xuong.
	p.y -= _slide_arc * 4.0 * t * (1.0 - t)
	pos = p
	if t >= 1.0:
		sliding = false
	return true
