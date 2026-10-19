@tool
class_name SellPlace
extends Node2D
## VUNG BAN unit (bai giang season1_episode_07) — ban theo kieu data + mesh cua du an.
##
## VI SAO KHAC BAN GOC: `sell_portal.gd` cua bai giang la Area2D + CircleShape2D,
## dung `area_entered/area_exited` de biet con nao dang nam tren cong ban. Cach do
## chi dung khi unit la NODE co CollisionShape2D. Du an nay unit tren ban la DU LIEU
## (components/unit_rec.gd) ve bang MultiMesh (components/unit_field.gd), khong co
## gi de Area2D "cham" vao. Thay vao do, do bang HINH HOC: khung THAN con dang keo
## (cung khung bam chuot 22x36 cua UnitField) giao voi hinh chu nhat cua vung ban —
## xem contains_record().
##
##   dang keo   -> UnitMover.drop_record() hoi contains_record(rec) -> ban
##   dang hover -> phim "quick_sell" (S) -> ban luon (xem `bench_area`)
##
## Nho vay khong them node vat ly nao, va khong phai noi signal cho TUNG unit
## (ban goc noi `dropped` + `quick_sell_pressed` cho moi unit trong group "units",
## nen moi lan spawn/despawn lai phai noi lai).
##
## HIEN THI: dung LAI dung 2 component cua bench, chi doi mau sang do:
##   Fields/SellUnitGrid (UnitGrid 1x1) + Fields/SellPlayArea (PlayArea, tile 96x96)
##   Highlights/SellTileHighlight (TileHighlighter) + Highlights/SellAreaBorder (AreaBorder)
## Nen vung ban "sang" giong het 1 o bench: UnitMover bat/tat ca 3 vung cung luc
## (xem set_highlighters), o do tu chay theo con dang keo
## (PlayArea.get_pointer_global doc group "dragging"), va vien chi hien khi keo.
##
## Kich thuoc vung = `tile_size` cua SellPlayArea, goc = Fields/SellUnitGrid:
## mac dinh (800,480)-(896,576) — phu dung cai nha tren ban do bake.
##
## Cach dung trong scene: gan `area` (PlayArea do hinh chu nhat + do vien), `field`
## (UnitField — biet dang keo con nao), `spawner` (thu hoi record khi ban),
## `bench_area` (pham vi cho phep ban nhanh bang phim) va `player_stats` (cong vang).

## Phat ra sau khi ban xong (de HUD / shop sau nay bat vao, khong bat buoc).
signal unit_sold(rec: UnitRec, gold: int)

@export_group("Lien ket")
## Vung ban: PlayArea chi de do HINH CHU NHAT + do vien o (xem Fields/SellPlayArea).
## PlayArea nay KHONG nam trong `play_areas` cua UnitMover — no chi de ban, khong de dat.
@export var area: PlayArea
## Nguon su that ve "dang keo con nao / dang hover con nao".
@export var field: UnitField
## Noi thu hoi record khi ban (components/unit_spawner.gd).
@export var spawner: UnitSpawner
## Vung duoc phep BAN NHANH bang phim (thuong la bench). Bo trong = tat ban nhanh.
@export var bench_area: PlayArea

@export_group("Tien")
## Vi tien cua nguoi choi (data/player/player_stats.tres). Bo trong = chi thu hoi unit.
@export var player_stats: PlayerStats

@export_group("Hien thi gia ban")
## O chua gia ban: hien khi co con DANG KEO nam trong vung, an khi khong.
@export var value_box: Control
## Label hien gia ban (giong %GoldLabel cua bai giang).
@export var value_label: Label

@export_group("Xem truoc trong editor")
## Ve khung vung ban trong 2D editor (chi de NHIN cho de canh vi tri).
@export var preview_in_editor := true
## Ep ve xem truoc CA KHI khong o trong editor — chi de test rieng phan ve
## (xem _draw). Luc chay game binh thuong luon false.
@export var force_preview := false : set = _set_force_preview
## Kich thuoc khung (pixel) — phai KHOP `tile_size` cua `area`.
@export var zone_size := Vector2(96, 96)
## Day khung di so voi goc node (pixel).
@export var zone_offset := Vector2.ZERO

@export_group("Bat/tat")
## Tat = khong ban duoc (ca keo tha lan phim): dung khi vung ban chua mo khoa.
@export var active := true : set = _set_active

## Mau khung xem truoc trong editor (do — cung mau voi vien luc choi).
const PREVIEW_COLOR := Color(0.878431, 0.294118, 0.294118, 0.9)


func _ready() -> void:
	_check_links()
	if not active:
		_hide_all()
	elif value_box != null:
		value_box.visible = false


func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or force_preview:
		# Editor (hoac che do xem truoc): ve lai khung moi frame, nen sua so trong
		# Inspector la thay ngay (giong UnitSpawner._process).
		if preview_in_editor or force_preview:
			queue_redraw()
		return
	_refresh_value_preview()


## Bat `force_preview` tu test = bat luon _process de ve lai (xem _draw).
func _set_force_preview(value: bool) -> void:
	force_preview = value
	if not is_inside_tree():
		return
	if value:
		set_process(true)
	queue_redraw()


# ---------------------------------------------------------------------------
# Hinh hoc: con nay co nam trong vung ban khong
# ---------------------------------------------------------------------------
## Khung BAM CHUOT cua 1 unit — giong UnitField.PICK_SIZE / PICK_OFFSET (AABB cua
## CapsuleShape2D cu). Dung de biet con dang keo co "nam tren" vung ban khong: ban
## goc dung Area2D cua CA THAN unit cham vao CircleShape2D cua cong ban, nen o day
## cung lay than con (khung nay) chu khong phai moi goc chan.
const BODY_SIZE := Vector2(22, 36)
const BODY_OFFSET := Vector2(0, -18)


## Hinh chu nhat cua vung ban theo toa do THE GIOI. Lay tu `area` (nguon su that:
## PlayArea.get_area_rect) — neu chua gan `area` thi dung `zone_size` cua node.
func get_zone_rect() -> Rect2:
	if area != null:
		return area.get_area_rect()
	return Rect2(global_position + zone_offset, zone_size)


## Diem co nam trong vung ban khong. Vung dang tat (`active = false`) -> luon false,
## nen UnitMover se xu ly nhu cu (tha ra ngoai -> tra unit ve cho cu).
func contains(pos: Vector2) -> bool:
	if not active:
		return false
	return get_zone_rect().has_point(pos)


## Con DANG KEO co nam tren vung ban khong (than con giao voi vung).
## Day la phep thu ma UnitMover dung khi tha — va cung la dieu kien hien o gia ban,
## nen "thay so vang" va "tha la ban" luon khop nhau.
func contains_record(rec: UnitRec) -> bool:
	if not active or rec == null:
		return false
	var body := Rect2(rec.pos + BODY_OFFSET - BODY_SIZE * 0.5, BODY_SIZE)
	return get_zone_rect().intersects(body)


# ---------------------------------------------------------------------------
# Ban unit
# ---------------------------------------------------------------------------
## Ban 1 record: cong vang cho nguoi choi + thu hoi record (mesh tu bien mat vi
## record khong con nam trong luoi nao). Tra ve true neu ban duoc.
func sell(rec: UnitRec) -> bool:
	if not active or rec == null or rec.stats == null:
		return false
	var gold := _gold_value(rec)
	if player_stats != null:
		player_stats.gold += gold
	if spawner != null:
		spawner.despawn(rec)
	if value_box != null:
		value_box.visible = false
	unit_sold.emit(rec, gold)
	return true


## Gia ban 1 con (giong `SellPortal._sell_unit` cua bai giang: gia = gold_cost * 3^(tier-1)).
func _gold_value(rec: UnitRec) -> int:
	if rec == null or rec.stats == null:
		return 0
	return rec.stats.get_gold_value()


## Canh o gia ban: hien khi co con DANG KEO nam trong vung, an khi khong.
func _refresh_value_preview() -> void:
	if value_box == null:
		return
	var r := _dragged_record()
	var inside := contains_record(r)
	if value_box.visible != inside:
		value_box.visible = inside
	if inside and value_label != null:
		value_label.text = str(_gold_value(r))


## Con DANG KEO (null = khong keo). Luc keo thi field da bo hover (xem UnitField._update_hover).
func _dragged_record() -> UnitRec:
	if field == null:
		return null
	return field.drag_record()


# ---------------------------------------------------------------------------
# Ban nhanh bang phim (S)
# ---------------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not active:
		return
	if not event.is_action_pressed("quick_sell"):
		return
	var r := _hovered_quick_sell_record()
	if r == null or not sell(r):
		return
	get_viewport().set_input_as_handled()


## Con dang hover VA dang nam trong `bench_area` (mac dinh: chi bench, de khong ban
## nham con da xep tran). Bo trong `bench_area` = khong ban nhanh.
func _hovered_quick_sell_record() -> UnitRec:
	if field == null or bench_area == null:
		return null
	var r := field.hover_record()
	if r == null or r.area != bench_area:
		return null
	return r


# ---------------------------------------------------------------------------
# Vien (do chung voi arena/bench — UnitMover goi)
# ---------------------------------------------------------------------------
## Bat/tat vien vung + o vung ban. UnitMover goi cung luc voi arena/bench nen 3 vung
## luon dong bo (xem UnitMover._set_highlighters).
func set_highlighters(enabled: bool) -> void:
	if area == null:
		return
	var on := enabled and active
	if area.area_border != null:
		area.area_border.enabled = on
	if area.tile_highlighter != null:
		area.tile_highlighter.enabled = on


func _set_active(value: bool) -> void:
	active = value
	if not is_inside_tree():
		return  # chua _ready: _ready se ap dung lai
	if not active:
		_hide_all()


func _hide_all() -> void:
	set_highlighters(false)
	if value_box != null:
		value_box.visible = false


# ---------------------------------------------------------------------------
# Kiem tra lien ket (chi canh bao, khong chan chay)
# ---------------------------------------------------------------------------
func _check_links() -> void:
	if area != null and not Vector2(area.tile_size).is_equal_approx(zone_size):
		push_warning("SellPlace: `zone_size` (%s) khac `tile_size` cua vung ban (%s) -> khung xem truoc se lech." % [
			zone_size, Vector2(area.tile_size)])
	if area != null and (area.area_border == null or area.tile_highlighter == null):
		push_warning("SellPlace: vung ban (%s) chua gan `area_border` / `tile_highlighter` -> khong sang vien duoc." % area.name)
	if field == null:
		push_warning("SellPlace: chua gan `field` -> khong biet con nao dang keo/hover.")


# ---------------------------------------------------------------------------
# Xem truoc trong editor
# ---------------------------------------------------------------------------
func _draw() -> void:
	if not (Engine.is_editor_hint() or force_preview) or not preview_in_editor:
		return
	var r := Rect2(zone_offset, zone_size)
	draw_rect(r, PREVIEW_COLOR, false, 1.5)
	# 2 duong cheo mo cho de thay khung khi nam de len hoa tiet ban do.
	var faint := Color(PREVIEW_COLOR.r, PREVIEW_COLOR.g, PREVIEW_COLOR.b, 0.22)
	draw_line(r.position, r.end, faint, 1.0)
	draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), faint, 1.0)
