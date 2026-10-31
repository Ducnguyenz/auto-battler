shader_type canvas_item;
// Overlay "lop giap" (shield) ve DE LEN thanh HP — dung chung quad 16x6 voi
// shader/unit_bar.gdshader nen chi phu 2 pixel HP (y1..2), khong che stamina/mana.
//
// INSTANCE_CUSTOM.x = ti le giap con lai (0..1). 0 = khong ve gi.
//
// Lop trang chay tu mep trai sang phai; khi giap bi tru, mep phai tut dan va
// lo ra thanh HP xanh ben duoi. Mep phai co 1 vach sang + vet shimmer chay de
// nhin ro day la 1 lop RIENG, khong phai HP.

uniform vec2 quad_px = vec2(16.0, 6.0);
// Mau lop giap: hoi xanh lanh de tach khoi HP xanh la va chu text trang.
uniform vec4 shield_fill : source_color = vec4(0.84, 0.92, 1.0, 1.0);
uniform vec4 shield_hi : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float shimmer_speed = 5.0;

varying float ratio;
varying float seed;

void vertex() {
	ratio = INSTANCE_CUSTOM.x;
	// Lech pha shimmer tung unit (on dinh theo INSTANCE_ID).
	seed = fract(float(INSTANCE_ID) * 0.6180339);
}

void fragment() {
	// QuadMesh uv.y = 0 o DAY -> lat de p.y = 0 la hang TREN (giong unit_bar).
	vec2 p = vec2(UV.x, 1.0 - UV.y) * quad_px;
	vec2 pi = floor(p);

	float x0 = 1.0;
	float x1 = quad_px.x - 1.0;
	float r = clamp(ratio, 0.0, 1.0);
	float w = mix(x0, x1, r);

	vec4 c = vec4(0.0);
	// Chi phu 2 pixel HP (y1..2), khong dung vien/stamina/mana.
	bool hp_row = p.y >= 1.0 && p.y < 3.0;
	if (hp_row && pi.x >= x0 && pi.x < w) {
		c = shield_fill;
		// Hang tren sang hon -> khoi giap co do day.
		if (pi.y < 2.0) {
			c = mix(shield_fill, shield_hi, 0.55);
		}
		// Vet shimmer: 1 pixel sang, chay tu trai sang phai theo tung buoc 7 px.
		float band = floor(TIME * shimmer_speed + seed * 8.0);
		if (mod(pi.x + band, 7.0) < 1.0) {
			c = shield_hi;
		}
		// Mep phai (dau lop giap) 2 px sang nhat de thay lop dang bi tru.
		if (pi.x >= w - 2.0) {
			c = shield_hi;
		}
	}
	COLOR = vec4(c.rgb, c.a);
}
