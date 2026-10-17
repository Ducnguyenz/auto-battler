shader_type canvas_item;
render_mode blend_mix;

// Night / Moon overlay cho game 2D pixel art top-down (Godot 4.x)
// Gắn vào ColorRect (Full Rect) trong CanvasLayer, mouse_filter = Ignore.
//
// Logic ánh sáng:
//   ánh sáng = ambient (bầu trời đêm, không bị mây che) + ánh trăng (bị bóng mây che bớt)
//   vật tự phát sáng (đuốc, lửa - pixel cam/vàng sáng) giữ nguyên màu và toả quầng ấm
//   bóng mây rơi lệch khỏi mây theo hướng ngược với mặt trăng, viền mây phía trăng ánh bạc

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

// Toa do world (px) cua pixel dang ve — on dinh khi camera di chuyen.
varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

group_uniforms general;
uniform float pixel_size : hint_range(1.0, 12.0, 1.0) = 3.0;
// Gió: điều khiển hướng mây trôi, tro/đốm lửa bay
uniform float wind : hint_range(-1.0, 1.0) = 0.1;
// 0 = ban ngày (không đổi gì), 1 = đêm hoàn toàn (tween để chuyển dần)
uniform float night_amount : hint_range(0.0, 1.0) = 0.0;
// Độ sáng nền ban đêm (ánh sáng bầu trời, luôn có)
uniform float ambient : hint_range(0.0, 1.0) = 0.28;
uniform vec4 night_tint : source_color = vec4(0.5, 0.6, 1.0, 1.0);
// Ban đêm màu bị nhạt đi
uniform float night_desat : hint_range(0.0, 1.0) = 0.35;
uniform float vignette : hint_range(0.0, 1.0) = 0.0;
group_uniforms;

group_uniforms moon;
// Vị trí mặt trăng theo UV màn hình (ngoài khung = trăng ngoài màn hình)
uniform vec2 moon_pos = vec2(1.15, -0.2);
// Xanh bạc = trăng thường, đỏ = trăng máu
uniform vec4 moon_color : source_color = vec4(0.72, 0.82, 1.0, 1.0);
uniform float moonlight : hint_range(0.0, 1.5) = 0.5;
uniform float moon_rays : hint_range(0.0, 1.0) = 0.0;
uniform float ray_reach : hint_range(0.3, 3.0) = 0.9;
uniform float moon_glow : hint_range(0.0, 1.0) = 0.0;
// Ánh trăng chập chờn rờn rợn (dùng cho trăng máu)
uniform float moon_pulse : hint_range(0.0, 1.0) = 0.0;
group_uniforms;

group_uniforms clouds;
uniform float cloud_shadow_amount : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.5;
uniform float cloud_speed : hint_range(0.0, 3.0) = 0.5;
uniform float cloud_scale : hint_range(0.3, 3.0) = 1.0;
uniform float cloud_height : hint_range(0.0, 150.0) = 45.0;
// Mây tối nhìn thấy được, viền phía trăng ánh bạc
uniform float cloud_visible : hint_range(0.0, 1.0) = 0.0;
uniform bool cloud_dither = true;
group_uniforms;

group_uniforms ground;
// Sương thấp trôi sát đất
uniform float mist_amount : hint_range(0.0, 1.0) = 0.0;
// Đuốc/lửa/đèn: giữ nguyên độ sáng và toả quầng ấm
uniform float lamp_light : hint_range(0.0, 1.0) = 0.0;
group_uniforms;

group_uniforms particles;
uniform float firefly_amount : hint_range(0.0, 1.0) = 0.0;
// Đốm lửa/tro đỏ bay lên (hợp trăng máu)
uniform float ember_amount : hint_range(0.0, 1.0) = 0.0;
// Sương giá lấp lánh dưới trăng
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

float quantize(float v, float levels, vec2 p, bool dither) {
	float l = clamp(v, 0.0, 1.0) * levels;
	if (dither) {
		float b = floor(l);
		float fr = l - b;
		return (b + step(bayer4(p), fr)) / levels;
	}
	return floor(l + 0.5) / levels;
}

// Pixel tự phát sáng: cam/vàng/đỏ rất sáng (đuốc, lửa). Cỏ, đá, tường -> 0
float emissive(vec3 c) {
	float mx = max(c.r, c.g);
	return smoothstep(0.7, 0.9, mx) * smoothstep(0.1, 0.35, c.r - c.b);
}

// ---------------------------------------------------------------- clouds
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

float cloud_mask(vec2 p, float t) {
	float c1 = cloud_layer(p, t, 1.0, 1.0, 0.0);
	float c2 = cloud_layer(p, t, 1.8, 1.6, 41.0) * 0.65;
	return max(c1, c2);
}

// ---------------------------------------------------------------- moon
// x = tia sáng, y = quầng sáng. Góc tính tương đối so với hướng về giữa màn hình.
vec2 moon_light(vec2 uv, float t, vec2 aspect, vec2 sd) {
	vec2 d = (uv - moon_pos) * aspect;
	float dist = length(d);
	vec2 dn = d / max(dist, 0.0001);
	float a = atan(sd.x * dn.y - sd.y * dn.x, dot(sd, dn));
	float r1 = vnoise(vec2(a * 8.0, t * 0.08));
	float r2 = vnoise(vec2(a * 20.0 + 3.0, -t * 0.06));
	float r3 = vnoise(vec2(a * 12.0, dist * 2.2 - t * 0.15));
	float n = r1 * 0.45 + r2 * 0.3 + r3 * 0.25;
	float beams = smoothstep(0.45, 0.85, n);
	return vec2(beams * exp(-dist / ray_reach), exp(-dist * 1.5));
}

// ---------------------------------------------------------------- particles
// Đom đóm: bay lượn đường cong, nhấp nháy, có quầng sáng pixel
// x = lõi, y = quầng
vec2 firefly(vec2 p, float cell, float seed, float t) {
	vec2 id = floor(p / cell);
	vec2 f = fract(p / cell);
	float h = hash21(id + seed);
	if (h > firefly_amount * 0.3) {
		return vec2(0.0);
	}
	float h2 = hash21(id + seed + 4.1);
	float h3 = hash21(id + seed + 8.7);
	vec2 pos = vec2(
		0.5 + 0.28 * sin(t * (0.25 + h2 * 0.3) + h3 * 6.2831),
		0.5 + 0.28 * sin(t * (0.2 + h3 * 0.3) * 1.3 + h2 * 6.2831 + 1.0));
	vec2 dp = floor(f * cell) - floor(pos * cell);
	float d = length(dp);
	float blink = smoothstep(0.2, 0.8, 0.5 + 0.5 * sin(t * (1.1 + h2 * 1.5) + h * 40.0));
	float core = step(d, 0.5);
	float halo = (step(d, 1.5) * 0.5 + step(d, 3.2) * 0.25) * (1.0 - core);
	return vec2(core, halo) * blink;
}

// Đốm lửa đỏ bay lên, chập chờn
float embers(vec2 p, float cell, float spd, float seed, float t) {
	vec2 q = vec2(p.x / cell + sin(t * 0.3 + seed) * 0.3 + t * wind * spd * 0.15, p.y / cell + t * spd * 0.18);
	vec2 id = floor(q);
	vec2 f = fract(q);
	float s = seed * 29.0;
	float h = hash21(id + s);
	if (h > ember_amount * 0.3) {
		return 0.0;
	}
	float h2 = hash21(id + s + 4.1);
	float h3 = hash21(id + s + 8.7);
	vec2 pos = vec2(0.5 + 0.25 * sin(t * 1.1 + h2 * 6.2831), 0.5 + 0.2 * sin(t * 0.8 + h3 * 6.2831));
	vec2 dp = floor(f * cell) - floor(pos * cell);
	float px = step(abs(dp.x) + abs(dp.y), 0.0);
	return px * (0.5 + 0.5 * sin(t * 6.0 + h * 50.0));
}

// Sương giá lấp lánh dấu cộng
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
	float arm = 1.0 + floor(k * 2.0);
	float hor = step(abs(dp.y), 0.0) * step(abs(dp.x), arm);
	float ver = step(abs(dp.x), 0.0) * step(abs(dp.y), arm);
	float tip = 1.0 - max(abs(dp.x), abs(dp.y)) / (arm + 1.0);
	return max(hor, ver) * tip * k;
}

// ---------------------------------------------------------------- main
void fragment() {
	float t = TIME;
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 aspect = vec2(res.x / res.y, 1.0);
	vec2 p = floor(world_pos / pixel_size);   // toa do WORLD low-res: hat dinh vao arena
	vec3 src = texture(screen_texture, SCREEN_UV).rgb;   // doc anh nen: luon dung SCREEN_UV

	// hướng ánh trăng: từ trăng tới giữa màn hình
	vec2 sd = normalize((vec2(0.5) - moon_pos) * aspect);
	float pulse = 1.0 + moon_pulse * (0.10 * sin(t * 0.9) + 0.05 * sin(t * 2.3));

	// --- bóng mây: mây che trăng -> chỗ đó mất ánh trăng (ambient vẫn còn)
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
	float lit = 1.0 - shade * 0.85;

	// --- ánh sáng đêm = ambient + ánh trăng (sáng hơn ở phía trăng)
	vec2 dm = (UV - moon_pos) * aspect;
	float dist = length(dm);
	float dirfall = exp(-dist * 0.9);
	vec3 amb = night_tint.rgb * ambient;
	vec3 moon_l = moon_color.rgb * moonlight * pulse * lit * (0.55 + 0.45 * dirfall);

	float lum = dot(src, vec3(0.299, 0.587, 0.114));
	vec3 base = mix(vec3(lum), src, 1.0 - night_desat);
	vec3 nightcol = base * (amb + moon_l);

	// vật tự phát sáng giữ nguyên màu thật
	float em = emissive(src) * lamp_light;
	nightcol = mix(nightcol, src * 1.05, em);

	vec3 col = mix(src, nightcol, night_amount);

	// --- sương thấp
	if (mist_amount > 0.001) {
		float m;
		if (use_bake) {
			m = bk.a;
		} else {
			vec2 mp = p * 0.022;
			float n = fbm(mp + vec2(t * 0.012 * (1.0 + wind), t * 0.006));
			float n2 = fbm(mp * 1.8 - vec2(t * 0.01, 0.0));
			m = clamp((n * 0.6 + n2 * 0.4) * 1.4, 0.0, 1.0);
		}
		float mq = quantize(m, 4.0, p, true);
		vec3 mist_col = moon_color.rgb * (0.25 + 0.5 * moonlight * lit) + amb * 1.2;
		col = mix(col, mist_col, mq * mist_amount * 0.5 * night_amount);
	}

	// --- quầng sáng + tia sáng của trăng
	if (moon_rays > 0.001 || moon_glow > 0.001) {
		vec2 ml = moon_light(UV, t, aspect, sd);
		float shimmer = 0.88 + 0.12 * sin(t * 0.6);
		float ray = quantize(ml.x, 4.0, p, true);
		vec3 add = moon_color.rgb * (ray * moon_rays * shimmer * 0.3 + ml.y * moon_glow * 0.25) * lit * pulse;
		col = 1.0 - (1.0 - col) * (1.0 - add * night_amount);
	}

	// --- mây tối nhìn thấy được, viền phía trăng ánh bạc
	if (cloud_visible > 0.001) {
		float cv;
		float cvt;
		if (use_bake) {
			cv = bk.g;
			cvt = bk.b;
		} else {
			cv = cloud_mask(p, t);
			cvt = cloud_mask(p - sd * 4.0, t);
		}
		                 // lấy mẫu về phía trăng
		float rim = clamp((cv - cvt) * 6.0, 0.0, 1.0);
		float cq = quantize(cv, 3.0, p, cloud_dither);
		vec3 cdark = (amb + moon_l * 0.5) * 0.9;
		col = mix(col, cdark, cq * cloud_visible * 0.4 * night_amount);
		float rq = quantize(rim, 3.0, p, true);
		vec3 rim_add = moon_color.rgb * rq * cloud_visible * moonlight * pulse * 0.8;
		col = 1.0 - (1.0 - col) * (1.0 - rim_add * night_amount);
	}

	// --- quầng ấm quanh đuốc/lửa (lấy mẫu 2 vòng quanh pixel hiện tại)
	if (lamp_light > 0.001 && night_amount > 0.001) {
		float ps = pixel_size / 3.0;
		float acc = emissive(src) * 0.3;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.7853982;
			vec2 o = vec2(cos(a), sin(a)) * SCREEN_PIXEL_SIZE * (14.0 * ps);
			acc += emissive(texture(screen_texture, SCREEN_UV + o).rgb) * 0.65 / 8.0;
		}
		for (int i = 0; i < 12; i++) {
			float a = float(i) * 0.5235988 + 0.26;
			vec2 o = vec2(cos(a), sin(a)) * SCREEN_PIXEL_SIZE * (34.0 * ps);
			acc += emissive(texture(screen_texture, SCREEN_UV + o).rgb) * 0.45 / 12.0;
		}
		float flick = 0.88 + 0.12 * vnoise(vec2(t * 5.0, 3.0));     // lửa lập loè
		vec3 halo = vec3(1.0, 0.62, 0.28) * acc * lamp_light * 0.75 * flick;
		col = 1.0 - (1.0 - col) * (1.0 - halo * night_amount);
	}

	// --- đom đóm
	if (firefly_amount > 0.001) {
		vec2 f1 = firefly(p, 40.0, 1.0, t);
		vec2 f2 = firefly(p, 28.0, 2.0, t);
		float core = clamp(f1.x + f2.x, 0.0, 1.0) * night_amount;
		float halo = clamp(f1.y + f2.y, 0.0, 1.0) * night_amount;
		col = 1.0 - (1.0 - col) * (1.0 - vec3(0.55, 0.8, 0.2) * halo * 0.6);
		col = mix(col, vec3(0.85, 1.0, 0.4), core * 0.95);
	}

	// --- đốm lửa/tro đỏ
	if (ember_amount > 0.001) {
		float e = embers(p, 20.0, 1.0, 1.0, t) + embers(p, 12.0, 1.6, 2.0, t) * 0.8;
		col = mix(col, vec3(1.0, 0.4, 0.12), clamp(e, 0.0, 1.0) * 0.9 * night_amount);
	}

	// --- sương giá lấp lánh (chỉ chỗ có ánh trăng)
	if (glint_amount > 0.001) {
		float g = glints(p, t);
		float cur_lum = dot(col, vec3(0.299, 0.587, 0.114));
		float gate = smoothstep(0.08, 0.2, cur_lum) * lit;
		col = mix(col, mix(vec3(1.0), moon_color.rgb, 0.4), g * gate * 0.85 * night_amount);
	}

	// --- vignette
	float v = smoothstep(0.35, 0.95, length(UV - 0.5) * 1.2);
	col *= 1.0 - v * vignette * 0.6 * night_amount;

	COLOR = vec4(col, 1.0);
}
