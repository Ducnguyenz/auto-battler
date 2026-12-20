extends ColorRect
## 1 node duy nhất quản lý thời tiết. Chọn preset -> script tự gắn
## đúng shader (rain / sunny / night), mỗi lúc chỉ 1 shader active, không đè nhau.
## Chọn trong Inspector (weather) hoặc gọi code:
##   $WeatherOverlay.set_weather("blood_moon", 3.0)
##   $WeatherOverlay.set_weather("clear")  # ẩn hẳn node

const RAIN_SHADER: Shader = preload("res://shader/rain_baked.gdshader")
const SUNNY_SHADER: Shader = preload("res://shader/sunny_baked.gdshader")
const NIGHT_SHADER: Shader = preload("res://shader/night_baked.gdshader")

const RAIN_NAMES := ["drizzle", "light_rain", "heavy_rain", "storm"]
const SUNNY_NAMES := ["sunny", "partly_cloudy", "golden_hour", "morning", "cloudy"]
const NIGHT_NAMES := ["night", "full_moon", "cloudy_night", "misty_night", "dark_night", "blood_moon"]

# ============================== RAIN ==============================
const RAIN_CLEAR := {
	"rain_amount": 0.0, "ripple_amount": 0.0, "puddle_amount": 0.0,
	"mist_amount": 0.0, "wetness": 0.0, "contrast_boost": 0.0,
	"lightning_strength": 0.0,
	"darkness": 0.0, "desaturate": 0.0, "vignette": 0.0, "wind": 0.0,
	"tint": Color(1, 1, 1),
}

const RAIN_DATA := {
	"drizzle": {
		"rain_amount": 0.18, "ripple_amount": 0.3, "mist_amount": 0.1, "wetness": 0.3,
		"darkness": 0.08, "desaturate": 0.1, "tint": Color(0.92, 0.95, 1.0),
		"wind": 0.05, "vignette": 0.15,
	},
	"light_rain": {
		"rain_amount": 0.35, "ripple_amount": 0.5, "puddle_amount": 0.15,
		"mist_amount": 0.15, "wetness": 0.5, "contrast_boost": 0.1,
		"darkness": 0.12, "desaturate": 0.15, "tint": Color(0.88, 0.93, 1.0),
		"wind": 0.12, "vignette": 0.2,
	},
	"heavy_rain": {
		"rain_amount": 0.8, "ripple_amount": 0.8, "puddle_amount": 0.4,
		"mist_amount": 0.35, "wetness": 0.8, "contrast_boost": 0.2,
		"darkness": 0.3, "desaturate": 0.3, "tint": Color(0.78, 0.86, 1.0),
		"wind": 0.3, "vignette": 0.4,
	},
	"storm": {
		"rain_amount": 1.0, "ripple_amount": 1.0, "puddle_amount": 0.6,
		"mist_amount": 0.5, "wetness": 1.0, "contrast_boost": 0.25,
		"lightning_strength": 1.0,
		"darkness": 0.45, "desaturate": 0.4, "tint": Color(0.7, 0.78, 1.0),
		"wind": 0.6, "vignette": 0.55,
	},
}

# ============================== SUNNY ==============================
const SUNNY_CLEAR := {
	"cloud_shadow_amount": 0.0, "cloud_visible": 0.0, "cloud_coverage": 0.5,
	"cloud_speed": 0.6, "cloud_height": 40.0,
	"cloud_shadow_color": Color(0.58, 0.68, 0.88),
	"sun_rays": 0.0, "sun_glow": 0.0, "bloom": 0.0, "ray_reach": 0.9,
	"sun_pos": Vector2(-0.15, -0.2), "sun_color": Color(1.0, 0.93, 0.72),
	"dust_amount": 0.0, "glint_amount": 0.0,
	"saturation_boost": 0.0, "contrast_boost": 0.0, "vignette": 0.0,
	"light_tint": Color(1, 1, 1), "wind": 0.15,
}

const SUNNY_DATA := {
	"sunny": {
		"cloud_shadow_amount": 0.6, "cloud_coverage": 0.38, "cloud_visible": 0.15,
		"cloud_speed": 0.6, "cloud_height": 40.0,
		"sun_rays": 0.65, "sun_glow": 0.6, "bloom": 0.25,
		"dust_amount": 0.6, "glint_amount": 0.5,
		"saturation_boost": 0.6, "contrast_boost": 0.4, "vignette": 0.15,
		"light_tint": Color(1.05, 1.0, 0.9), "sun_color": Color(1.0, 0.93, 0.72),
		"wind": 0.15,
	},
	"partly_cloudy": {
		"cloud_shadow_amount": 0.65, "cloud_coverage": 0.55, "cloud_visible": 0.3,
		"cloud_speed": 0.9, "cloud_height": 50.0,
		"sun_rays": 0.45, "sun_glow": 0.4, "bloom": 0.15,
		"dust_amount": 0.4, "glint_amount": 0.3,
		"saturation_boost": 0.4, "contrast_boost": 0.3, "vignette": 0.15,
		"light_tint": Color(1.02, 1.0, 0.95), "wind": 0.25,
	},
	"golden_hour": {
		"cloud_shadow_amount": 0.45, "cloud_coverage": 0.3, "cloud_visible": 0.2,
		"cloud_speed": 0.5, "cloud_height": 80.0,
		"cloud_shadow_color": Color(0.55, 0.5, 0.75),
		"sun_rays": 0.9, "sun_glow": 0.9, "bloom": 0.35, "ray_reach": 1.3,
		"sun_pos": Vector2(1.15, 0.05), "sun_color": Color(1.0, 0.68, 0.38),
		"dust_amount": 0.8, "glint_amount": 0.35,
		"saturation_boost": 0.5, "contrast_boost": 0.3, "vignette": 0.4,
		"light_tint": Color(1.12, 0.95, 0.78), "wind": 0.1,
	},
	"morning": {
		"cloud_shadow_amount": 0.4, "cloud_coverage": 0.3, "cloud_visible": 0.1,
		"cloud_speed": 0.4, "cloud_height": 60.0,
		"cloud_shadow_color": Color(0.7, 0.75, 0.95),
		"sun_rays": 0.8, "sun_glow": 0.7, "bloom": 0.2, "ray_reach": 1.2,
		"sun_pos": Vector2(0.0, -0.25), "sun_color": Color(1.0, 0.85, 0.7),
		"dust_amount": 0.5, "glint_amount": 0.4,
		"saturation_boost": 0.3, "contrast_boost": 0.2, "vignette": 0.2,
		"light_tint": Color(1.0, 0.98, 1.0), "wind": 0.1,
	},
	"cloudy": {
		"cloud_shadow_amount": 0.5, "cloud_coverage": 0.8, "cloud_visible": 0.45,
		"cloud_speed": 0.7, "cloud_height": 30.0,
		"cloud_shadow_color": Color(0.7, 0.76, 0.88),
		"sun_rays": 0.15, "sun_glow": 0.15,
		"saturation_boost": 0.1, "vignette": 0.2,
		"light_tint": Color(0.96, 0.98, 1.0), "wind": 0.2,
	},
}

# ============================== NIGHT ==============================
const NIGHT_CLEAR := {
	"night_amount": 0.0, "ambient": 0.28, "night_tint": Color(0.5, 0.6, 1.0),
	"night_desat": 0.35, "vignette": 0.0, "wind": 0.1,
	"moon_pos": Vector2(1.15, -0.2), "moon_color": Color(0.72, 0.82, 1.0),
	"moonlight": 0.0, "moon_rays": 0.0, "moon_glow": 0.0, "moon_pulse": 0.0,
	"ray_reach": 0.9,
	"cloud_shadow_amount": 0.0, "cloud_coverage": 0.5, "cloud_speed": 0.5,
	"cloud_height": 45.0, "cloud_visible": 0.0,
	"mist_amount": 0.0, "lamp_light": 0.0,
	"firefly_amount": 0.0, "ember_amount": 0.0, "glint_amount": 0.0,
}

const NIGHT_DATA := {
	# đêm thường: trăng xanh bạc, ít mây, vài đom đóm
	"night": {
		"night_amount": 1.0, "ambient": 0.26, "night_tint": Color(0.45, 0.55, 0.95),
		"night_desat": 0.3, "vignette": 0.45, "wind": 0.1,
		"moon_pos": Vector2(1.15, -0.2), "moon_color": Color(0.72, 0.82, 1.0),
		"moonlight": 0.55, "moon_rays": 0.35, "moon_glow": 0.5,
		"cloud_shadow_amount": 0.4, "cloud_coverage": 0.4, "cloud_speed": 0.5,
		"cloud_height": 45.0, "cloud_visible": 0.2,
		"mist_amount": 0.12, "lamp_light": 0.9,
		"firefly_amount": 0.3, "glint_amount": 0.35,
	},
	# trăng tròn: sáng rõ, trời quang, nhiều đom đóm
	"full_moon": {
		"night_amount": 1.0, "ambient": 0.32, "night_tint": Color(0.5, 0.62, 1.0),
		"night_desat": 0.25, "vignette": 0.35, "wind": 0.08,
		"moon_pos": Vector2(1.1, 0.0), "moon_color": Color(0.78, 0.86, 1.0),
		"moonlight": 0.75, "moon_rays": 0.55, "moon_glow": 0.8,
		"cloud_shadow_amount": 0.35, "cloud_coverage": 0.22, "cloud_speed": 0.4,
		"cloud_height": 40.0, "cloud_visible": 0.1,
		"mist_amount": 0.1, "lamp_light": 0.8,
		"firefly_amount": 0.5, "glint_amount": 0.6,
	},
	# đêm nhiều mây: mây che trăng, tối loang lổ, mây có viền bạc
	"cloudy_night": {
		"night_amount": 1.0, "ambient": 0.22, "night_tint": Color(0.42, 0.5, 0.85),
		"night_desat": 0.35, "vignette": 0.5, "wind": 0.25,
		"moon_pos": Vector2(1.15, -0.15), "moon_color": Color(0.7, 0.8, 1.0),
		"moonlight": 0.4, "moon_rays": 0.15, "moon_glow": 0.25,
		"cloud_shadow_amount": 0.6, "cloud_coverage": 0.7, "cloud_speed": 0.7,
		"cloud_height": 50.0, "cloud_visible": 0.5,
		"mist_amount": 0.2, "lamp_light": 1.0,
		"firefly_amount": 0.1, "glint_amount": 0.1,
	},
	# đêm sương mù: sương thấp dày, trăng mờ
	"misty_night": {
		"night_amount": 1.0, "ambient": 0.24, "night_tint": Color(0.45, 0.58, 0.9),
		"night_desat": 0.4, "vignette": 0.5, "wind": 0.1,
		"moon_pos": Vector2(-0.15, -0.1), "moon_color": Color(0.72, 0.84, 1.0),
		"moonlight": 0.42, "moon_rays": 0.45, "moon_glow": 0.6,
		"cloud_shadow_amount": 0.3, "cloud_coverage": 0.4, "cloud_speed": 0.4,
		"cloud_height": 45.0, "cloud_visible": 0.15,
		"mist_amount": 0.6, "lamp_light": 1.0,
		"firefly_amount": 0.25, "glint_amount": 0.15,
	},
	# đêm không trăng: tối đen, chỉ đuốc và đom đóm phát sáng
	"dark_night": {
		"night_amount": 1.0, "ambient": 0.14, "night_tint": Color(0.4, 0.5, 0.9),
		"night_desat": 0.45, "vignette": 0.6, "wind": 0.1,
		"moon_pos": Vector2(1.15, -0.2), "moon_color": Color(0.6, 0.72, 1.0),
		"moonlight": 0.12, "moon_rays": 0.0, "moon_glow": 0.1,
		"cloud_shadow_amount": 0.2, "cloud_coverage": 0.5, "cloud_speed": 0.4,
		"cloud_height": 45.0, "cloud_visible": 0.1,
		"mist_amount": 0.25, "lamp_light": 1.0,
		"firefly_amount": 0.7, "glint_amount": 0.2,
	},
	# trăng máu: đỏ thẫm, ánh trăng chập chờn, đốm lửa bay, không đom đóm
	"blood_moon": {
		"night_amount": 1.0, "ambient": 0.26, "night_tint": Color(0.7, 0.28, 0.32),
		"night_desat": 0.45, "vignette": 0.6, "wind": 0.15,
		"moon_pos": Vector2(0.5, -0.35), "moon_color": Color(1.0, 0.22, 0.12),
		"moonlight": 0.6, "moon_rays": 0.5, "moon_glow": 0.8, "moon_pulse": 1.0,
		"cloud_shadow_amount": 0.5, "cloud_coverage": 0.35, "cloud_speed": 0.5,
		"cloud_height": 55.0, "cloud_visible": 0.3,
		"mist_amount": 0.3, "lamp_light": 1.0,
		"firefly_amount": 0.0, "ember_amount": 0.7, "glint_amount": 0.0,
	},
}

var _mat_rain: ShaderMaterial
var _mat_sunny: ShaderMaterial
var _mat_night: ShaderMaterial
var _tween: Tween
var _is_ready := false

## Thời tiết hiện tại — chọn trong Inspector (dropdown).
@export_enum("clear", "sunny", "partly_cloudy", "golden_hour", "morning", "cloudy",
	"drizzle", "light_rain", "heavy_rain", "storm",
	"night", "full_moon", "cloudy_night", "misty_night", "dark_night", "blood_moon")
var weather: String = "sunny":
	set(value):
		weather = value
		if _is_ready:
			set_weather(weather, 1.5)

## Tạo sẵn ba material mưa/nắng/đêm và áp preset mặc định.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_mat_rain = _make_material(RAIN_SHADER, RAIN_CLEAR)
	_mat_sunny = _make_material(SUNNY_SHADER, SUNNY_CLEAR)
	_mat_night = _make_material(NIGHT_SHADER, NIGHT_CLEAR)

	_is_ready = true
	set_weather(weather, 0.1)

## Tạo một ShaderMaterial từ shader và các tham số huỷ mặc định.
func _make_material(shader: Shader, clear_dict: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	for key in clear_dict:
		m.set_shader_parameter(key, clear_dict[key])
	return m

## Đổi thời tiết. "clear" = ẩn hẳn node (không tốn draw call).
func set_weather(preset: String, duration: float = 2.0) -> void:
	if not _is_ready:
		weather = preset
		return

	if _tween:
		_tween.kill()

	var known := preset in RAIN_NAMES or preset in SUNNY_NAMES or preset in NIGHT_NAMES
	if preset == "clear" or not known:
		if preset != "clear":
			push_warning("Weather preset không tồn tại: %s" % preset)
		visible = false
		return

	var mat: ShaderMaterial
	var clear_dict: Dictionary
	var target: Dictionary

	if preset in RAIN_NAMES:
		mat = _mat_rain
		clear_dict = RAIN_CLEAR
		target = RAIN_CLEAR.duplicate()
		target.merge(RAIN_DATA[preset], true)
	elif preset in SUNNY_NAMES:
		mat = _mat_sunny
		clear_dict = SUNNY_CLEAR
		target = SUNNY_CLEAR.duplicate()
		target.merge(SUNNY_DATA[preset], true)
	else:
		mat = _mat_night
		clear_dict = NIGHT_CLEAR
		target = NIGHT_CLEAR.duplicate()
		target.merge(NIGHT_DATA[preset], true)

	# Chỉ reset về trạng thái CLEAR khi đổi từ loại shader khác sang hoặc mới bật từ trạng thái ẩn
	if material != mat or not visible:
		for key in clear_dict:
			mat.set_shader_parameter(key, clear_dict[key])

	material = mat
	visible = true

	_tween = create_tween().set_parallel(true)
	for key in target:
		var from = mat.get_shader_parameter(key)
		if from == null:
			from = clear_dict[key]
		_tween.tween_method(
			func(v): mat.set_shader_parameter(key, v), from, target[key], duration)
