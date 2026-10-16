// Viền theo rarity cho CanvasGroup (Godot 4.x).
// Gắn vào Material của node CanvasGroup (Visuals). Dựa trên 2d_outline cũ
// (đọc hint_screen_texture), nhưng nhanh hơn và có thêm: gradient động, glow,
// nhịp thở (pulse), vệt sáng lướt qua (shimmer), lấp lánh (sparkle).
// Các thông số do RarityOutline.gd đặt theo rarity, bạn cũng có thể chỉnh tay.
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

group_uniforms colors;
uniform vec4 color_a : source_color = vec4(1.0);
uniform vec4 color_b : source_color = vec4(1.0);
// 0 = chỉ dùng color_a, 1 = chạy qua lại giữa color_a và color_b
uniform float gradient_amount : hint_range(0.0, 1.0) = 0.0;
uniform float gradient_speed = 1.0;
uniform float gradient_scale : hint_range(0.0, 4.0) = 1.0;

group_uniforms outline;
// Độ dày viền tính theo pixel màn hình
uniform int thickness : hint_range(0, 8) = 2;

group_uniforms glow;
uniform float glow_strength : hint_range(0.0, 1.0) = 0.0;
// Bán kính glow (pixel màn hình). Nhớ để fit_margin của CanvasGroup lớn hơn giá trị này.
uniform float glow_size : hint_range(1.0, 24.0) = 8.0;

group_uniforms fx;
uniform float pulse_speed = 2.0;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.0;
uniform float shimmer_strength : hint_range(0.0, 1.0) = 0.0;
uniform float shimmer_speed = 0.5;
uniform float shimmer_width : hint_range(0.02, 0.5) = 0.15;
uniform float sparkle_amount : hint_range(0.0, 1.0) = 0.0;

group_uniforms;
// Nhân cường độ (chọn, kéo thả, vừa mua...). 1 = bình thường.
uniform float boost : hint_range(0.0, 3.0) = 1.0;
// Lệch thời gian để các unit không nhấp nháy cùng một nhịp.
uniform float phase = 0.0;

const vec2 DIRS[8] = vec2[8](
	vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0),
	vec2(1.0, 1.0), vec2(-1.0, 1.0), vec2(1.0, -1.0), vec2(-1.0, -1.0)
);

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec4 src = texture(screen_texture, SCREEN_UV);
	float t = TIME + phase;

	// --- Viền: 8 hướng x từng bước, rẻ hơn kernel vuông của bản cũ ---
	float ring = 0.0;
	for (int r = 1; r <= thickness; r++) {
		for (int i = 0; i < 8; i++) {
			ring = max(ring, texture(screen_texture, SCREEN_UV + DIRS[i] * px * float(r)).a);
		}
	}
	float outline_a = ring * (1.0 - src.a);

	// --- Glow: 3 vòng x 8 hướng, chỉ chạy khi cần ---
	float glow_a = 0.0;
	if (glow_strength > 0.0) {
		for (int k = 1; k <= 3; k++) {
			float rad = glow_size * float(k) / 3.0 + float(thickness);
			float w = 1.0 - float(k - 1) / 3.0;
			float acc = 0.0;
			for (int i = 0; i < 8; i++) {
				acc += texture(screen_texture, SCREEN_UV + normalize(DIRS[i]) * px * rad).a;
			}
			glow_a += acc / 8.0 * w;
		}
		glow_a = pow(clamp(glow_a * 0.55, 0.0, 1.0), 1.3) * glow_strength;
		glow_a *= (1.0 - src.a) * (1.0 - outline_a);
	}

	// --- Màu: gradient chạy theo thời gian + nhịp thở ---
	float grad = 0.5 + 0.5 * sin(t * gradient_speed + (UV.x + UV.y) * gradient_scale * 6.2831);
	vec3 base = mix(color_a.rgb, color_b.rgb, grad * gradient_amount);
	float pulse = 1.0 + pulse_amount * sin(t * pulse_speed);

	vec3 oc = base * pulse;

	// Vệt sáng lướt chéo qua viền (có khoảng nghỉ giữa các lần lướt)
	float coord = (UV.x + UV.y) * 0.5;
	float pos = mix(-0.4, 1.4, fract(t * shimmer_speed));
	float band = 1.0 - smoothstep(0.0, shimmer_width, abs(coord - pos));
	oc = mix(oc, vec3(1.0), band * shimmer_strength);

	// Lấp lánh ngẫu nhiên trên viền
	vec2 cell = floor(SCREEN_UV / px);
	float h = hash12(cell + floor(t * 8.0) * 17.0);
	float sp = step(1.0 - sparkle_amount * 0.05, h);
	oc = mix(oc, vec3(1.0), sp);

	vec3 gc = mix(base, color_b.rgb, 0.35);

	outline_a = clamp(outline_a * boost, 0.0, 1.0);
	glow_a = clamp(glow_a * pulse * boost, 0.0, 1.0);

	// --- Ghép: viền đè lên glow, sprite đè lên cả hai ---
	float ba = outline_a + glow_a * (1.0 - outline_a);
	vec3 bc = (oc * outline_a + gc * glow_a * (1.0 - outline_a)) / max(ba, 0.00001);
	float ra = src.a + ba * (1.0 - src.a);
	vec3 rc = (src.rgb * src.a + bc * ba * (1.0 - src.a)) / max(ra, 0.00001);

	COLOR *= vec4(rc, ra);
}
