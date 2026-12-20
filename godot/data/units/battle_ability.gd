class_name BattleAbility
extends Resource
## Dữ liệu một kỹ năng chủ động — không phải node, không spawn scene.
## BattleSim đọc resource này lúc mana đầy và thi triển hoàn toàn bằng dữ liệu
## (đạn/vết chém MultiMesh), đổi hình chỉ cần sửa .tres, không sửa BattleSim.
## Kỹ năng của một unit nằm ở `UnitStats.ability`. Để trống = unit không có kỹ năng.

enum Style { PIERCING_ARROW, ORB_VOLLEY, CLEAVE, AREA_BURST, SPREAD_SHOT }

## Tên kỹ năng hiển thị trong tooltip.
@export var name := ""
## Kiểu kỹ năng quyết định cách thi triển trong BattleSim.
@export var style: Style = Style.PIERCING_ARROW
## Animation lúc dùng kỹ năng (alias của UnitSkin: "shoot" / "cast" / "attack").
@export var cast_anim := "cast"
## Âm lúc bắt đầu dùng kỹ năng.
@export var sound: AudioStream
## Mana cần để dùng. 0 = phải đầy thanh mana mới dùng được.
@export var mana_cost := 0

@export_category("Damage & Shield")
## Mô tả tuỳ chọn của kỹ năng (hiển thị ở tooltip).
@export_multiline var description := ""
## Sát thương = attack_damage của người dùng × damage_ratio + ability_power.
## Nếu damage_per_tier có phần tử thì dùng số đó thay cho attack_damage × ratio.
@export var damage_ratio := 1.5
## Sát thương cố định theo cấp sao (phần tử 0 = sao 1). Để trống = dùng damage_ratio.
@export var damage_per_tier: Array[int] = []
## Lượng giáp bản thân nhận được khi dùng kỹ năng (cộng thêm 100% AP).
@export var self_shield := 0.0
## Lá chắn cố định theo cấp sao. Để trống = dùng self_shield.
@export var shield_per_tier: Array[int] = []

@export_category("Visual")
## Ảnh của đạn / vết chém. Để trống = không vẽ (vẫn gây sát thương).
@export var texture: Texture2D
## Hướng góc của texture so với hướng bay (độ). 19.png / 1.png vẽ chéo lên phải
## nên = -45; bi tròn nên = 0.
@export_range(-180.0, 180.0) var texture_angle := -45.0
## Điểm quay của ảnh (pixel, tính từ tâm texture): 1.png có cán kiếm ở góc trái
## dưới nên = (-5.5, 4.5) để kiếm quay quanh cán tay, không quay quanh thân.
@export var texture_pivot := Vector2.ZERO
## Tự xoay đạn theo hướng bay.
@export var rotate := true
## Tốc độ tự xoay đạn quanh tâm (radian/giây).
@export var spin_speed := 0.0
## 1.0 = một pixel texture bằng hai pixel màn hình (cùng tỉ lệ với unit).
@export_range(0.25, 4.0) var scale := 1.0

@export_category("Projectile")
## Tốc độ bay (ô/giây).
@export_range(1.0, 60.0) var speed := 14.0
## Tầm bắn / độ xa của đạn (số ô).
@export_range(1, 16) var range_tiles := 8

@export_category("Piercing arrow")
## Số địch tối đa một viên đạn xuyên qua được. 0 = không giới hạn.
@export var max_targets := 0
## Bán kính chạm (pixel) khi đạn bay qua một unit.
@export var hit_radius := 13.0

@export_category("Orb volley")
## Số cầu triệu hồi (mỗi cầu là một viên đạn).
@export_range(1, 12) var orb_count := 3
## Khoảng cách giữa hai lần phóng cầu (giây).
@export var orb_interval := 0.12
## Giữ cầu quanh người bắn bao lâu trước khi bắn ra (giây).
@export var orbit_time := 0.35
## Bán kính vòng tròn triệu hồi cầu (pixel).
@export var orbit_radius := 22.0

@export_category("Cleave")
## Số ô chém về phía trước (thẳng hàng).
@export_range(1, 8) var cleave_tiles := 3
## Góc quét của vết chém (độ).
@export_range(20.0, 360.0) var cleave_sweep := 150.0
## Thời gian hiện vết chém (giây).
@export var fx_duration := 0.3
## Số ô đẩy lùi mỗi địch trúng đòn (0 = không đẩy).
@export_range(0, 4) var knockback_tiles := 1
## Thời gian trượt khi bị đẩy (giây/ô).
@export var knockback_seconds := 0.18

@export_category("Area burst")
## Bán kính vùng nổ (số ô).
@export_range(0.5, 5.0, 0.5) var burst_radius_tiles := 1.5
## Số ô đẩy lùi kẻ địch xung quanh tâm nổ (0 = không đẩy).
@export_range(0, 4) var burst_knockback := 0
## true = nổ tại vị trí mục tiêu; false = nổ quanh người dùng kỹ năng.
@export var burst_on_target := false
## Số lượng hạt hiệu ứng toả ra thành vòng tròn (0 = chỉ hiện tâm).
@export_range(0, 8) var burst_ring_count := 0
## Tốc độ toả ra của hạt (pixel/giây).
@export var burst_ring_speed := 100.0

@export_category("Spread shot")
## Số lượng viên đạn bắn ra theo hình nón.
@export_range(2, 9) var projectile_count := 3
## Tổng góc toả của hình nón (độ).
@export_range(10.0, 180.0) var spread_angle := 35.0


## Tên kiểu để ghi log/test ("PIERCING_ARROW", ...).
func style_name() -> String:
	return Style.keys()[style]


## Độ dài animation dùng kỹ năng (giây) theo sheet 16x24, fps mặc định.
func cast_seconds() -> float:
	var anim := UnitSkin.resolve_anim(cast_anim)
	if not UnitSkin.ANIMS.has(anim):
		return 0.4
	return float(UnitSkin.ANIMS[anim][1]) / UnitSkin.DEFAULT_FPS


## Sát thương của một lần trúng đòn (trước khi làm tròn), đã cộng ability_power.
func damage_for(stats: UnitStats, base_attack: float) -> float:
	if stats == null:
		return 0.0
	return damage_for_power(stats, base_attack, float(stats.ability_power))


## Như damage_for nhưng dùng ability_power đã qua modifier (item AP, trait…).
func damage_for_power(stats: UnitStats, base_attack: float,
		power: float) -> float:
	if stats == null:
		return 0.0
	var base := base_attack * damage_ratio
	if not damage_per_tier.is_empty():
		var idx := clampi(stats.tier - 1, 0, damage_per_tier.size() - 1)
		base = float(damage_per_tier[idx])
	return maxf(0.0, base + power)


## Lượng giáp tự thân nhận được, đã cộng ability_power (scaling 100% AP).
func shield_for_power(stats: UnitStats, power: float) -> float:
	if stats == null or self_shield <= 0.0:
		return 0.0
	var base := self_shield
	if not shield_per_tier.is_empty():
		var idx := clampi(stats.tier - 1, 0, shield_per_tier.size() - 1)
		base = float(shield_per_tier[idx])
	return maxf(0.0, base + power)
