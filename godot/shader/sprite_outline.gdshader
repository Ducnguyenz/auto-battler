shader_type canvas_item;
// Vien + glow "tu-chua" cho 1 Sprite2D — KHONG can CanvasGroup, KHONG doc
// screen_texture. (Ban cu 2d_outline.gdshader gan vao CanvasGroup nen moi unit
// ton 1 pass offscreen MOI frame, ke ca khi khong hover.)
//
// Gan vao: 1 Sprite2D ten "Outline" nam SAU Sprite2D nhan vat (Skin) trong cay.
//   - Outline.region_rect = vung FRAME mo rong ra `pad` pixel (OutlineHighlighter set)
//   - frame_rect = UV cua FRAME THAT trong texture (OutlineHighlighter set)
// Nho vung mo rong nen ve duoc vien RA NGOAI sprite; con moi diem tap mau deu bi
// gioi han trong frame_rect nen khong lem mau sang frame ben canh trong sheet.
//
// Node nay AN khi khong dung -> binh thuong ton 0 chi phi ve.

group_uniforms colors;
uniform vec4 color_a : source_color = vec4(1.0);
uniform vec4 color_b : source_color = vec4(1.0);
// 0 = chi dung color_a, 1 = chay qua lai giua color_a va color_b
uniform float gradient_amount : hint_range(0.0, 1.0) = 0.0;
uniform float gradient_speed = 1.0;
uniform float gradient_scale : hint_range(0.0, 4.0) = 1.0;

group_uniforms outline;
// Do day vien, tinh bang PIXEL SPRITE (1 pixel sprite = 2 pixel man hinh o scale 2)
uniform int thickness : hint_range(1, 8) = 1;

group_uniforms glow;
uniform float glow_strength : hint_range(0.0, 1.0) = 0.0;
// Ban kinh glow (pixel sprite). OutlineHighlighter tu mo rong region du cho.
uniform float glow_size : hint_range(1.0, 24.0) = 4.0;

group_uniforms fx;
uniform float pulse_speed = 2.0;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.0;
uniform float shimmer_strength : hint_range(0.0, 1.0) = 0.0;
uniform float shimmer_speed = 0.5;
uniform float shimmer_width : hint_range(0.02, 0.5) = 0.15;
uniform float sparkle_amount : hint_range(0.0, 1.0) = 0.0;

group_uniforms;
// Nhan cuong do (hover, keo, vua mua...). 1 = binh thuong.
uniform float boost : hint_range(0.0, 3.0) = 1.0;
// Lech thoi gian de cac unit khong nhap nhay cung nhip.
uniform float phase = 0.0;
// UV cua frame that trong texture: (x, y, w, h). OutlineHighlighter set.
uniform vec4 frame_rect = vec4(0.0, 0.0, 1.0, 1.0);

const vec2 DIRS[8] = vec2[8](
	vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0),
	vec2(1.0, 1.0), vec2(-1.0, 1.0), vec2(1.0, -1.0), vec2(-1.0, -1.0)
);

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

bool in_frame(vec2 uv, vec2 lo, vec2 hi) {
	return uv.x >= lo.x && uv.y >= lo.y && uv.x < hi.x && uv.y < hi.y;
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;              // 1 pixel sprite, tinh theo UV
	vec2 lo = frame_rect.xy;
	vec2 hi = frame_rect.xy + frame_rect.zw;
	float t = TIME + phase;

	// Pixel nay nam trong frame? (vung padded nam NGOAI frame = rong)
	float src_a = in_frame(UV, lo, hi) ? texture(TEXTURE, UV).a : 0.0;
	// Toa do theo frame (0..1) de gradient/shimmer giong ban cu
	vec2 fuv = clamp((UV - lo) / max(frame_rect.zw, vec2(0.0001)), vec2(0.0), vec2(1.0));

	// --- Vien: 8 huong x tung buoc; diem tap phai nam TRONG frame moi tinh ---
	float ring = 0.0;
	for (int r = 1; r <= thickness; r++) {
		for (int i = 0; i < 8; i++) {
			vec2 s = UV + DIRS[i] * px * float(r);
			if (in_frame(s, lo, hi)) {
				ring = max(ring, texture(TEXTURE, s).a);
			}
		}
	}
	float outline_a = ring * (1.0 - src_a);

	// --- Glow: 3 vong x 8 huong, chi chay khi can ---
	float glow_a = 0.0;
	if (glow_strength > 0.0) {
		for (int k = 1; k <= 3; k++) {
			float rad = glow_size * float(k) / 3.0 + float(thickness);
			float w = 1.0 - float(k - 1) / 3.0;
			float acc = 0.0;
			for (int i = 0; i < 8; i++) {
				vec2 s = UV + normalize(DIRS[i]) * px * rad;
				if (in_frame(s, lo, hi)) {
					acc += texture(TEXTURE, s).a;
				}
			}
			glow_a += acc / 8.0 * w;
		}
		glow_a = pow(clamp(glow_a * 0.55, 0.0, 1.0), 1.3) * glow_strength;
		glow_a *= (1.0 - src_a) * (1.0 - outline_a);
	}

	// --- Mau: gradient chay theo thoi gian + nhip tho ---
	float grad = 0.5 + 0.5 * sin(t * gradient_speed + (fuv.x + fuv.y) * gradient_scale * 6.2831);
	vec3 base = mix(color_a.rgb, color_b.rgb, grad * gradient_amount);
	float pulse = 1.0 + pulse_amount * sin(t * pulse_speed);
	vec3 oc = base * pulse;

	// Vet sang luot cheo qua vien (co khoang nghi giua cac lan luot)
	float coord = (fuv.x + fuv.y) * 0.5;
	float pos = mix(-0.4, 1.4, fract(t * shimmer_speed));
	float band = 1.0 - smoothstep(0.0, shimmer_width, abs(coord - pos));
	oc = mix(oc, vec3(1.0), band * shimmer_strength);

	// Lap lanh ngau nhien tren vien (o pixel sprite, truoc day la o pixel man hinh)
	vec2 cell = floor(UV / px);
	float h = hash12(cell + floor(t * 8.0) * 17.0);
	float sp = step(1.0 - sparkle_amount * 0.05, h);
	oc = mix(oc, vec3(1.0), sp);

	vec3 gc = mix(base, color_b.rgb, 0.35);

	outline_a = clamp(outline_a * boost, 0.0, 1.0);
	glow_a = clamp(glow_a * pulse * boost, 0.0, 1.0);

	// --- Ghep vien + glow. Sprite nhan vat do node Skin ve (node nay chi ve vien) ---
	float ba = outline_a + glow_a * (1.0 - outline_a);
	vec3 bc = (oc * outline_a + gc * glow_a * (1.0 - outline_a)) / max(ba, 0.00001);
	COLOR = vec4(bc, ba);
}
