shader_type canvas_item;
// Ve 1 unit trong MultiMeshInstance2D: nhan vat + vien/glow — GIONG HET
// shader/sprite_outline.gdshader (cung thu thuat: tap texture quanh sprite, gioi
// han trong frame de khong lem mau sang frame ben canh), nhung:
//   - Doc texture tu ATLAS ghep luc chay (components/unit_mesh_atlas.gd) nen MOI
//     loai unit nam chung 1 MultiMesh -> 1 draw call + y-sort dung giua cac loai.
//   - Frame (cot, hang) + lat + bat/tat vien lay tu INSTANCE_CUSTOM -> moi
//     instance 1 trang thai rieng, khong can node rieng cho tung unit.
//
// Quad = 1 frame (16x24 pixel sheet) mo rong ra `pad` pixel moi ben (du cho
// vien + glow). Instance scale 2 -> 1 pixel sheet = 2 pixel man hinh (giong
// Skin cu: Unit scale 2 * Visuals 0.5 * Skin scale 2 = 2).
//
// INSTANCE_CUSTOM = (cot, band, co, phase)
//   co: bit 0 = lat nguoc, bit 1 = ve vien; cac bit cao (co / 4) = do chop do
//       (0..15) khi unit vua nhan sat thuong -> khong can them kenh du lieu.
//   phase: lech thoi gian de hieu ung vien (pulse/shimmer/sparkle) khong nhay
//          cung nhip giua cac unit.

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
// UV cua 1 frame trong atlas: (1/cols, 1/capacity). UnitField set tu UnitMeshAtlas.
uniform vec2 frame_uv_size = vec2(0.09090909, 0.0625);
// Vung dem quanh frame (UV) = outline_pad / kich thuoc atlas.
uniform vec2 pad_uv = vec2(0.022727273, 0.00952381);

group_uniforms colors;
uniform vec4 color_a : source_color = vec4(1.0);
uniform vec4 color_b : source_color = vec4(1.0);
// 0 = chi dung color_a, 1 = chay qua lai giua color_a va color_b
uniform float gradient_amount : hint_range(0.0, 1.0) = 0.0;
uniform float gradient_speed = 1.0;
uniform float gradient_scale : hint_range(0.0, 4.0) = 1.0;

group_uniforms outline;
// Do day vien, tinh bang PIXEL SPRITE.
uniform int thickness : hint_range(1, 8) = 1;

group_uniforms glow;
uniform float glow_strength : hint_range(0.0, 1.0) = 0.0;
uniform float glow_size : hint_range(1.0, 24.0) = 4.0;

group_uniforms fx;
uniform float pulse_speed = 2.0;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.0;
uniform float shimmer_strength : hint_range(0.0, 1.0) = 0.0;
uniform float shimmer_speed = 0.5;
uniform float shimmer_width : hint_range(0.02, 0.5) = 0.15;
uniform float sparkle_amount : hint_range(0.0, 1.0) = 0.0;

group_uniforms;
// Nhan cuong do (hover, keo). 1 = binh thuong.
uniform float boost : hint_range(0.0, 3.0) = 1.0;

varying vec4 inst;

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

void vertex() {
	inst = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 px = 1.0 / vec2(textureSize(atlas, 0));   // 1 pixel sheet, theo UV
	float flags = floor(inst.z);
	float low = mod(flags, 4.0);
	bool flip = mod(low, 2.0) >= 1.0;
	bool with_outline = low >= 2.0;
	// bit 2..5 cua `co` = do chop do 0..15 (BattleField ghi khi unit bi danh).
	float hurt = clamp(floor(flags / 4.0) / 15.0, 0.0, 1.0);

	// Vung cua frame nay trong atlas.
	vec2 lo = vec2(inst.x, inst.y) * frame_uv_size;
	vec2 hi = lo + frame_uv_size;

	// Quad UV (0..1) trai tren vung MO RONG; lat nguoc thi lat ca vung.
	// LUU Y: uv.y cua QuadMesh = 0 o DAY quad, con v = 0 cua atlas la hang TREN
	// cung -> phai lat y, neu khong unit bi lat nguoc (da kiem chung bang anh).
	vec2 q = UV;
	q.y = 1.0 - q.y;
	if (flip) {
		q.x = 1.0 - q.x;
	}
	vec2 auv = lo - pad_uv + q * (frame_uv_size + 2.0 * pad_uv);

	// Diem ngoai frame (vung dem, hoac lech sang frame/band ben canh) = trong.
	vec4 tex = texture(atlas, auv);
	float src_a = tex.a * (in_frame(auv, lo, hi) ? 1.0 : 0.0);
	vec3 src_rgb = tex.rgb;

	float ba = src_a;
	vec3 bc = src_rgb;

	if (with_outline) {
		float t = TIME + inst.w;
		// Toa do theo frame (0..1) de gradient/shimmer giong ban Sprite cu.
		vec2 fuv = clamp((auv - lo) / max(frame_uv_size, vec2(0.0001)), vec2(0.0), vec2(1.0));

		// --- Vien: 8 huong x tung buoc; diem tap phai nam TRONG frame moi tinh ---
		float ring = 0.0;
		for (int r = 1; r <= thickness; r++) {
			for (int i = 0; i < 8; i++) {
				vec2 s = auv + DIRS[i] * px * float(r);
				if (in_frame(s, lo, hi)) {
					ring = max(ring, texture(atlas, s).a);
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
					vec2 s = auv + normalize(DIRS[i]) * px * rad;
					if (in_frame(s, lo, hi)) {
						acc += texture(atlas, s).a;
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

		// Vet sang luot cheo qua vien
		float coord = (fuv.x + fuv.y) * 0.5;
		float pos = mix(-0.4, 1.4, fract(t * shimmer_speed));
		float band = 1.0 - smoothstep(0.0, shimmer_width, abs(coord - pos));
		oc = mix(oc, vec3(1.0), band * shimmer_strength);

		// Lap lanh ngau nhien tren vien (o pixel sheet)
		vec2 cell = floor(auv / px);
		float h = hash12(cell + floor(t * 8.0) * 17.0);
		float sp = step(1.0 - sparkle_amount * 0.05, h);
		oc = mix(oc, vec3(1.0), sp);

		vec3 gc = mix(base, color_b.rgb, 0.35);

		outline_a = clamp(outline_a * boost, 0.0, 1.0);
		glow_a = clamp(glow_a * pulse * boost, 0.0, 1.0);

		// --- Ghep: vien nam SAU nhan vat (giong Sprite "Outline" show_behind_parent) ---
		float oa = outline_a + glow_a * (1.0 - outline_a);
		vec3 occ = (oc * outline_a + gc * glow_a * (1.0 - outline_a)) / max(oa, 0.00001);
		ba = oa + src_a * (1.0 - oa);
		bc = (occ * oa + src_rgb * src_a * (1.0 - oa)) / max(ba, 0.00001);
	}

	// Chop do nhe khi vua an don: chi nhuom phan da ve (khong lam sang nen trong).
	bc = mix(bc, vec3(1.0, 0.16, 0.12), hurt * 0.45);

	COLOR = vec4(bc, ba);
}
