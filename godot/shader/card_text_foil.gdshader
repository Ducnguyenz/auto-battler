shader_type canvas_item;

// ============================================================================
// FOIL RIENG CHO CHU (ten tuong tren the) — gan len Label "Name" cua CardView.
// Tach khoi card_frame.gdshader de chu va nhan vat co foil rieng, khong de len nhau.
//
// Chi nhuom phan RUOT chu (mau sang); vien / bong chu (mau toi) giu nguyen -> luon doc duoc.
// Hieu ung: dai cau vong chay cheo qua chu (chia bac) + 1 tia sang quet qua dinh ky.
//
// Dung (trong CardView, xem huong dan di kem):
//   _name_mat = ShaderMaterial.new()
//   _name_mat.shader = preload("res://shader/card_text_foil.gdshader")
//   _name.material = _name_mat
// va moi lan dat foil / foil_style / phase / hover / mouse_uv / dim cho _mat thi dat luon cho _name_mat.
// ============================================================================

// Do manh 0..1 (dung chung gia tri `foil` cua the; 0 = chu thuong).
uniform float foil : hint_range(0.0, 1.0) = 0.0;
uniform int foil_style : hint_enum("Cau vong", "Cosmos", "Vang kim") = 0;
// Cung `phase` / `hover` / `mouse_uv` voi the de dai sang cua chu va the nghieng dong bo.
uniform float phase : hint_range(0.0, 1.0) = 0.0;
uniform float hover : hint_range(0.0, 1.0) = 0.0;
uniform vec2 mouse_uv = vec2(0.5, 0.5);
// Do manh toi da khi nhuom chu (de chu luon con doc duoc).
uniform float max_mix : hint_range(0.0, 1.0) = 0.65;
// 1 = the khong du tien -> tat foil cho chu (CardView dat dim).
uniform float dim : hint_range(0.0, 1.0) = 0.0;

vec3 pal(float t) {
	if (foil_style == 1) {
		return 0.5 + 0.5 * cos(6.283185 * (t * 0.65 + vec3(0.58, 0.74, 0.90)));
	} else if (foil_style == 2) {
		return mix(vec3(1.0, 0.66, 0.20), vec3(1.0, 0.96, 0.72), 0.5 + 0.5 * sin(6.283185 * t));
	}
	vec3 c = 0.5 + 0.5 * cos(6.283185 * (t + vec3(0.0, 0.33, 0.67)));
	return clamp((c - 0.5) * 1.35 + 0.5, 0.0, 1.0);
}

void fragment() {
	// COLOR = mau chu * texture font. Ruot chu sang, vien / bong toi.
	float lum = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	float is_fill = step(0.30, lum);

	float amt = sqrt(foil * (0.45 + 0.55 * hover)) * (1.0 - dim);
	if (amt > 0.0 && is_fill > 0.5) {
		// Toa do theo man hinh, bam luoi 2 px -> hat pixel-art.
		vec2 sp = floor(FRAGCOORD.xy / 2.0);
		vec2 auto_t = vec2(0.5 + 0.35 * sin(TIME * 0.55 + phase * 6.283185),
			0.5 + 0.25 * cos(TIME * 0.40 + phase * 6.283185));
		vec2 tl = mix(auto_t, mouse_uv, hover);

		float g = dot(sp, vec2(0.020, 0.012)) + (tl.x - 0.5) * 1.5 + (tl.y - 0.5) * 0.7 + phase;
		float bf = fract(g);
		float stripe = 1.0 - clamp(abs(bf - 0.5) * 2.2, 0.0, 1.0);
		stripe = floor(stripe * 3.0) / 3.0;
		vec3 rain = pal(floor(bf * 7.0) / 7.0);

		// Giu do sang goc cua chu -> chu van "day", khong bi nhat.
		vec3 tint = rain * (0.70 + 0.45 * lum);
		float k = amt * (0.30 + 0.70 * stripe) * max_mix;
		COLOR.rgb = mix(COLOR.rgb, tint, k);

		// Tia sang quet qua chu (khoang 3 giay 1 lan, hover thi nhanh hon).
		float sw = fract(sp.x * 0.012 + sp.y * 0.006 - TIME * (0.30 + 0.30 * hover) + phase);
		float glint = 1.0 - step(0.035, abs(sw - 0.5));
		COLOR.rgb += vec3(1.0, 0.96, 0.85) * glint * 0.35 * amt;
	}
}
