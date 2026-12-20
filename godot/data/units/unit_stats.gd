
class_name UnitStats
extends Resource
## Dữ liệu tĩnh của một unit: chỉ số, hệ, đường dẫn sheet.
## HP/mana thay đổi theo frame nằm trong BattleUnitData (trận không sửa resource gốc),
## nên dữ liệu ở đây chỉ là thông số cấu hình.
enum Rarity {COMMON, UNCOMMON, RARE, LEGENDARY}
## Phe của unit; trước trận chỉ có ý nghĩa với dữ liệu, trận đấu dùng để phân biệt đội hình và chọn mục tiêu.
enum Team {PLAYER, ENEMY}
## Kiểu hình của viên đạn. AUTO = đoán theo animation đánh:
##   bow / shoot / arrow          -> ARROW (mũi tên)
##   cast / staff / wand / spell  -> ORB   (cầu phép)
## Đặt tay ARROW/ORB khi muốn khác animation, hoặc gán `projectile_texture`.
enum ProjectileStyle {AUTO, ARROW, ORB}

const RARITY_COLORS := {
	Rarity.COMMON: Color("124a2e"),
	Rarity.UNCOMMON: Color("1c527c"),
	Rarity.RARE: Color("ab0979"),
	Rarity.LEGENDARY: Color("ea940b"),
}

## Tầm đánh tối đa (số ô). Trận đấu tính khoảng cách bằng ô, nên attack_range chính là bán kính theo ô.
const MAX_ATTACK_RANGE := 5
## Mana nhận mỗi đòn đánh trúng (cộng qua BattleUnitData.add_mana() khi animation đánh kết thúc).
const MANA_PER_ATTACK := 10

## Tên hiển thị của unit.
@export var name: String

@export_category("Data")
## Độ hiếm của unit (quyết định tỉ lệ xuất hiện trong shop).
@export var rarity: Rarity
## Phe của unit. Trước trận chỉ có ý nghĩa với dữ liệu.
@export var team: Team = Team.PLAYER
## Giá mua trong shop (vàng).
@export var gold_cost := 1
## Hệ của unit — hiện tối đa 2 dòng ở góc trái thẻ (ví dụ ["Human", "Fighter"]).
## Để trống -> hiện placeholder "Human" / "Elf" để giữ chỗ.
## Riêng Kỵ Sĩ/Cung Thủ được Trait.ensure_default_traits() gán mặc định lúc chạy:
## Kỵ Sĩ = Human/Fighter, Cung Thủ = Human/Ranger.
@export var traits: Array[String] = []

## Cấp sao hiện tại của unit (1..4).
@export_range(1, 4) var tier := 1 : set = _set_tier

## Số bản sao của loại này trong bể tướng của shop (xem data/shop/shop_pool.gd).
## Mua một con = bể mất một bản; bán con đó đi = trả lại một bản.
## Công thức ghép sao: 3^(tier-1) bản cùng loại (sao 2 = 3, sao 3 = 9, sao 4 = 27).
## Đặt 30 để đủ một unit sao 4 + 3 bản lẻ. Muốn N unit sao 4: pool_count >= 27 × N.
## ShopPool.generate() sẽ cảnh báo nếu pool_count < 27.
@export_range(1, 81) var pool_count := 30

@export_category("Visuals")
## Đường dẫn ảnh sprite sheet của unit (vd "res://assets/kight/knight.png").
## SpriteAnimator dùng ANIMS để cắt frame theo hàng, không cần tọa độ atlas.
@export_file("*.png") var skin_path := ""

@export_category("Battle")
## Máu tối đa theo cấp sao: phần tử 0 = sao 1, 1 = sao 2… Thiếu sao thì dùng phần tử cuối.
@export var max_health: Array[int] = [100, 120, 145, 175]
## Mana tối đa trong trận.
@export var max_mana := 100
## Mana có sẵn lúc trận bắt đầu.
@export var starting_mana := 0
## Sát thương mỗi đòn theo cấp sao (phần tử 0 = sao 1).
@export var attack_damage: Array[int] = [10, 15, 20, 26]
## Sức mạnh phép thuật (tham số sát thương kỹ năng).
@export var ability_power := 0
## Số đòn đánh mỗi giây. Thời gian giữa hai đòn = 1 / attack_speed.
@export var attack_speed := 1.0
## Giáp vật lý giảm sát thương nhận vào.
@export var armor := 0
## Kháng phép giảm sát thương phép nhận vào.
@export var magic_resist := 0
## Tầm đánh (số ô). 1 = cận chiến, > 1 = đánh xa.
@export_range(1, MAX_ATTACK_RANGE) var attack_range := 1
## Kỹ năng chủ động. Để trống = unit không có kỹ năng.
## Mana đầy -> BattleSim cho unit vào State.CAST và chạy hiệu ứng trong resource.
@export var ability: BattleAbility

@export_category("Ranged")
## Tên animation đánh: alias của UnitSkin ("attack" kiếm, "shoot" cung, "cast" phép).
## BattleSim dùng tên này để lấy số frame + thời điểm trúng đòn.
@export var attack_anim := "attack"
## Kiểu đạn mặc định. AUTO = đoán theo `attack_anim` (xem ProjectileStyle).
@export var projectile_style: ProjectileStyle = ProjectileStyle.AUTO
## Ảnh viên đạn riêng. Để trống = dùng PROJECTILE_TEXTURES[projectile_style].
## Gán ảnh khác (giáo băng, dao găm, cầu băng…) là đổi được ngay, không sửa code.
@export var projectile_texture: Texture2D
## Hướng góc của `projectile_texture` (độ) so với hướng bay. Chỉ dùng khi có
## texture riêng: ảnh chỉ sang phải = 0, chéo lên phải = -45 (như 28.png).
@export_range(-180.0, 180.0) var projectile_texture_angle := -45.0
## Xoay `projectile_texture` theo hướng bay (mũi tên = true, quả cầu = false).
@export var projectile_rotate := true
## Tốc độ viên đạn (ô/giây). 12 ô/giây với ô 32px = 384 px/giây.
@export_range(1.0, 60.0) var projectile_speed := 12.0
## Phóng to thêm cho viên đạn (1.0 = cùng tỉ lệ pixel với unit).
@export_range(0.25, 4.0) var projectile_scale := 1.0
## Âm mỗi đòn đánh. Để trống: cận chiến dùng AudioCues.SLASH, đánh xa im lặng.
@export var attack_sound: AudioStream

## Ảnh mặc định cho từng kiểu đạn. Đổi ở đây là đổi toàn bộ unit cùng kiểu.
const PROJECTILE_TEXTURES := {
	ProjectileStyle.ARROW: preload(
		"res://assets/Pixel Swords Assets 16x16/Pixel Swords Assets 16x16/Assets/28.png"),
	ProjectileStyle.ORB: preload(
		"res://assets/rpg_8x8/rpg_8x8/individual_8x8/orb_blue.png"),
}
## Hướng góc mặc định của ảnh (radian). 28.png vẽ chéo lên phải = -45 độ.
const PROJECTILE_ANGLES := {
	ProjectileStyle.ARROW: -PI / 4.0,
	ProjectileStyle.ORB: 0.0,
}


## Giá trị của một mảng theo cấp sao hiện tại (sao cao hơn số phần tử thì dùng phần tử cuối, không lỗi).
func _value_for_tier(values: Array[int]) -> int:
	if values.is_empty():
		return 0
	return values[clampi(tier - 1, 0, values.size() - 1)]


## Máu tối đa theo cấp sao hiện tại.
func get_max_health() -> int:
	return _value_for_tier(max_health)


## Sát thương đòn đánh theo cấp sao hiện tại.
func get_attack_damage() -> int:
	return _value_for_tier(attack_damage)


## Thời gian giữa hai đòn đánh (giây).
func get_time_between_attacks() -> float:
	return 1.0 / maxf(attack_speed, 0.01)


## Unit đánh cận chiến không.
func is_melee() -> bool:
	return attack_range <= 1


# ---------------------------------------------------------------------------
# Viên đạn — BattleSim tạo BattleProjectile, BattleField vẽ MultiMesh
# ---------------------------------------------------------------------------
## Kiểu đạn thực tế: AUTO -> đoán theo tên animation đánh.
func get_projectile_style() -> int:
	if projectile_style != ProjectileStyle.AUTO:
		return projectile_style
	return style_for_anim(attack_anim)


## Đoán kiểu đạn từ tên animation (alias hoặc tên thật trong UnitSkin.ANIMS).
static func style_for_anim(anim_name: String) -> int:
	var n := anim_name.to_lower()
	if n.contains("bow") or n.contains("arrow") or n.contains("shoot"):
		return ProjectileStyle.ARROW
	if n.contains("cast") or n.contains("staff") or n.contains("wand") \
			or n.contains("spell") or n.contains("magic"):
		return ProjectileStyle.ORB
	return ProjectileStyle.ARROW


## Ảnh viên đạn: texture riêng nếu có, không thì theo kiểu đạn.
func get_projectile_texture() -> Texture2D:
	if projectile_texture != null:
		return projectile_texture
	return PROJECTILE_TEXTURES.get(get_projectile_style(),
		PROJECTILE_TEXTURES[ProjectileStyle.ARROW])


## Hướng góc của ảnh (radian) để BattleProjectile.visual_rotation() tính xoay.
func get_projectile_angle() -> float:
	if projectile_texture != null:
		return deg_to_rad(projectile_texture_angle)
	return float(PROJECTILE_ANGLES.get(get_projectile_style(), 0.0))


## Có xoay ảnh theo hướng bay không (mũi tên có, quả cầu không).
func get_projectile_rotates() -> bool:
	if projectile_texture != null:
		return projectile_rotate
	return get_projectile_style() == ProjectileStyle.ARROW


## Tốc độ viên đạn theo ô/giây (đã chặn tối thiểu 0.1).
func get_projectile_speed_tiles() -> float:
	return maxf(projectile_speed, 0.1)


## Tên kiểu đạn để ghi log ("ARROW" / "ORB").
func get_projectile_style_name() -> String:
	return ProjectileStyle.keys()[get_projectile_style()]


## Số bản cùng loại cần để ghép lên cấp sao hiện tại: 3^(sao-1).
func get_combined_unit_count() -> int:
	return 3 ** (tier-1)


## Giá bán lại của unit theo cấp sao hiện tại.
func get_gold_value() -> int:
	return gold_cost * get_combined_unit_count()


## Đặt cấp sao và phát tín hiệu thay đổi.
func _set_tier(value: int) -> void:
	tier = value
	emit_changed()


## Chuỗi debug chính là tên unit.
func _to_string() -> String:
	return name
