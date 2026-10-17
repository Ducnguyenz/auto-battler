shader_type canvas_item;
render_mode blend_mix;

// Sunny / Cloud overlay cho game 2D pixel art (Godot 4.x)
// Gắn vào ColorRect nằm TRONG WORLD (con của Arena), mouse_filter = Ignore.
// Hoa văn tính theo tọa độ WORLD (varying world_pos) nên dính vào arena:
// pan/zoom camera thì mây/nắng trôi theo đúng thế giới.
// Chỉ có đọc ảnh nền (screen_texture) là dùng SCREEN_UV.
// Lưu ý: sun_pos là vị trí mặt trời theo UV LOCAL của ColorRect (0..1 = vùng arena).

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;

// --- BAKE (xem weather_bake.gd) -------------------------------------------
// Hoa văn chậm (mây, sương, nhiễu) được tính ở độ phân giải thấp trong SubViewport,
// shader này chỉ đọc lại. use_bake = false -> tính trực tiếp như bản gốc (dự phòng).
uniform sampler2D bake_tex : filter_nearest, repeat_disable;
uniform vec2 bake_origin = vec2(0.0);
uniform bool use_bake = false;

vec4 baked(vec2 p) {
	ivec2 sz = textureSize(bake_tex, 0);
	ivec2 ip = clamp(ivec2(p - bake_origin), ivec2(0), sz - ivec2(1));
	return texture(bake_tex, (vec2(ip) + 0.5) / vec2(sz));
}

// Tọa độ world (px) của pixel đang vẽ — ổn định khi camera di chuyển.
varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

group_uniforms general;
// Kích thước "pixel" của hiệu ứng (pixel màn hình). Scene của bạn: 3-4.
uniform float pixel_size : hint_range(1.0, 12.0, 1.0) = 3.0;
// Gió: điều khiển hướng + tốc độ mây trôi, hạt bụi bay
uniform float wind : hint_range(-1.0, 1.0) = 0.15;
uniform float vignette : hint_range(0.0, 1.0) = 0.0;
// Màu sắc "tươi nắng"
uniform float saturation_boost : hint_range(0.0, 1.0) = 0.0;
uniform float contrast_boost : hint_range(0.0, 1.0) = 0.0;
// Màu ánh sáng ở chỗ có nắng
uniform vec4 light_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
group_uniforms;

group_uniforms sun;
// Vị trí mặt trời theo UV LOCAL của ColorRect (0..1 = vùng arena, ngoài khung = mặt trời ngoài vùng)
uniform vec2 sun_pos = vec2(-0.15, -0.2);
uniform vec4 sun_color : source_color = vec4(1.0, 0.93, 0.72, 1.0);
uniform float sun_rays : hint_range(0.0, 1.0) = 0.0;
// Tia nắng với tới bao xa
uniform float ray_reach : hint_range(0.3, 3.0) = 0.9;
uniform float sun_glow : hint_range(0.0, 1.0) = 0.0;
uniform float bloom : hint_range(0.0, 1.0) = 0.0;
group_uniforms;

group_uniforms clouds;
uniform float cloud_shadow_amount : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.5;
uniform float cloud_speed : hint_range(0.0, 3.0) = 0.6;
uniform float cloud_scale : hint_range(0.3, 3.0) = 1.0;
// Độ cao mây: bóng rơi lệch khỏi mây bao nhiêu (px low-res), lớn = bóng dài
uniform float cloud_height : hint_range(0.0, 150.0) = 40.0;
uniform vec4 cloud_shadow_color : source_color = vec4(0.58, 0.68, 0.88, 1.0);
// Mây trắng mỏng nhìn thấy được (0 = chỉ có bóng)
uniform float cloud_visible : hint_range(0.0, 1.0) = 0.0;
// true = viền dither kiểu pixel art, false = bậc thang mượt
uniform bool cloud_dither = true;
group_uniforms;

group_uniforms particles;
uniform float dust_amount : hint_range(0.0, 1.0) = 0.0;
uniform float glint_amount : hint_range(0.0, 1.0) = 0.0;
group_uniforms;

// ---------------------------------------------------------------- helpers
float hash11(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

// Ma trận Bayer 4x4 cho dither kiểu pixel art
float bayer4(vec2 p) {
	const float M[16] = float[16](
		0.0, 8.0, 2.0, 10.0,
		12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0,
		15.0, 7.0, 13.0, 5.0
	);
	ivec2 i = ivec2(mod(p, 4.0));
	return (M[i.x + i.y * 4] + 0.5) / 16.0;
}

// Chia giá trị 0..1 thành `levels` bậc, dither ở chỗ chuyển bậc
float quantize(float v, float levels, vec2 p, bool dither) {
	float l = clamp(v, 0.0, 1.0) * levels;
	if (dither) {
		float b = floor(l);
		float fr = l - b;
		return (b + step(bayer4(p), fr)) / levels;
	}
	return floor(l + 0.5) / levels;
}

// ---------------------------------------------------------------- clouds
// Một lớp mây: fbm + domain warp cho dáng "bông", thêm nhiễu nhỏ cho viền xù
float cloud_layer(vec2 p, float t, float sc, float spd, float seed) {
	vec2 uv = p * 0.0055 * cloud_scale * sc;
	vec2 drift = vec2(1.0 + wind * 1.5, 0.35) * t * 0.02 * cloud_speed * spd;
	vec2 base = uv - drift + seed;
	vec2 w = vec2(vnoise(base * 2.0), vnoise(base * 2.0 + 17.0)) - 0.5;
	float n = fbm(base + w * 0.55);
	n += (vnoise(base * 7.0) - 0.5) * 0.14;
	float thr = mix(0.72, 0.36, cloud_coverage);
	return smoothstep(thr - 0.07, thr + 0.07, n);
}

// 2 lớp: mây lớn trôi chậm + mây nhỏ trôi nhanh -> có chiều sâu
float cloud_mask(vec2 p, float t) {
	float c1 = cloud_layer(p, t, 1.0, 1.0, 0.0);
	float c2 = cloud_layer(p, t, 1.8, 1.6, 41.0) * 0.65;
	return max(c1, c2);
}

// ---------------------------------------------------------------- sun
// x = tia nắng, y = quầng sáng quanh mặt trời
// Góc tính tương đối so với hướng về giữa màn hình -> không bị đứt đoạn ở ±PI
vec2 sun_light(vec2 uv, float t, vec2 aspect, vec2 sd) {
	vec2 d = (uv - sun_pos) * aspect;
	float dist = length(d);
	vec2 dn = d / max(dist, 0.0001);
	float a = atan(sd.x * dn.y - sd.y * dn.x, dot(sd, dn));
	float r1 = vnoise(vec2(a * 9.0, t * 0.12));
	float r2 = vnoise(vec2(a * 23.0 + 3.0, -t * 0.08));
	float r3 = vnoise(vec2(a * 14.0, dist * 2.5 - t * 0.25));   // tia như chạy ra xa
	float n = r1 * 0.45 + r2 * 0.3 + r3 * 0.25;
	float beams = smoothstep(0.42, 0.82, n);
	float fall = exp(-dist / ray_reach);
	return vec2(beams * fall, exp(-dist * 1.6));
}

// Hạt bụi/phấn hoa 1 pixel, trôi theo gió, nhấp nháy
float motes(vec2 p, float cell, float spd, float seed, float t) {
	vec2 q = vec2(p.x / cell + t * spd * 0.25 * (1.0 + wind * 3.0), p.y / cell + t * spd * 0.06);
	vec2 id = floor(q);
	vec2 f = fract(q);
	float s = seed * 23.0;
	float h = hash21(id + s);
	if (h > dust_amount * 0.3) {
		return 0.0;
	}
	float h2 = hash21(id + s + 4.1);
	float h3 = hash21(id + s + 8.7);
	vec2 pos = vec2(0.5 + 0.25 * sin(t * 0.7 + h2 * 6.2831), 0.5 + 0.25 * cos(t * 0.5 + h3 * 6.2831));
	vec2 dp = floor(f * cell) - floor(pos * cell);
	float px = step(abs(dp.x) + abs(dp.y), 0.0);
	float twinkle = 0.5 + 0.5 * sin(t * 2.0 + h * 40.0);
	return px * twinkle;
}

// Lấp lánh dấu cộng: nở ra rồi tắt, ngẫu nhiên khắp màn hình
float glints(vec2 p, float t) {
	float cell = 28.0;
	vec2 id = floor(p / cell);
	vec2 f = fract(p / cell);
	float h = hash21(id + 3.7);
	if (h > glint_amount * 0.35) {
		return 0.0;
	}
	float h2 = hash21(id + 9.1);
	float h3 = hash21(id + 13.3);
	vec2 pos = vec2(0.25 + h2 * 0.5, 0.25 + h3 * 0.5);
	float life = fract(t * 0.3 + h * 9.0);
	float k = step(life, 0.3) * sin(life / 0.3 * 3.14159);
	if (k <= 0.0) {
		return 0.0;
	}
	vec2 dp = floor(f * cell) - floor(pos * cell);
	float arm = 1.0 + floor(k * 2.0);                       // dài 1..3 pixel
	float hor = step(abs(dp.y), 0.0) * step(abs(dp.x), arm);
	float ver = step(abs(dp.x), 0.0) * step(abs(dp.y), arm);
	float core = max(hor, ver);
	float tip = 1.0 - max(abs(dp.x), abs(dp.y)) / (arm + 1.0);
	return core * tip * k;
}

// ---------------------------------------------------------------- main
void fragment() {
	float t = TIME;
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 aspect = vec2(res.x / res.y, 1.0);
	vec2 p = floor(world_pos / pixel_size);   // tọa độ WORLD low-res: hạt dính vào arena
	vec3 col = texture(screen_texture, SCREEN_UV).rgb;   // đọc ảnh nền: luôn dùng SCREEN_UV

	// hướng ánh sáng: từ mặt trời tới giữa màn hình
	vec2 sd = normalize((vec2(0.5) - sun_pos) * aspect);

	// --- bóng mây: bóng rơi lệch khỏi mây theo hướng ánh sáng
	vec4 bk = vec4(0.0);
	if (use_bake) {
		bk = baked(p);
	}
	float cs = 0.0;
	if (cloud_shadow_amount > 0.001) {
		float cm;
		if (use_bake) {
			cm = bk.r;
		} else {
			cm = cloud_mask(p - sd * cloud_height, t);
		}
		cs = quantize(cm, 3.0, p, cloud_dither);
	}
	float shade = cs * cloud_shadow_amount;

	// --- grading: tươi hơn + tương phản
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(lum), col, 1.0 + saturation_boost * 0.35);
	col = (col - 0.5) * (1.0 + contrast_boost * 0.15) + 0.5;
	col = clamp(col, 0.0, 1.0);

	// chỗ có nắng = ấm, chỗ bóng mây = lạnh và tối hơn
	col *= mix(light_tint.rgb, cloud_shadow_color.rgb, shade);
	col *= 1.0 - shade * 0.12;

	// --- bloom nhẹ cho vật sáng (vàng, lửa...)
	if (bloom > 0.001) {
		vec3 b = vec3(0.0);
		// 4 tap thay vi 8: giam mot nua chi phi, hieu ung nhat gan.
		for (int i = 0; i < 4; i++) {
			float a = float(i) * 1.5707963 + 0.7853982;
			vec2 o = vec2(cos(a), sin(a)) * SCREEN_PIXEL_SIZE * pixel_size * 3.0;
			b += max(texture(screen_texture, SCREEN_UV + o).rgb - vec3(0.62), vec3(0.0));
		}
		col += b / 4.0 * bloom * sun_color.rgb * 1.5 * (1.0 - shade);
	}

	// --- quầng sáng + tia nắng (tính theo UV local của ColorRect = vùng arena)
	if (sun_rays > 0.001 || sun_glow > 0.001) {
		vec2 sl = sun_light(UV, t, aspect, sd);
		float lit = 1.0 - shade * 0.85;                       // dưới bóng mây tia nắng yếu đi
		float shimmer = 0.88 + 0.12 * sin(t * 0.7);
		float ray = quantize(sl.x, 4.0, p, true);
		vec3 add = sun_color.rgb * (ray * sun_rays * shimmer * 0.4 + sl.y * sun_glow * 0.22) * lit;
		col = 1.0 - (1.0 - col) * (1.0 - add);               // screen blend, không cháy sáng
	}

	// --- bụi / phấn hoa trong nắng
	if (dust_amount > 0.001) {
		float m = motes(p, 18.0, 1.0, 1.0, t) + motes(p, 11.0, 1.6, 2.0, t) * 0.8;
		col = mix(col, vec3(1.0, 0.95, 0.7), clamp(m, 0.0, 1.0) * 0.85 * (1.0 - shade * 0.8));
	}

	// --- lấp lánh (chỉ ở chỗ đủ sáng và không bị bóng mây)
	if (glint_amount > 0.001) {
		float g = glints(p, t);
		float cur_lum = dot(col, vec3(0.299, 0.587, 0.114));
		float gate = smoothstep(0.25, 0.45, cur_lum) * (1.0 - shade);
		col = mix(col, vec3(1.0, 0.97, 0.85), g * gate * 0.9);
	}

	// --- mây trắng mỏng nhìn thấy được, trôi phía trên
	if (cloud_visible > 0.001) {
		float cmv;
		if (use_bake) {
			cmv = bk.g;
		} else {
			cmv = cloud_mask(p, t);
		}
		float cv = quantize(cmv, 3.0, p, cloud_dither);
		vec3 cloud_col = mix(vec3(0.92, 0.95, 1.0), sun_color.rgb, 0.2);
		col = mix(col, cloud_col, cv * cloud_visible * 0.5);
	}

	// --- vignette (theo vùng arena, không theo màn hình)
	float v = smoothstep(0.35, 0.95, length(UV - 0.5) * 1.2);
	col *= 1.0 - v * vignette * 0.5;

	COLOR = vec4(col, 1.0);
}
