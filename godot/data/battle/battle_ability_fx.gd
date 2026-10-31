class_name BattleAbilityFx
extends RefCounted
## Hieu ung hinh anh cua ky nang (ep9), KHONG phai node: BattleSim tick, BattleField
## ve bang MultiMesh giong BattleProjectile.
##
## Khoa hoc ep9 dung scene (bjorn_swing.tscn) co AnimationPlayer + Sprite2D. Ban
## data-only chi giu phan can thiet:
##   - pos        : goc quay cua hieu ung (pixel the gioi), vd can kiem.
##   - pivot      : diem quay trong anh (pixel, tinh tu tam texture).
##   - rotation   : goc quet tu from_rotation den to_rotation theo thoi gian.
##   - duration   : thoi gian hien; het thi BattleSim go khoi danh sach.
##   - texture    : anh vet chem (vd 1.png = thanh kiem).
## Nho vay doi hinh vet chem chi can doi .tres (BattleAbility.texture).

var id := 0
## Nguoi dung ky nang (co the null neu chi test hinh).
var source: BattleUnitData
var pos := Vector2.ZERO
## Van toc di chuyen cua hat hieu ung (pixel/giay), dung cho shockwave/vong no toa ra.
var velocity := Vector2.ZERO
var texture: Texture2D
var visual_scale := 1.0
var duration := 0.3
var elapsed := 0.0
## Goc bat dau / ket thuc cua vet quet (radian). Bang nhau = khong xoay.
var from_rotation := 0.0
var to_rotation := 0.0
## Diem quay cua anh (pixel tu tam). (0,0) = quay quanh tam anh.
var pivot := Vector2.ZERO


func setup(p_id: int, p_source: BattleUnitData, p_texture: Texture2D,
		p_pos: Vector2, p_from_rot: float, p_to_rot: float,
		p_scale: float, p_duration: float) -> void:
	id = p_id
	source = p_source
	texture = p_texture
	pos = p_pos
	from_rotation = p_from_rot
	to_rotation = p_to_rot
	visual_scale = p_scale
	duration = maxf(p_duration, 0.01)
	elapsed = 0.0


## 0..1 tien do hieu ung (1 = sap bi go).
func progress() -> float:
	return clampf(elapsed / duration, 0.0, 1.0)


## Goc hien tai: quet deu tu from_rotation toi to_rotation.
func rotation() -> float:
	return lerpf(from_rotation, to_rotation, progress())


## Do dam cua hinh: hien ro nua dau roi mo dan (1 -> 0).
func alpha() -> float:
	return 1.0 - smoothstep(0.55, 1.0, progress())


## Tick them delta. Tra ve true khi het thoi gian (go khoi danh sach).
func tick(delta: float) -> bool:
	elapsed += delta
	pos += velocity * delta
	return elapsed >= duration
