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
##   dang keo            -> UnitMover.drop_record() hoi contains_record(rec) -> ban
##   dang keo + phim S   -> ban ngay (khong can tha / khong can bench)
##   dang hover + phim S -> ban ngay (chi khi hover trong `bench_area`)
##
## Nho vay khong them node vat ly nao, va khong phai noi signal cho TUNG unit
## (ban goc noi `dropped` + `quick_sell_pressed` cho moi unit trong group "units",
## nen moi lan spawn/despawn lai phai noi lai).
##
## VI TRI + KICH THUOC: chinh NGAY TRONG INSPECTOR CUA NODE NAY.
##   `position` (Transform) + `zone_size` (+ `zone_offset`) la NGUON SU THAT.
## Luc chay, _sync_area() day chung xuong `area`: SellUnitGrid la CON cua node nay
## nen tu chay theo `position`, con `area.tile_size` = `zone_size`. Nho vay vien do
## + o sang luon khop, KHONG phai sua tay SellPlayArea / SellTileHighlight nua.
##
## HIEN THI: dung LAI dung 2 component cua bench, chi doi mau sang do:
##   SellUnitGrid (UnitGrid 1x1) + SellPlayArea (PlayArea)
##   Highlights/SellTileHighlight (TileHighlighter) + Highlights/SellAreaBorder
## Nen vung ban "sang" giong het 1 o bench: UnitMover bat/tat ca 3 vung cung luc
## (xem set_highlighters), o do tu chay theo con dang keo
## (PlayArea.get_pointer_global doc group "dragging"), va vien chi hien khi keo.
##
## GIA BAN: 1 o GOP (Badge) gom chu "SELL" + so vang + dong vang, chi hien khi co
## con DANG KEO nam trong vung — xem _refresh_value_preview.
##
## BAN XONG: hieu ung components/fx/sell_burst.gd (con vat tan thanh dong vang bay len
## + so vang vua cong), xem _spawn_burst.
##
## Cach dung trong scene: gan `area` (PlayArea do hinh chu nhat + do vien), `field`
## (UnitField — biet dang keo con nao), `spawner` (thu hoi record khi ban),
## `bench_area` (pham vi cho phep ban nhanh bang phim), `player_stats` (cong vang),
## `badge` + `price_label` (o gia ban).

## Phat ra sau khi ban xong (de HUD / shop sau nay bat vao, khong bat buoc).
signal unit_sold(rec: UnitRec, gold: int)
## Phat ra sau khi ban item xong (de HUD / shop cap nhat neu can).
signal item_sold(item: ItemInstance, gold: int)

@export_group("Lien ket")
## Vung ban: PlayArea chi de do HINH CHU NHAT + do vien. THUONG LA CON CUA NODE NAY
## (SellPlayArea) — de `position` cua SellPlace keo ca vung theo.
## PlayArea nay KHONG nam trong `play_areas` cua UnitMover — no chi de ban, khong de dat.
@export var area: PlayArea
## Nguon su that ve "dang keo con nao / dang hover con nao".
@export var field: UnitField
## Noi thu hoi record khi ban (custom_nodes/unit_spawner.gd).
@export var spawner: UnitSpawner
## Vung duoc phep BAN NHANH bang phim khi chi HOVER (thuong la bench).
## Dang KEO thi ban duoc o bat ky vung nao, khong can bench_area.
## Bo trong = tat ban nhanh khi hover (van ban duoc luc dang keo).
@export var bench_area: PlayArea

@export_group("Tien")
## Vi tien cua nguoi choi (data/player/player_stats.tres). Bo trong = chi thu hoi unit.
@export var player_stats: PlayerStats

@export_group("Am thanh")
## Ban unit xong: tam dung coin_drop cho den khi co sfx sell rieng.
@export var sell_sound: AudioStream = AudioCues.SELL

@export_group("Hien thi gia ban")
## O gop "SELL + gia + dong vang": hien ngay khi bat dau KEO 1 con (o dau cung duoc),
## an khi tha xong / huy keo.
@export var badge: Control
## Label gia ban nam trong `badge` (giong %GoldLabel cua bai giang).
@export var price_label: Label
## Canh o gia ban theo chieu ngang: 0 = giua vung, 1 = sat mep trai, 2 = sat mep phai.
## Mac dinh GIUA vung (o gia ban ve tren cung nen khong bi con dang keo che mat chu).
## Doi sang Left/Right neu muon o gia ban tranh cho con vat dang keo.
@export_enum("Center", "Left", "Right") var badge_align := 0
## Lech them (pixel) so voi cho canh — keo len/xuong neu can.
@export var badge_offset := Vector2.ZERO

@export_group("Hieu ung khi ban")
## Bat hieu ung "unit tan thanh dong vang bay len" (components/fx/sell_burst.gd).
@export var burst_enabled := true

@export_group("Kich thuoc vung")
## Kich thuoc vung ban (pixel). DAY LA NGUON SU THAT: luc chay SellPlace day so nay
## xuong `area.tile_size`, nen chi can chinh o day (+ `position` cua node).
@export var zone_size := Vector2(96, 96) : set = _set_zone_size
## Day vung ban di so voi goc node (pixel). Thuong de (0,0).
@export var zone_offset := Vector2.ZERO : set = _set_zone_offset

@export_group("Xem truoc trong editor")
## Ve khung vung ban trong 2D editor (chi de NHIN cho de canh vi tri).
@export var preview_in_editor := true
## Ep ve xem truoc CA KHI khong o trong editor — chi de test rieng phan ve
## (xem _draw). Luc chay game binh thuong luon false.
@export var force_preview := false : set = _set_force_preview

@export_group("Bat/tat")
## Tat = khong ban duoc (ca keo tha lan phim): dung khi vung ban chua mo khoa.
@export var active := true : set = _set_active

## Mau khung xem truoc trong editor (do — cung mau voi vien luc choi).
const PREVIEW_COLOR := Color(0.878431, 0.294118, 0.294118, 0.9)
## Le 2 ben khi canh o gia ban sat mep trai / phai (pixel).
const BADGE_PAD := 10.0
## O gia ban khi con dang keo NHUNG CHUA nam trong vung ban (chua tha duoc) — mo di
## de phan biet voi luc o trong vung (sang len, tha la ban that).
const BADGE_DIM := Color(0.78, 0.78, 0.78, 0.62)


func _ready() -> void:
	# Chay ca trong editor (@tool) de xem truoc khung; nhung luc do KHONG sua vao
	# scene (xem _sync_area).
	_sync_area()
	_check_links()
	if not active:
		_hide_all()
	elif badge != null:
		badge.visible = false
		# Dat san cho dung NGAY tu dau: neu de (0,0) thi frame dau tien hien o se
		# nhay ve goc trai-tren cua vung roi moi nhay vao cho.
		_place_badge()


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


## Hinh chu nhat cua vung ban theo toa do THE GIOI — tinh TU NODE NAY
## (`position` + `zone_offset` + `zone_size`), khong phu thuoc `area`.
func get_zone_rect() -> Rect2:
	return Rect2(to_global(zone_offset), zone_size)


## Diem co nam trong vung ban khong. Vung dang tat (`active = false`) -> luon false,
## nen UnitMover se xu ly nhu cu (tha ra ngoai -> tra unit ve cho cu).
func contains(pos: Vector2, grow := 0.0) -> bool:
	if not active:
		return false
	var rect := get_zone_rect()
	if grow != 0.0:
		rect = rect.grow(grow)
	return rect.has_point(pos)


## Con DANG KEO co nam tren vung ban khong (than con giao voi vung).
## Day la phep thu ma UnitMover dung khi tha — va cung la dieu kien hien o gia ban,
## nen "thay so vang" va "tha la ban" luon khop nhau.
func contains_record(rec: UnitRec) -> bool:
	if not active or rec == null:
		return false
	var body := Rect2(rec.pos + BODY_OFFSET - BODY_SIZE * 0.5, BODY_SIZE)
	return get_zone_rect().intersects(body)


# ---------------------------------------------------------------------------
# Day hinh hoc xuong vung ban (PlayArea chi de ve vien / o sang)
# ---------------------------------------------------------------------------
## Dong bo `position` + `zone_size` + `zone_offset` cua node xuong `area`.
##
## Nho vay Inspector cua SellPlace la nguon su that DUY NHAT: doi vi tri / kich
## thuoc o day la ca vung ban (vien do + o sang + phep do trung) doi theo.
## Trong editor thi KHONG ghi vao node khac (tranh lam ban do "bi sua" moi lan mo
## scene) — luc do khung xem truoc _draw da ve dung roi.
func _sync_area() -> void:
	if area == null or Engine.is_editor_hint() or not is_inside_tree():
		return
	if area.grid != null:
		# SellUnitGrid thuong la con cua node nay -> chi can dat position local.
		# Neu ai do de no o cho khac thi day theo toa do the gioi.
		if area.grid.get_parent() == self:
			area.grid.position = zone_offset
		else:
			area.grid.global_position = global_position + zone_offset
	area.tile_size = Vector2i(roundi(zone_size.x), roundi(zone_size.y))
	# Vien + o sang chi tinh kich thuoc 1 lan luc _ready -> bao chung tinh lai.
	if area.area_border != null:
		area.area_border.refresh()
	if area.tile_highlighter != null:
		area.tile_highlighter.refresh()


func _set_zone_size(value: Vector2) -> void:
	# Nho nhat 1 pixel: tile_size = 0 se chia cho 0 trong PlayArea.
	zone_size = Vector2(maxf(value.x, 1.0), maxf(value.y, 1.0))
	queue_redraw()
	_sync_area()


func _set_zone_offset(value: Vector2) -> void:
	zone_offset = value
	queue_redraw()
	_sync_area()


# ---------------------------------------------------------------------------
# Ban unit
# ---------------------------------------------------------------------------
## Ban 1 record: cong vang cho nguoi choi + thu hoi record (mesh tu bien mat vi
## record khong con nam trong luoi nao) + chay hieu ung dong vang.
## Tra ve true neu ban duoc.
func sell(rec: UnitRec) -> bool:
	if not active or rec == null or rec.stats == null:
		return false
	var gold := _gold_value(rec)
	# Lay hinh dang con vat TRUOC khi thu hoi: sau do record khong con duoc ve nua.
	var snap := _snapshot(rec)
	var at := rec.pos
	if player_stats != null:
		player_stats.gold += gold
	if spawner != null:
		spawner.despawn(rec)
	_spawn_burst(at, snap, gold)
	SFXPlayer.play(sell_sound)
	if badge != null:
		badge.visible = false
	unit_sold.emit(rec, gold)
	return true


## Gia ban 1 con (giong `SellPortal._sell_unit` cua bai giang: gia = gold_cost * 3^(tier-1)).
func _gold_value(rec: UnitRec) -> int:
	if rec == null or rec.stats == null:
		return 0
	return rec.stats.get_gold_value()


## Anh chup nhanh con vat (sheet + frame dang hien) de ve lai thanh hieu ung.
## Rong = khong ve duoc (van con dong vang + so tien).
func _snapshot(rec: UnitRec) -> Dictionary:
	if field == null:
		return {}
	return field.frame_snapshot(rec)


## Chay hieu ung "tan thanh dong vang" tai cho con vua ban.
## Node hieu ung la CON cua SellPlace (ve SAU Units nen noi len tren) va tu xoa
## minh sau ~0.9s (xem components/fx/sell_burst.gd).
func _spawn_burst(at: Vector2, snap: Dictionary, gold: int) -> void:
	if not burst_enabled:
		return
	var fx := SellBurst.new()
	fx.name = "SellBurst"
	add_child(fx)
	fx.begin(to_local(at), snap, gold)


# ---------------------------------------------------------------------------
# Keo / ban item (trang bi)
# ---------------------------------------------------------------------------
var _dragged_item: ItemInstance = null
var _dragged_item_gold := 0


## Bat dau keo item tu ItemShopUI: hien vien + o gia ban voi gia tri cua item.
func begin_item_drag(stack: ItemInstance) -> void:
	if not active or stack == null or stack.item == null:
		return
	_dragged_item = stack
	_dragged_item_gold = maxi(stack.item.sell_value, 1)
	set_highlighters(true)
	if badge != null:
		badge.visible = true
		if price_label != null:
			price_label.text = str(_dragged_item_gold)
		_place_badge()
		var inside := contains(get_global_mouse_position(), 16.0)
		badge.modulate = Color.WHITE if inside else BADGE_DIM


## Cap nhat do sang cua badge khi chuot di chuyen trong luc keo item.
func update_item_drag(mouse_global_pos: Vector2 = Vector2.ZERO) -> void:
	if _dragged_item == null or badge == null:
		return
	var check_pos := mouse_global_pos
	if check_pos == Vector2.ZERO:
		check_pos = get_global_mouse_position()
	var inside := contains(check_pos, 16.0)
	badge.modulate = Color.WHITE if inside else BADGE_DIM


## Ket thuc keo item: tat vien + an o gia ban.
func end_item_drag() -> void:
	_dragged_item = null
	_dragged_item_gold = 0
	set_highlighters(false)
	if badge != null:
		badge.visible = false


## Ban 1 item: cong vang cho nguoi choi + hieu ung SellBurst vang bay + am thanh sell.
func sell_item(stack: ItemInstance, at: Vector2 = Vector2.ZERO) -> bool:
	if not active or stack == null or stack.item == null:
		return false
	var gold := maxi(stack.item.sell_value, 1)
	if player_stats != null:
		player_stats.gold += gold
	var burst_pos := at
	if burst_pos == Vector2.ZERO or not get_zone_rect().grow(32.0).has_point(burst_pos):
		burst_pos = get_zone_rect().get_center()
	_spawn_burst(burst_pos, {}, gold)
	SFXPlayer.play(sell_sound)
	end_item_drag()
	item_sold.emit(stack, gold)
	return true


# ---------------------------------------------------------------------------
# O gia ban
# ---------------------------------------------------------------------------
## Canh o gia ban: hien NGAY khi bat dau keo 1 con (dang o dau cung duoc -> nguoi
## choi biet ban duoc bao nhieu truoc khi quyet dinh tha), an khi khong keo.
## Luc dang o trong vung thi o gia ban sang len; o ngoai thi mo di (chua tha duoc).
func _refresh_value_preview() -> void:
	if badge == null:
		return
	if _dragged_item != null:
		if not badge.visible:
			badge.visible = true
		if price_label != null:
			price_label.text = str(_dragged_item_gold)
		_place_badge()
		var m_pos := get_global_mouse_position()
		badge.modulate = Color.WHITE if contains(m_pos, 16.0) else BADGE_DIM
		return

	var r := _dragged_record()
	var dragging := active and r != null
	if badge.visible != dragging:
		badge.visible = dragging
	if not dragging:
		return
	if price_label != null:
		price_label.text = str(_gold_value(r))
	_place_badge()
	badge.modulate = Color.WHITE if contains_record(r) else BADGE_DIM


## Dat o gia ban trong vung theo `badge_align` roi lech `badge_offset`. Vung co the
## doi kich thuoc bat cu luc nao (Inspector) nen khong the dat cung toa do trong scene.
## Goi moi frame luc dang hien: so trong `price_label` doi (1 -> 2 chu so) thi o
## tu canh lai, khong bi lech.
func _place_badge() -> void:
	var size := badge.get_combined_minimum_size()
	var x := (zone_size.x - size.x) * 0.5
	match badge_align:
		1:
			x = BADGE_PAD
		2:
			x = zone_size.x - size.x - BADGE_PAD
	var spot := zone_offset + Vector2(x, (zone_size.y - size.y) * 0.5) + badge_offset
	# Lam tron ve pixel nguyen: chu pixel font khong bi nhoe.
	badge.position = spot.round()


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
	var r := _quick_sell_record()
	if r == null:
		return
	var was_dragging := field.drag_record() == r
	if not sell(r):
		return
	if was_dragging:
		# Unit da bi sell/despawn; chi don lop keo, de tha chuot sau do khong
		# drop lai record da ban.
		field.abort_drag()
	get_viewport().set_input_as_handled()


## Con duoc ban bang phim S:
##   - dang KEO -> luon ban duoc (khong can bench, khong can tha vao vung ban)
##   - dang HOVER -> chi ban khi con nam trong `bench_area` (tranh ban nham con
##     da xep tran khi chi di chuot qua)
## Bo trong `bench_area` = khong ban nhanh khi hover (van ban duoc luc keo).
func _quick_sell_record() -> UnitRec:
	if field == null:
		return null
	var dragged := field.drag_record()
	if dragged != null:
		return dragged
	if bench_area == null:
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
	if badge != null:
		badge.visible = false
	_dragged_item = null
	_dragged_item_gold = 0


# ---------------------------------------------------------------------------
# Kiem tra lien ket (chi canh bao, khong chan chay)
# ---------------------------------------------------------------------------
func _check_links() -> void:
	if area != null and area.grid == null:
		push_warning("SellPlace: vung ban (%s) chua gan `grid` -> khong do duoc vien/o sang." % area.name)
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
