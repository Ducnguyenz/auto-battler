class_name UnitCombiner
extends Node
## Gộp 3 unit cùng tên + cùng tier thành một unit tier cao hơn.
## Đơn vị dữ liệu là UnitRec (không phải node Unit): con bị gộp được thu hồi ngay qua UnitSpawner.despawn -> ô lưới trống ngay, không bị treo trạng thái.
## Gộp theo lô (buffer) để mua liên tiếp 3 con chỉ chạy một lần.
## Chuỗi gộp kiểu TFT: ví dụ đang có 2 con 2 sao, mua thêm 3 con 1 sao -> đợt 1: 3 con 1 sao gộp thành 1 con 2 sao (hiệu ứng bạc), chờ CHAIN_DELAY, đợt 2: con 2 sao mới + 2 con 2 sao có sẵn gộp thành 3 sao (hiệu ứng vàng). Các đợt hiệu ứng chạy nối tiếp, không chồng lên nhau.
## Hiệu ứng bay vào nhau dùng ảnh chụp frame (CombineBurst), không giữ record sống trong lúc animation.
## Luật: 3 con cùng `stats.name` + cùng `stats.tier` -> con đầu (id nhỏ nhất) được +1 tier; 2 con còn lại biến mất. Tier tối đa = 4 (kim cương).

signal combined(survivor: UnitRec, consumed: Array[UnitRec])

## Âm khi gộp 3 unit xong.
@export var combine_sound: AudioStream = AudioCues.COMBINE

## Gom các lần spawn liên tiếp trong khoảng này thành một đợt.
const BUFFER_TIME := 0.12
const MAX_TIER := 4
## Thời gian chờ giữa hai đợt gộp liên tiếp trong một chuỗi (~ thời lượng CombineBurst).
## Chỉnh cho khớp: ngắn quá -> hai hiệu ứng dính vào nhau, dài quá -> chuỗi bị ngắt quãng.
const CHAIN_DELAY := 0.55

var spawner: UnitSpawner
var field: UnitField
var item_shop_ui: ItemShopUI

var _timer: Timer
var _running := false
var _pending := false


## Gắn spawner và trường unit để bắt đầu theo dõi gộp.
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
	# Thả một con đang kéo xuống có thể tạo thành bộ 3 (lúc spawn con thứ 3 nó đang nằm ngoài lưới nên chưa gộp được) -> nghe cả thay đổi lưới, vẫn gộp theo lô.
	if spawner != null:
		for area: PlayArea in [spawner.bench, spawner.game_area]:
			if area != null and area.grid != null \
				and not area.grid.unit_grid_changed.is_connected(queue_update):
				area.grid.unit_grid_changed.connect(queue_update)


## Unit mới sinh ra: xếp lịch gộp theo lô.
func _on_unit_spawned(_rec: UnitRec) -> void:
	queue_update()


## Gọi khi vừa spawn / vừa đổi trạng thái; timer gộp các lần liên tiếp.
func queue_update() -> void:
	if _timer != null and is_inside_tree():
		_timer.start()


## Khi bench đầy: mua thêm một unit có thể gộp ngay với 2 con cùng tên/tier đang có (như TFT). Không cần ô trống cho unit mới.
func can_purchase_combine(stats: UnitStats) -> bool:
	return _purchase_pair(stats).size() == 2


## Gộp unit vừa mua (chỉ có stats, chưa lên lưới) với 2 record đang có. Trả về record sống sau khi lên tier, null nếu không đủ bộ.
func purchase_combine(stats: UnitStats) -> UnitRec:
	var pair := _purchase_pair(stats)
	if pair.size() < 2:
		return null
	var survivor := pair[0]
	var victim := pair[1]
	# Record tạm cho bản vừa mua để dùng chung hiệu ứng/signal như gộp thường.
	# Nó không nằm trong lưới nên despawn chỉ dọn record, không mất ô thật.
	var incoming := UnitRec.new(stats)
	incoming.pos = victim.pos
	if not _combine(survivor, victim, incoming):
		return null
	# Có thể còn 2 con cùng tên ở tier mới -> để _run nối tiếp chuỗi gộp.
	queue_update()
	return survivor


## 2 record cùng tên + tier, sắp theo id để kết quả ổn định.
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


## Hết cửa sổ gom lô: chạy gộp nếu chưa có đợt nào đang chạy.
func _on_buffer_timeout() -> void:
	if _running:
		_pending = true
		return
	_run()


## Chuỗi gộp: mỗi đợt gộp một cặp tier thấp nhất đang có bộ 3; còn chuỗi thì chờ CHAIN_DELAY rồi chạy tiếp đợt sau.
func _run() -> void:
	if spawner == null:
		return
	if _running:
		_pending = true
		return
	_running = true
	while true:
		# Mỗi đợt chỉ gộp một cặp (tier thấp nhất đang có bộ 3). Cặp trên tự động chạy ở đợt sau -> hiệu ứng nối tiếp: bạc xong rồi mới tới vàng, rồi kim cương.
		var merged := false
		for tier in [1, 2, 3]:
			for combo: Array in _find_triplets(tier):
				if _combine(combo[0] as UnitRec, combo[1] as UnitRec, combo[2] as UnitRec):
					merged = true
			if merged:
				break
		if not merged:
			break
		# Chỉ chờ khi thật sự còn gộp tiếp (chuỗi) — không thì xong ngay, không trễ thêm.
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


## Còn bộ ba nào có thể gộp không.
func _has_any_triplet() -> bool:
	for tier in [1, 2, 3]:
		if not _find_triplets(tier).is_empty():
			return true
	return false


## Trả về các bộ 3 record cùng tên + tier. Mỗi record chỉ nằm trong một bộ.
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


## Gộp một bộ. Trả về true nếu thực sự có thay đổi.
func _combine(survivor: UnitRec, victim_a: UnitRec, victim_b: UnitRec) -> bool:
	if survivor == null or victim_a == null or victim_b == null:
		return false
	if survivor.stats == null or survivor.stats.tier >= MAX_TIER:
		return false
	if spawner == null:
		return false

	var consumed: Array[UnitRec] = [victim_a, victim_b]

	# Tháo toàn bộ trang bị của tất cả unit tham gia ghép về túi đồ để không bị mất
	var shop_ui := _resolve_item_shop()
	if shop_ui != null:
		shop_ui.on_unit_combined(survivor, consumed)
	else:
		# Fallback khi không có ItemShopUI trong test độc lập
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
		# Thu hồi ngay: ô lưới trống tức thì, không để 2 con "chiếm chỗ" trong lúc animation. Hiệu ứng dùng bản sao frame ở CombineBurst.
		spawner.despawn(rec)

	survivor.stats.tier = mini(survivor.stats.tier + 1, MAX_TIER)
	# HP/mana tối đa đổi theo tier -> nạp lại để thanh bar ở bench đúng tier mới.
	survivor.reset_battle_stats()
	if field != null and is_instance_valid(field):
		field.mark_dirty()
		_play_effect(from_positions, field.to_local(survivor.pos + UnitField.SPRITE_OFFSET),
			snapshots, survivor.stats.tier)
	SFXPlayer.play(combine_sound)
	combined.emit(survivor, consumed)
	return true


## Tìm ItemShopUI trong scene để trả trang bị về túi khi gộp.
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


## Phát hiệu ứng bay vào nhau của các con bị gộp về con sống sót.
func _play_effect(from_positions: Array[Vector2], target: Vector2,
		snapshots: Array[Dictionary], new_tier: int) -> void:
	if from_positions.is_empty() or field == null or not is_instance_valid(field):
		return
	var fx := CombineBurst.new()
	fx.name = "CombineBurst"
	field.add_child(fx)
	fx.begin(from_positions, target, snapshots, new_tier)
