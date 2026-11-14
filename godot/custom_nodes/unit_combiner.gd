class_name UnitCombiner
extends Node
## GOP 3 UNIT CUNG TEN + CUNG TIER thanh 1 unit tier cao hon (ep11).
##
## Ban goc ep11 gan node UnitCombiner trong arena.tscn. Du an nay giu scene do
## nguyen ven nen UnitSpawner tu tao combiner luc chay (xem _setup_combiner).
##
## Khac ban goc:
##   - Don vi du lieu la UnitRec (khong phai node Unit). Con bi gop duoc thu hoi
##     ngay qua UnitSpawner.despawn -> o luoi trong ngay, khong bi treo trang thai.
##   - Gop theo lo (buffer) de mua lien 3 con chi chay 1 lan.
##   - CHUOI GOP kieu TFT: vd dang co 2 con 2 sao, mua them 3 con 1 sao ->
##       dot 1: 3 con 1 sao gop thanh 1 con 2 sao  (hieu ung bac)
##       (cho CHAIN_DELAY cho hieu ung dot 1 dien ra)
##       dot 2: con 2 sao moi + 2 con 2 sao co san gop thanh 3 sao (hieu ung vang)
##     Cac cap hieu ung chay NOI TIEP, khong chong len nhau. TFT cung lam the.
##   - Hieu ung bay vao nhau dung anh chup frame (CombineBurst), khong giu record
##     song trong luc animation.
##
## Luat: 3 con cung `stats.name` + cung `stats.tier` -> con dau (id nho nhat)
## duoc +1 tier; 2 con con lai bien mat. Tier toi da = 4 (kim cuong).

signal combined(survivor: UnitRec, consumed: Array[UnitRec])

## Am khi gop 3 unit. Tam dung levelup cho den khi co sfx combine rieng.
@export var combine_sound: AudioStream = AudioCues.COMBINE

## Gop cac lan spawn lien tiep trong khoang nay thanh 1 dot.
const BUFFER_TIME := 0.12
const MAX_TIER := 4
## Thoi gian cho giua 2 dot gop lien tiep trong 1 chuoi (~ thoi luong CombineBurst).
## Chinh cho khop: ngan qua -> 2 hieu ung dinh vao nhau, dai qua -> chuoi bi ngat quang.
const CHAIN_DELAY := 0.55

var spawner: UnitSpawner
var field: UnitField
var item_shop_ui: ItemShopUI

var _timer: Timer
var _running := false
var _pending := false


func setup(p_spawner: UnitSpawner, p_field: UnitField) -> void:
	spawner = p_spawner
	field = p_field
	if _timer == null:
		_timer = Timer.new()
		_timer.name = "BufferTimer"
		_timer.one_shot = true
		_timer.wait_time = BUFFER_TIME
		_timer.timeout.connect(_on_buffer_timeout)
		add_child(_timer)
	if spawner != null and not spawner.unit_spawned.is_connected(_on_unit_spawned):
		spawner.unit_spawned.connect(_on_unit_spawned)
	# Tha 1 con dang keo xuong co the tao thanh bo 3 (luc spawn con thu 3 no dang
	# nam ngoai luoi nen chua gop duoc) -> nghe ca thay doi luoi, van gop theo lo.
	if spawner != null:
		for area: PlayArea in [spawner.bench, spawner.game_area]:
			if area != null and area.grid != null \
				and not area.grid.unit_grid_changed.is_connected(queue_update):
				area.grid.unit_grid_changed.connect(queue_update)


func _on_unit_spawned(_rec: UnitRec) -> void:
	queue_update()


## Goi khi vua spawn / vua doi trang thai; timer gop cac lan lien tiep.
func queue_update() -> void:
	if _timer != null and is_inside_tree():
		_timer.start()


## Khi bench day: mua them 1 unit co the gop ngay voi 2 con cung ten/tier
## dang co (giong TFT). Khong can o trong cho unit moi.
func can_purchase_combine(stats: UnitStats) -> bool:
	return _purchase_pair(stats).size() == 2


## Gop unit vua mua (chi co stats, chua len luoi) voi 2 record dang co.
## Tra ve record song sau khi len tier, null neu khong du bo.
func purchase_combine(stats: UnitStats) -> UnitRec:
	var pair := _purchase_pair(stats)
	if pair.size() < 2:
		return null
	var survivor := pair[0]
	var victim := pair[1]
	# Record tam cho ban vua mua de dung chung hieu ung / signal nhu gop thuong.
	# No khong nam trong luoi nen despawn chi don record, khong mat o that.
	var incoming := UnitRec.new(stats)
	incoming.pos = victim.pos
	if not _combine(survivor, victim, incoming):
		return null
	# Co the con 2 con cung ten o tier moi -> de _run noi tiep chuoi gop.
	queue_update()
	return survivor


## 2 record cung ten + tier, sap theo id de ket qua on dinh.
func _purchase_pair(stats: UnitStats) -> Array[UnitRec]:
	var out: Array[UnitRec] = []
	if stats == null or stats.name == "" or stats.tier >= MAX_TIER or spawner == null:
		return out
	for rec: UnitRec in spawner.get_all_records():
		if rec == null or rec.stats == null:
			continue
		if rec.stats.name == stats.name and rec.stats.tier == stats.tier:
			out.append(rec)
			if out.size() == 2:
				break
	return out


func _on_buffer_timeout() -> void:
	if _running:
		_pending = true
		return
	_run()


func _run() -> void:
	if spawner == null:
		return
	if _running:
		_pending = true
		return
	_running = true
	while true:
		# MOI DOT CHI GOP 1 CAP (tier thap nhat dang co bo 3). Cap tren tu dong chay o
		# dot sau -> hieu ung noi tiep: bac xong roi moi toi vang, roi kim cuong.
		var merged := false
		for tier in [1, 2, 3]:
			for combo: Array in _find_triplets(tier):
				if _combine(combo[0] as UnitRec, combo[1] as UnitRec, combo[2] as UnitRec):
					merged = true
			if merged:
				break
		if not merged:
			break
		# Chi cho khi THUC SU con gop tiep (chuoi) — khong thi xong ngay, khong tre them.
		if not _has_any_triplet():
			break
		await get_tree().create_timer(CHAIN_DELAY).timeout
		if not is_inside_tree():
			_running = false
			return
	_running = false
	if _pending:
		_pending = false
		_run()


func _has_any_triplet() -> bool:
	for tier in [1, 2, 3]:
		if not _find_triplets(tier).is_empty():
			return true
	return false


## Tra ve cac bo 3 record cung ten + tier. Moi record chi nam trong 1 bo.
func _find_triplets(tier: int) -> Array[Array]:
	var groups := {}
	for rec: UnitRec in spawner.get_all_records():
		if rec == null or rec.stats == null or rec.stats.tier != tier:
			continue
		var key := rec.stats.name
		var group: Array = groups.get(key, [])
		group.append(rec)
		groups[key] = group

	var out: Array[Array] = []
	for group: Array in groups.values():
		group.sort_custom(func(a: UnitRec, b: UnitRec) -> bool: return a.id < b.id)
		var i := 0
		while i + 2 < group.size():
			out.append([group[i], group[i + 1], group[i + 2]])
			i += 3
	return out


## Gop 1 bo. Tra ve true neu thuc su co thay doi.
func _combine(survivor: UnitRec, victim_a: UnitRec, victim_b: UnitRec) -> bool:
	if survivor == null or victim_a == null or victim_b == null:
		return false
	if survivor.stats == null or survivor.stats.tier >= MAX_TIER:
		return false
	if spawner == null:
		return false

	var consumed: Array[UnitRec] = [victim_a, victim_b]

	# Thao toan bo trang bi cua tat ca unit tham gia ghep ve tui do de khong bi mat
	var shop_ui := _resolve_item_shop()
	if shop_ui != null:
		shop_ui.on_unit_combined(survivor, consumed)
	else:
		# Fallback khi khong co ItemShopUI trong test doc lap
		for rec: UnitRec in consumed:
			for stack: ItemInstance in rec.items.duplicate():
				if survivor.can_equip_item():
					survivor.equip_item(stack)
			rec.items.clear()

	var snapshots: Array[Dictionary] = []
	var from_positions: Array[Vector2] = []
	for rec: UnitRec in consumed:
		if field != null and is_instance_valid(field):
			snapshots.append(field.frame_snapshot(rec))
			from_positions.append(field.to_local(rec.pos + UnitField.SPRITE_OFFSET))
		# Thu hoi NGAY: o luoi trong tuc thi, khong de 2 con "chiem cho" trong luc
		# animation. Hieu ung dung ban sao frame o CombineBurst.
		spawner.despawn(rec)

	survivor.stats.tier = mini(survivor.stats.tier + 1, MAX_TIER)
	# HP/mana toi da doi theo tier -> nap lai de thanh bar o bench dung tier moi.
	survivor.reset_battle_stats()
	if field != null and is_instance_valid(field):
		field.mark_dirty()
		_play_effect(from_positions, field.to_local(survivor.pos + UnitField.SPRITE_OFFSET),
			snapshots, survivor.stats.tier)
	SFXPlayer.play(combine_sound)
	combined.emit(survivor, consumed)
	return true


func _resolve_item_shop() -> ItemShopUI:
	if is_instance_valid(item_shop_ui):
		return item_shop_ui
	if spawner != null and is_instance_valid(spawner):
		var parent := spawner.get_parent()
		if parent != null:
			var arena := parent.get_parent()
			if arena != null:
				item_shop_ui = arena.find_child("ItemShopUI", true, false) as ItemShopUI
				if item_shop_ui != null:
					return item_shop_ui
	var root := get_tree().current_scene if is_inside_tree() else null
	if root != null:
		item_shop_ui = root.find_child("ItemShopUI", true, false) as ItemShopUI
	return item_shop_ui


func _play_effect(from_positions: Array[Vector2], target: Vector2,
		snapshots: Array[Dictionary], new_tier: int) -> void:
	if from_positions.is_empty() or field == null or not is_instance_valid(field):
		return
	var fx := CombineBurst.new()
	fx.name = "CombineBurst"
	field.add_child(fx)
	fx.begin(from_positions, target, snapshots, new_tier)
