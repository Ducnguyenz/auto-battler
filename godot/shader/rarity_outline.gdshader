shader_type canvas_item;

// Viền theo rarity cho CanvasGroup (Visuals của unit).
// Gắn vào Material của node CanvasGroup — OutlineHighlighter.gd điều khiển
// các uniform dưới đây theo rarity (COMMON / UNCOMMON / RARE / LEGENDARY).
//
// Có: viền nhiều lớp, glow, gradient chuyển màu, nhịp thở,
// vệt sáng lướt, lấp lánh, và `boost` để nhấp sáng khi hover/kéo.
//
// LƯU Ý: bản gốc của bạn đã mất (không kịp commit, bị xoá khi dọn repo).
// File này viết lại theo đúng interface uniform mà OutlineHighlighter.gd cần.

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;

group_uniforms colors;
uniform vec4 color_a : source_color = vec4(1.0);
uniform vec4 color_b : source_color = vec4(1.0);
// 0 = chỉ color_a, 1 = chạy qua lại giữa color_a và color_b
uniform float gradient_amount : hint_range(0.0, 1.0) = 0.0;
uniform float gradient_speed = 1.0;
uniform float gradient_scale : hint_range(0.0, 4.0) = 1.0;

group_uniforms outline;
// Số pixel lấy mẫu ra mỗi bên (độ dày viền)
uniform int thickness : hint_range(0, 8) = 2;

group_uniforms glow;
uniform float glow_strength : hint_range(0.0, 1.0) = 0.0;
uniform float glow_size : hint_range(1.0, 24.0) = 8.0;

group_uniforms fx;
uniform float pulse_speed = 2.0;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.0;
uniform float shimmer_strength : hint_range(0.0, 1.0) = 0.0;
uniform float shimmer_speed = 0.5;
uniform float shimmer_width : hint_range(0.02, 0.5) = 0.15;
uniform float sparkle_amount : hint_range(0.0, 1.0) = 0.0;

group_uniforms;
// Nhân cường độ (hover, kéo thả, vừa mua...). 1 = bình thường.
uniform float boost : hint_range(0.0, 3.0) = 1.0;
// Lệch thời gian để các unit không nhấp nháy cùng nhịp.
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
	vec4 own = texture(TEXTURE, UV);            // texture của CanvasGroup (sprite + viền đệm)
	float t = TIME + phase;

	// --- Viền: lấy alpha sprite trên MÀN HÌNH quanh pixel (CanvasGroup không
	// có alpha ngoài sprite, nên phải đọc screen_texture).
	float ring = 0.0;
	for (int r = 1; r <= thickness; r++) {
		for (int i = 0; i < 8; i++) {
			ring = max(ring, texture(screen_texture, SCREEN_UV + DIRS[i] * px * float(r)).a);
		}
	}
	float edge_mask = (1.0 - own.a) * step(0.02, ring);
	float outline_a = clamp(edge_mask * boost, 0.0, 1.0);

	// --- Glow: vòng rộng hơn viền, mờ dần
	float glow_a = 0.0;
	if (glow_strength > 0.001) {
		float acc = 0.0;
		for (int r = 1; r <= 4; r++) {
			float rad = glow_size * float(r) / 4.0;
			float w = 1.0 - float(r - 1) / 4.0;
			for (int i = 0; i < 8; i++) {
				acc += texture(screen_texture, SCREEN_UV + normalize(DIRS[i]) * px * rad).a * (w / 8.0);
			}
		}
		glow_a = clamp(acc * 0.6, 0.0, 1.0) * glow_strength * boost * (1.0 - own.a) * (1.0 - outline_a);
	}

	// --- Màu: gradient + nhịp thở
	float grad = 0.5 + 0.5 * sin(t * gradient_speed + UV.x * gradient_scale * 6.2831);
	vec3 base = mix(color_a.rgb, color_b.rgb, grad * gradient_amount);
	float pulse = 1.0 + pulse_amount * sin(t * pulse_speed);
	vec3 oc = base * pulse;

	// --- Vệt sáng lướt + lấp lánh (chỉ trên vùng viền)
	float band = 1.0 - smoothstep(0.0, shimmer_width, abs(UV.x - fract(t * shimmer_speed)));
	oc = mix(oc, vec3(1.0), band * shimmer_strength * edge_mask);
	if (sparkle_amount > 0.001) {
		vec2 cell = floor(UV / px);
		float h = hash12(cell + floor(t * 8.0) * 17.0);
		oc = mix(oc, vec3(1.0), step(1.0 - sparkle_amount * 0.05, h) * edge_mask);
	}

	float ba = clamp(outline_a + glow_a * (1.0 - outline_a), 0.0, 1.0);
	vec3 bc = (oc * outline_a + base * glow_a * (1.0 - outline_a)) / max(ba, 0.00001);
	COLOR = vec4(mix(own.rgb, bc, ba), max(own.a, ba));
}