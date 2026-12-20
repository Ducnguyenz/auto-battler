class_name CombineBurst
extends Node2D
## Hiệu ứng gộp unit: hai con bị gộp bay vào con sống sót, nhỏ dần + mờ dần rồi biến mất.
## Không animate thẳng UnitRec vì record bị thu hồi ngay khi gộp để nhả ô lưới;
## thay vào đó vẽ bản sao frame bằng Sprite2D trong ~0.32s. Node tự xoá khi xong.
## Thêm một lớp shader tăng bậc (tier_up_burst.gdshader): một ColorRect trong suốt, một draw call,
## bốn style theo cấp sao mới (đồng/bạc/vàng/kim cương), giữ lại lâu hơn ghost để thấy rõ hiệu ứng.
## Toạ độ truyền vào là toạ độ local của UnitField (cha của effect).

const FX_SHADER := preload("res://shader/tier_up_burst.gdshader")
const FLY_DURATION := 0.32
const DURATION := 0.55
const TARGET_SCALE := Vector2(1.4, 1.4)
const TARGET_ALPHA := 0.5
const FX_SIZE := Vector2(96, 112)

var _target := Vector2.ZERO
var _time := 0.0
var _items: Array[Dictionary] = []
var _fx: ColorRect
var _fx_mat: ShaderMaterial


## Bắt đầu hiệu ứng: các bản sao bay từ `from_positions` về `target`.
func begin(from_positions: Array[Vector2], target: Vector2,
		snapshots: Array[Dictionary], new_tier := 2) -> void:
	_target = target
	# z tuyệt đối: UnitField đang ở z thấp, effect phải nổi lên trên các unit khác.
	z_as_relative = false
	z_index = 60
	_spawn_tier_fx(target, new_tier)
	for i in from_positions.size():
		var snap: Dictionary = snapshots[i] if i < snapshots.size() else {}
		var sheet: Texture2D = snap.get("sheet") as Texture2D
		if sheet == null:
			continue
		var ghost := Sprite2D.new()
		ghost.texture = sheet
		ghost.region_enabled = true
		ghost.region_rect = Rect2(
			int(snap.get("col", 0)) * UnitSkin.FRAME_W,
			int(snap.get("row", 0)) * UnitSkin.FRAME_H,
			UnitSkin.FRAME_W, UnitSkin.FRAME_H)
		ghost.flip_h = bool(snap.get("flip", false))
		ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ghost.position = from_positions[i]
		ghost.scale = UnitField.SCALE
		ghost.z_as_relative = false
		ghost.z_index = 61
		add_child(ghost)
		_items.append({"node": ghost, "from": from_positions[i]})
	if _items.is_empty() and _fx == null:
		queue_free()
		return
	set_process(true)


## Tạo lớp hiệu ứng tăng bậc tại vị trí đích theo cấp sao mới.
func _spawn_tier_fx(target: Vector2, new_tier: int) -> void:
	_fx_mat = ShaderMaterial.new()
	_fx_mat.shader = FX_SHADER
	var tier_index := clampi(new_tier, 1, 4)
	_fx_mat.set_shader_parameter("tier", float(tier_index))
	_fx_mat.set_shader_parameter("accent", UnitField.TIER_BORDER_COLORS[tier_index - 1])
	_fx_mat.set_shader_parameter("resolution", FX_SIZE)
	_fx_mat.set_shader_parameter("pixel_size", 2.0)
	_fx_mat.set_shader_parameter("intensity", 1.0)
	_fx_mat.set_shader_parameter("progress", 0.0)

	_fx = ColorRect.new()
	_fx.name = "TierAura"
	_fx.size = FX_SIZE
	_fx.position = target - FX_SIZE * 0.5
	_fx.color = Color.WHITE
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.material = _fx_mat
	_fx.z_as_relative = false
	_fx.z_index = 62
	add_child(_fx)


## Cập nhật chuyển động bay và xoá node khi hiệu ứng xong.
func _process(delta: float) -> void:
	_time += delta
	var fly_t := clampf(_time / FLY_DURATION, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - fly_t, 3.0)
	for item: Dictionary in _items:
		var ghost := item["node"] as Sprite2D
		if not is_instance_valid(ghost):
			continue
		ghost.position = (item["from"] as Vector2).lerp(_target, eased)
		ghost.scale = UnitField.SCALE.lerp(TARGET_SCALE, eased)
		ghost.modulate.a = lerpf(1.0, TARGET_ALPHA, eased)

	var t := clampf(_time / DURATION, 0.0, 1.0)
	if _fx_mat != null:
		_fx_mat.set_shader_parameter("progress", t)
	if t >= 1.0:
		queue_free()
