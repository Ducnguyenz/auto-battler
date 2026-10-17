// Pass bake cho overlay thời tiết (Godot 4.x). Chạy trong SubViewport do weather_bake.gd tạo.
// Không đọc màn hình. Mỗi pixel của SubViewport = 1 "ô" low-res (pixel_size) của thế giới,
// dùng ĐÚNG các hàm noise/mây của shader gốc nên hoa văn giống hệt.
//
// mode 0 (sunny/night): R = bóng mây, G = mây nhìn thấy, B = mây lấy mẫu về phía nguồn sáng, A = sương (night)
// mode 1 (rain):        R = fbm gió mưa (thô), G = fbm sương, B = fbm vũng nước
shader_type canvas_item;
render_mode blend_disabled;

uniform int mode = 0;
uniform vec2 cell_origin = vec2(0.0);
uniform vec2 bake_size = vec2(8.0);   // kích thước SubViewport (pixel) = số ô low-res
uniform vec2 sd = vec2(0.0, 1.0);
uniform float wind = 0.1;

uniform float cloud_scale = 1.0;
uniform float cloud_coverage = 0.5;
uniform float cloud_speed = 0.5;
uniform float cloud_height = 45.0;
uniform float cloud_shadow_amount = 0.0;
uniform float cloud_visible = 0.0;
uniform float mist_amount = 0.0;
uniform float puddle_amount = 0.0;
uniform float rain_amount = 0.0;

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


void fragment() {
	vec2 p = floor(UV * bake_size) + cell_origin;   // cùng toạ độ ô với shader overlay
	float t = TIME;
	vec4 o = vec4(0.0);

	if (mode == 0) {
		if (cloud_shadow_amount > 0.001) {
			o.r = cloud_mask(p - sd * cloud_height, t);
		}
		if (cloud_visible > 0.001) {
			o.g = cloud_mask(p, t);
			o.b = cloud_mask(p - sd * 4.0, t);
		}
		if (mist_amount > 0.001) {
			vec2 mp = p * 0.022;
			float n = fbm(mp + vec2(t * 0.012 * (1.0 + wind), t * 0.006));
			float n2 = fbm(mp * 1.8 - vec2(t * 0.01, 0.0));
			o.a = clamp((n * 0.6 + n2 * 0.4) * 1.4, 0.0, 1.0);
		}
	} else {
		if (rain_amount > 0.001) {
			vec2 g = vec2((p.x - p.y * wind * 0.55) * 0.015, p.y * 0.006 - t * 0.35);
			o.r = fbm(g);
		}
		if (mist_amount > 0.001) {
			o.g = fbm(p * 0.02 + vec2(t * 0.012, t * 0.01));
		}
		if (puddle_amount > 0.001) {
			o.b = fbm(p * 0.02 + vec2(5.0, 2.0));
		}
	}
	COLOR = o;
}
