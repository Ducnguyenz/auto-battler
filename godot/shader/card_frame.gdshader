shader_type canvas_item;
render_mode unshaded;

// ============================================================================
// THE UNIT (shop card) — kieu TFT/ep8: PHANG, VUONG GOC, foil nhe theo do hiem.
// 1 the = 1 ColorRect = 1 draw call; chu (ten / gia / 2 dong toc he) la Label.
//
// Bo cuc:
//   +--------------------------+  <- vien mau = do hiem (border px)
//   | toc he 1                 |
//   | toc he 2        SPRITE   |  <- sprite x3, dat sat mep phai the
//   |==========================|  <- dai ten + gia (strip_h px)
//   | Name             2 [coin]|
//   +--------------------------+
//
// Toa do: ART PIXEL = px man hinh (pixel = 1) -> vien/sprite khong bi nhoe.
// ============================================================================

group_uniforms geometry;
uniform vec2 card_px = vec2(184.0, 116.0);
uniform float pixel : hint_range(1.0, 4.0, 1.0) = 1.0;
// Do day vien ngoai (px man hinh).
uniform float border = 4.0;
// Chieu cao dai ten + gia (px man hinh).
uniform float strip_h = 36.0;

group_uniforms colors;
uniform vec4 border_color : source_color = vec4(0.07, 0.29, 0.18, 1.0);
// Nen than the = rarity toi di (CardView truyen vao).
uniform vec4 body_color : source_color = vec4(0.01, 0.04, 0.03, 1.0);
// Dai ten + gia = rarity toi vua.
uniform vec4 strip_color : source_color = vec4(0.03, 0.12, 0.07, 1.0);
uniform vec4 empty_border : source_color = vec4(0.12, 0.15, 0.20, 1.0);
uniform vec4 empty_body : source_color = vec4(0.04, 0.06, 0.09, 1.0);

group_uniforms portrait;
uniform sampler2D sheet : source_color, filter_nearest, repeat_disable;
uniform bool sprite_on = true;
uniform vec4 uv_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec2 frame_px = vec2(16.0, 24.0);
// O dat sprite (px man hinh): CardView canh SAT PHAI the.
uniform vec4 sprite_rect = vec4(128.0, 4.0, 48.0, 72.0);
// Do phong sprite: so art px cho 1 px texture (3 = sprite x3).
uniform float sprite_scale : hint_range(1.0, 4.0, 1.0) = 3.0;

group_uniforms icon;
uniform sampler2D icon_tex : source_color, filter_nearest, repeat_disable;
uniform vec4 icon_rect = vec4(158.0, 86.0, 16.0, 16.0);
uniform bool icon_on = true;

group_uniforms state;
uniform float hover : hint_range(0.0, 1.0) = 0.0;
uniform float dim : hint_range(0.0, 1.0) = 0.0;
uniform float empty = 0.0;

group_uniforms foil;
// Do manh holo 0..1 (0 = the thuong). CardView dat theo do hiem.
uniform float foil : hint_range(0.0, 1.0) = 0.0;
// Do lap lanh (0 = khong sao). CardView dat theo tier: uncommon 0, rare thap, legendary 1.
uniform float foil_sparkle : hint_range(0.0, 1.0) = 0.0;
// Pham vi foil: 0 = chi sprite, 1 = o chan dung, 2 = ca the (ca vien).
uniform int foil_area : hint_enum("Sprite", "Chan dung", "Ca the") = 1;
// Huong dai sang (radian).
uniform float foil_angle : hint_range(0.0, 3.1416) = 0.9;
// Do "to" cua hat foil (px man hinh). 2 = dither/sparkle 2x2 px nhu shader goc.
uniform float foil_pixel : hint_range(1.0, 4.0, 1.0) = 2.0;
// Vi tri chuot 0..1 (CardView da lam muot). Khi khong hover the tu nghieng nhe.
uniform vec2 mouse_uv = vec2(0.5, 0.5);
// Lech pha de 5 the khong sang cung luc.
uniform float phase : hint_range(0.0, 1.0) = 0.0;

// ---------------------------------------------------------------------------
// Hieu ung foil lay tu card_frame (1).gdshader (giu nguyen phan holo, bo bo cuc).
// ---------------------------------------------------------------------------
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Ma tran Bayer 4x4 -> dither pixel-art (nguong 0..1).
float bayer2(vec2 a) {
	a = floor(mod(a, 2.0));
	return mod(a.x * 2.0 + a.y * 3.0, 4.0);
}
float bayer4(vec2 a) {
	return (bayer2(a) * 4.0 + bayer2(floor(a * 0.5)) + 0.5) / 16.0;
}

// Bang mau cau vong holo.
vec3 holo(float t) {
	return 0.5 + 0.5 * cos(6.283185 * (t + vec3(0.0, 0.33, 0.67)));
}

void fragment() {
	// --- Toa do ART PIXEL (pixel = 1 -> 1:1)
	vec2 n = max(floor(card_px / pixel), vec2(16.0));
	vec2 p = floor(UV * n);
	vec2 e = min(p, n - 1.0 - p);
	float d = min(e.x, e.y);
	float lw = max(floor(border / pixel), 1.0);
	float sh = max(floor(strip_h / pixel), 1.0);
	float strip_top = n.y - lw - sh;
	float portrait_mask = step(lw, d) * (1.0 - step(strip_top, p.y));
	float card_mask = step(0.0, d);

	if (d < 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec3 col;
		float sprite_mask = 0.0;

		if (d < lw) {
			// --- Vien ngoai: mau do hiem, hover sang len
			vec3 bc = mix(border_color.rgb, empty_border.rgb, empty);
			col = mix(bc, vec3(1.0), hover * 0.35 * (1.0 - empty));
		} else {
			vec3 body = mix(body_color.rgb, empty_body.rgb, empty);
			vec3 strip = mix(strip_color.rgb, empty_body.rgb, empty);
			col = body;

			if (p.y >= strip_top) {
				// --- Dai ten + gia
				col = strip;
			} else {
				// --- O chan dung: sprite dat SAT PHAI the (sprite_rect)
				vec2 ssz = sprite_rect.zw;
				vec2 sp = p - floor(sprite_rect.xy / pixel);
				float in_sprite = step(0.0, sp.x) * step(0.0, sp.y)
					* (1.0 - step(ssz.x, sp.x)) * (1.0 - step(ssz.y, sp.y))
					* step(0.5, 1.0 - empty) * float(sprite_on);
				vec2 cell = floor(sp / max(sprite_scale, 1.0));
				vec2 fuv = cell / frame_px;
				vec4 art = texture(sheet,
					uv_rect.xy + fuv * uv_rect.zw + uv_rect.zw / (frame_px * 2.0));
				sprite_mask = in_sprite * step(0.5, art.a);
				col = mix(col, art.rgb, sprite_mask);
			}

			// --- Icon dong vang (goc phai dai ten)
			if (icon_on) {
				vec2 ip = p - floor(icon_rect.xy);
				float iin = step(0.0, ip.x) * step(0.0, ip.y)
					* (1.0 - step(icon_rect.z, ip.x))
					* (1.0 - step(icon_rect.w, ip.y));
				vec4 ic = texture(icon_tex, (floor(ip) + 0.5) / icon_rect.zw);
				col = mix(col, ic.rgb, iin * step(0.5, ic.a));
			}
		}

		// ================= FOIL =================
		float fmask = sprite_mask;
		if (foil_area == 1) {
			fmask = portrait_mask;
		} else if (foil_area == 2) {
			fmask = card_mask;
		}
		float fi = foil * (0.45 + 0.55 * hover) * fmask * (1.0 - empty);
		// Hat foil to hon 1 px de giong shader goc (pixel = 2).
		float fp = max(foil_pixel, 1.0);
		vec2 fq = floor(p / fp);
		vec2 fn = max(floor(n / fp), vec2(8.0));

		if (fi > 0.0) {
			// Goc "nghieng the": hover theo chuot, nghi thi tu troi nhe.
			vec2 auto_t = vec2(0.5 + 0.35 * sin(TIME * 0.55 + phase * 6.283185),
				0.5 + 0.25 * cos(TIME * 0.40 + phase * 6.283185));
			vec2 tl = mix(auto_t, mouse_uv, hover);

			vec2 qn = fq / fn;
			float diag = dot(qn, vec2(cos(foil_angle), sin(foil_angle)));
			float tpos = diag * 1.5 + (tl.x - 0.5) * 1.4
				+ (tl.y - 0.5) * 0.7 + phase;
			float bf = fract(tpos);
			// stripe = 1 o giua dai, 0 o ria -> dai holo co "loi" sang
			float stripe = 1.0 - clamp(abs(bf - 0.5) * 3.0, 0.0, 1.0);
			// Cau vong chia 8 bac (banding pixel-art, khong muot)
			vec3 rain = holo(floor(bf * 8.0) / 8.0 + 0.05);

			// (a) Phu mau kim loai bang dither Bayer
			float on = step(bayer4(fq), fi * (0.30 + 0.90 * stripe));
			col = mix(col, clamp(col * 0.55 + rain * 0.60, 0.0, 1.0), on * 0.75);

			// (b) Van cheo mat kim loai, chi lo trong dai sang
			float hatch = 1.0 - step(1.0, mod(fq.x - fq.y, 4.0));
			col += rain * hatch * stripe * 0.10 * fi;

			// (c) Lap lanh: o 4x4, ngoi sao nhay khi dai sang quet qua.
			vec2 cid = floor(fq / 4.0);
			vec2 lc = fq - cid * 4.0;
			float h = hash21(cid + phase * 17.0);
			vec2 sc = vec2(1.0 + floor(fract(h * 3.7) * 2.0),
				1.0 + floor(fract(h * 7.13) * 2.0));
			vec2 dd = abs(lc - sc);
			float l1 = dd.x + dd.y;
			float tw = fract(TIME * (0.35 + h * 0.5) + h * 9.0);
			float live = step(0.5, h) * (1.0 - step(0.22, tw));
			float peak = 1.0 - step(0.10, tw);
			float core = 1.0 - step(0.5, l1);
			float arms = 1.0 - step(1.5, l1);
			float spark = mix(core, arms, peak) * live * step(0.25, stripe);
			float spark_a = clamp(fi * 3.0, 0.0, 1.0) * foil_sparkle;
			col = mix(col, mix(rain, vec3(1.0), 0.7), spark * spark_a);
		}

		// ================= HOVER: tia sang quet cheo (dither) =================
		float sv = fq.x / fn.x * 0.75 + fq.y / fn.y * 0.25;
		float band = abs(fract(sv - TIME * 0.30 + phase) - 0.5);
		float gi = clamp(1.0 - band / 0.06, 0.0, 1.0);
		float g_on = step(bayer4(fq), gi * 1.2) * card_mask * (1.0 - empty);
		col += vec3(1.0, 0.95, 0.85) * 0.20 * g_on * hover;
		col *= 1.0 + 0.05 * hover;

		// ================= KHONG DU TIEN: xam + toi =================
		float dim_eff = dim * (1.0 - empty);
		float lum = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(col, vec3(lum) * 0.55, dim_eff * 0.85);

		COLOR = vec4(col, 1.0);
	}
}
