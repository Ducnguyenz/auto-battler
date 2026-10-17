shader_type canvas_item;
render_mode blend_mix;

// Rain overlay cho game 2D pixel art top-down (Godot 4.x)
// Gắn vào ColorRect nằm TRONG WORLD (con của Arena), mouse_filter = Ignore.
// Hoa văn tính theo tọa độ WORLD (varying world_pos) nên dính vào arena:
// pan/zoom camera thì mưa trôi theo đúng thế giới.
// Chỉ có đọc ảnh nền (screen_texture) là dùng SCREEN_UV.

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
// Kích thước "pixel" của hạt mưa (pixel màn hình). Scene của bạn: 3-4.
uniform float pixel_size : hint_range(1.0, 12.0, 1.0) = 3.0;
// Gió: dương = mưa nghiêng sang phải, âm = sang trái
uniform float wind : hint_range(-1.0, 1.0) = 0.25;
uniform float darkness : hint_range(0.0, 1.0) = 0.0;
uniform float desaturate : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float vignette : hint_range(0.0, 1.0) = 0.0;
uniform float contrast_boost : hint_range(0.0, 1.0) = 0.0;
group_uniforms;

group_uniforms rain;
uniform float rain_amount : hint_range(0.0, 1.0) = 0.0;
uniform float rain_speed : hint_range(0.2, 4.0) = 1.4;
uniform float rain_length : hint_range(0.05, 0.5) = 0.2;
uniform vec4 rain_color : source_color = vec4(0.75, 0.85, 1.0, 1.0);
uniform float rain_alpha : hint_range(0.0, 1.0) = 0.55;
group_uniforms;

group_uniforms ground;
// Gợn nước + tia nước bắn khi hạt mưa chạm đất
uniform float ripple_amount : hint_range(0.0, 1.0) = 0.0;
// Vũng nước trên cỏ (phản chiếu bầu trời, gợn nước dày hơn)
uniform float puddle_amount : hint_range(0.0, 1.0) = 0.0;
// Mặt đất ướt: tối hơn, màu đậm hơn
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
// Vùng mặt đất (x, y, w, h theo UV LOCAL của ColorRect 0..1) - gợn nước/vũng chỉ xuất hiện trong vùng này.
// Mặc định toàn màn hình. Ví dụ chỉ sân đấu: vec4(0.23, 0.12, 0.49, 0.65)
uniform vec4 ground_rect = vec4(0.0, 0.0, 1.0, 1.0);
group_uniforms;

group_uniforms atmosphere;
// Sương mù mưa: màn mưa trắng mờ, trôi chậm
uniform float mist_amount : hint_range(0.0, 1.0) = 0.0;
// 0 = tắt, 1 = sét tự động. Có thể điều khiển tay qua lightning_flash
uniform float lightning_strength : hint_range(0.0, 1.0) = 0.0;
uniform float lightning_flash : hint_range(0.0, 1.0) = 0.0;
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

float ground_mask(vec2 uv) {
	vec2 r = (uv - ground_rect.xy) / max(ground_rect.zw, vec2(0.0001));
	float fx = smoothstep(0.0, 0.03, r.x) * smoothstep(0.0, 0.03, 1.0 - r.x);
	float fy = smoothstep(0.0, 0.03, r.y) * smoothstep(0.0, 0.03, 1.0 - r.y);
	return fx * fy;
}

// ---------------------------------------------------------------- rain streaks
// Mỗi cột pixel (đã nghiêng theo gió) có 1 vệt mưa rơi lặp lại.
// width > 1 = vệt dày hơn (lớp gần camera).
float rain_layer(vec2 p, float seed, float period, float spd, float len, float dens, float width, float t) {
	vec2 q = p;
	q.x -= q.y * wind * 0.55;                    // nghiêng thành đường chéo bậc thang
	float col = floor(q.x / width) + seed * 131.0;
	float h1 = hash11(col);
	float h2 = hash11(col + 17.0);
	float h3 = hash11(col + 31.0);
	float f = fract(p.y / period - t * spd * (0.8 + 0.4 * h1) + h2);
	float start = 1.0 - len;
	float streak = step(start, f);
	float k = clamp((f - start) / len, 0.0, 1.0);
	float bright = mix(0.2, 1.0, k * k);          // đuôi mờ, đầu giọt sáng nhất
	return streak * bright * step(h3, dens);
}

// Từng đợt mưa dày/thưa (như màn mưa bị gió thổi), chạy dọc theo hướng mưa
float rain_gust(vec2 p, float t) {
	vec2 g = vec2((p.x - p.y * wind * 0.55) * 0.015, p.y * 0.006 - t * 0.35);
	return clamp(0.55 + 0.9 * fbm(g), 0.3, 1.4);
}

// ---------------------------------------------------------------- ripples / splashes
// Mỗi ô lưới có tối đa 1 giọt chạm đất: tia nước bắn lên -> 2 vòng gợn nở ra
// Trả về vec2(vòng gợn, tia bắn)
vec2 ripples(vec2 p, float t, float cell, float rate, float dens, float seed) {
	vec2 id = floor(p / cell);
	vec2 f = fract(p / cell);
	float h = hash21(id + seed);
	if (h > dens) {
		return vec2(0.0);
	}
	float h2 = hash21(id + seed + 7.7);
	float h3 = hash21(id + seed + 3.3);
	vec2 center = floor(vec2(0.45 + 0.1 * h2, 0.45 + 0.1 * h3) * cell);
	vec2 dp = floor(f * cell) - center;
	float life = fract(t * (0.55 + 0.5 * h2) * rate + h * 13.0);

	// vòng gợn (elip vì nhìn từ trên xuống nghiêng)
	float maxr = cell * (0.22 + 0.2 * h3);
	float rr = life * maxr * 1.15;
	float dist = length(vec2(dp.x, dp.y * 1.9));
	float ring1 = step(abs(dist - rr), 0.7) * (1.0 - life) * step(0.12, life);
	float ring2 = step(abs(dist - rr * 0.55), 0.6) * (1.0 - life) * step(0.3, life) * 0.6;

	// tia nước bắn lên (3 pixel bay ra rồi tắt)
	float sl = clamp(life / 0.2, 0.0, 1.0);
	float rs = sl * 2.5;
	vec2 a = vec2(floor(rs + 0.5), -floor(rs * 0.9 + 0.5));
	float splash = step(length(dp - a), 0.5)
		+ step(length(dp - vec2(-a.x, a.y)), 0.5)
		+ step(length(dp - vec2(0.0, -floor(rs * 1.5 + 0.5))), 0.5);
	splash *= (1.0 - sl) * step(life, 0.2);

	return vec2(max(ring1, ring2), splash);
}

// ---------------------------------------------------------------- lightning
// 3 nhịp chớp: gắt - tắt nhanh - sáng hơn rồi mờ dần
float lightning_pulse(float t) {
	float interval = 6.0;
	float slot = floor(t / interval);
	float ph = fract(t / interval);
	float on = step(hash11(slot + 1.7), 0.8);
	float start = 0.1 + hash11(slot + 3.0) * 0.6;
	float x = ph - start;
	float f = exp(-max(x, 0.0) * 55.0) * step(0.0, x);
	float x2 = x - 0.05;
	f += 0.6 * exp(-max(x2, 0.0) * 40.0) * step(0.0, x2);
	float x3 = x - 0.16;
	f += 0.9 * exp(-max(x3, 0.0) * 18.0) * step(0.0, x3);
	return on * clamp(f, 0.0, 1.0);
}

// ---------------------------------------------------------------- main
void fragment() {
	float t = TIME;
	vec2 p = floor(world_pos / pixel_size);   // tọa độ WORLD low-res: hạt dính vào arena
	vec3 src = texture(screen_texture, SCREEN_UV).rgb;   // đọc ảnh nền: luôn dùng SCREEN_UV
	vec3 col = src;
	vec4 bk = vec4(0.0);
	if (use_bake) {
		bk = baked(p);
	}
	float gm = ground_mask(UV);   // UV local của ColorRect (0..1 = đúng vùng arena)
	float rain_on = smoothstep(0.0, 0.08, rain_amount);
	float flash = clamp(lightning_flash + lightning_pulse(t) * lightning_strength, 0.0, 1.0);

	// --- color grading
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(lum), desaturate);
	col *= tint.rgb;
	col *= 1.0 - darkness * 0.65;
	col = max((col - 0.5) * (1.0 + contrast_boost * 0.3) + 0.5, vec3(0.0));

	// --- mặt đất ướt: tối hơn nhưng màu đậm hơn
	float wet = wetness * rain_on;
	col *= mix(1.0, 0.88, wet);
	float l2 = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(l2), col, 1.0 + wet * 0.18);

	// --- vũng nước (chỉ trên cỏ, trong vùng ground_rect)
	float pm = 0.0;
	if (puddle_amount > 0.001) {
		float grass = smoothstep(0.05, 0.15, src.g - src.b) * (1.0 - smoothstep(0.0, 0.15, src.r - src.g));
		float pn;
		if (use_bake) {
			pn = bk.b;
		} else {
			pn = fbm(p * 0.02 + vec2(5.0, 2.0));
		}
		float thr = mix(0.75, 0.56, puddle_amount);
		pm = step(thr, pn) * grass * gm * rain_on;
		float edge = pm * (1.0 - step(thr + 0.025, pn));

		vec3 pcol = col * vec3(0.72, 0.82, 0.98);
		pcol = mix(pcol, vec3(0.45, 0.58, 0.75) * (0.5 + 0.8 * l2), 0.28);   // phản chiếu bầu trời
		col = mix(col, pcol, pm * 0.9);

		// ánh sáng lăn tăn trên mặt nước
		float sh = vnoise(vec2(p.x * 0.4, p.y * 1.2 + t * 0.3));
		col += pm * smoothstep(0.78, 0.92, sh) * 0.14 * vec3(0.6, 0.75, 1.0);
		// viền vũng sáng 1 pixel
		col = mix(col, vec3(0.72, 0.82, 0.95), edge * 0.45);
	}

	// --- sương mù mưa
	if (mist_amount > 0.001) {
		float mn;
		if (use_bake) {
			mn = bk.g;
		} else {
			mn = fbm(p * 0.02 + vec2(t * 0.012, t * 0.01));
		}
		float haze = smoothstep(0.35, 0.75, mn) * mist_amount * rain_on;
		vec3 mist_col = mix(rain_color.rgb * 0.55, vec3(0.7, 0.75, 0.8), 0.4);
		col = mix(col, mist_col, haze * 0.45);
	}

	// --- gợn nước + tia nước bắn (dày hơn trong vũng)
	if (ripple_amount > 0.001 && rain_amount > 0.001) {
		float rd = ripple_amount * rain_amount * 0.45 * (1.0 + 2.5 * pm);
		vec2 ra = ripples(p, t, 14.0, 1.0, rd, 1.0);
		vec2 rb = ripples(p, t, 22.0, 0.8, rd * 0.6, 5.0);
		float ring = max(ra.x, rb.x) * gm;
		float splash = max(ra.y, rb.y) * gm;
		vec3 rc = vec3(0.82, 0.9, 1.0);
		col = mix(col, rc, ring * 0.55);
		col = mix(col, vec3(0.95, 0.98, 1.0), splash * 0.8);
	}

	// --- mưa: 4 lớp parallax (xa -> gần), có từng đợt mưa dày/thưa
	if (rain_amount > 0.001) {
		float gust;
		if (use_bake) {
			gust = clamp(0.55 + 0.9 * bk.r, 0.3, 1.4);
		} else {
			gust = rain_gust(p, t);
		}
		float dens = rain_amount * gust;
		float r = 0.0;
		r += rain_layer(p, 0.0, 70.0, rain_speed * 0.85, rain_length * 0.7, dens * 0.30, 1.0, t) * 0.35;
		r += rain_layer(p, 1.0, 52.0, rain_speed * 1.2, rain_length * 0.85, dens * 0.24, 1.0, t) * 0.6;
		r += rain_layer(p, 2.0, 38.0, rain_speed * 1.7, rain_length * 1.0, dens * 0.18, 1.0, t) * 0.85;
		r += rain_layer(p, 3.0, 30.0, rain_speed * 2.3, rain_length * 1.1, dens * 0.07, 2.0, t) * 1.0;
		r = clamp(r * (1.0 + flash * 1.2), 0.0, 1.0);
		vec3 add = rain_color.rgb * r * rain_alpha;
		col = 1.0 - (1.0 - col) * (1.0 - add);   // screen blend: sáng lên mà không bệt trắng
	}

	// --- sét
	col = col * (1.0 + flash * 0.3) + vec3(0.55, 0.65, 1.0) * flash * 0.35;

	// --- vignette (theo vùng arena, không theo màn hình)
	float v = smoothstep(0.35, 0.95, length(UV - 0.5) * 1.2);
	col *= 1.0 - v * vignette * 0.6;

	COLOR = vec4(col, 1.0);
}
