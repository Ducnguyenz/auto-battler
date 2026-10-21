shader_type canvas_item;
// Thanh HP + stamina + mana cua unit, ve bang 1 quad 16x6 pixel sheet
// (= 32x12 pixel man hinh o instance scale 2). KICH THUOC KHONG DOI.
//
// Layout dung 1 vien chu nhat 1 px bao quanh, ben trong rong 4 px:
//   y0      : vien tren
//   y1..2   : HP      (2 px)
//   y3      : stamina (1 px)
//   y4      : mana    (1 px)
//   y5      : vien duoi
//   x0 / x15: vien trai / phai, long trong x1..14.
//
// INSTANCE_CUSTOM = (ti le hp 0..1, ti le mana 0..1, ti le stamina 0..1,
//                    tier da chuan hoa 0..1: tier 1..4 -> 0, 1/3, 2/3, 1)
//
// VIEN 1 PX CO HIEU UNG THEO CAP (chi 40 pixel vien, khong them pixel nao):
//   Dong      : vat lieu am, vat vat sang (tren/trai) - toi (duoi/phai), nhap nhay hiem
//   Bac       : kim loai lanh, 1 tia sang chay vong quanh vien
//   Vang      : hat "chuoi" + 2 tia sang doi xung + dinh goc lap lanh
//   Kim cuong : cau vong chay doc vien + tia sang trang rong + sao nhap nhay
// Moi unit lech pha rieng (theo INSTANCE_ID) nen cac thanh khong sang cung luc.

// Nen nau dam (#2a120e) de phan trong/empty cua thanh khong bi nhat.
uniform vec4 bar_bg : source_color = vec4(0.164706, 0.070588, 0.054902, 1.0);
uniform vec4 hp_fill : source_color = vec4(0.0, 0.733333, 0.313726, 1.0);
uniform vec4 mp_fill : source_color = vec4(0.0, 0.654902, 0.937255, 1.0);
uniform vec4 stamina_fill : source_color = vec4(1.0, 0.839216, 0.258824, 1.0);
// Dong sam (#84451c), dam hon mau dong cu (#b87333).
uniform vec4 tier1_border : source_color = vec4(0.517647, 0.270588, 0.109804, 1.0);
uniform vec4 tier2_border : source_color = vec4(0.79, 0.79, 0.82, 1.0);
uniform vec4 tier3_border : source_color = vec4(1.0, 0.82, 0.29, 1.0);
uniform vec4 tier4_border : source_color = vec4(0.50, 0.91, 1.0, 1.0);

group_uniforms layout;
uniform vec2 quad_px = vec2(16.0, 6.0);

group_uniforms border_fx;
// 0 = tat hieu ung vien (chi con vat vat tinh), 1 = binh thuong.
uniform float fx_amount : hint_range(0.0, 1.0) = 1.0;
// Toc do tia sang (vong / giay).
uniform float glint_speed : hint_range(0.0, 1.0) = 0.30;

varying vec4 inst;
varying float seed;

void vertex() {
	inst = INSTANCE_CUSTOM;
	// Pha rieng tung unit (on dinh, khong nhay khi unit di chuyen).
	seed = fract(float(INSTANCE_ID) * 0.6180339);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec3 prism(float t) {
	return 0.5 + 0.5 * cos(6.2831853 * (t + vec3(0.0, 0.33, 0.67)));
}

// Khoang cach tren chu vi vong kin (di vong qua 0).
float wrap_dist(float a, float b, float L) {
	float d = abs(a - b);
	return min(d, L - d);
}

// Tia sang: dinh o `centre`, rong `w` pixel, chia 3 bac -> pixel-art (khong mo).
float glint(float s, float centre, float w, float L) {
	float g = clamp(1.0 - wrap_dist(s, centre, L) / w, 0.0, 1.0);
	return floor(g * 3.0 + 0.5) / 3.0;
}

void fragment() {
	// QuadMesh: uv.y = 0 o DAY quad -> lat lai de p.y = 0 la hang TREN cung.
	vec2 p = vec2(UV.x, 1.0 - UV.y) * quad_px;
	vec2 pi = floor(p);
	float W = quad_px.x;
	float H = quad_px.y;

	// Giai ma tier 1..4 tu alpha da chuan hoa (0, 1/3, 2/3, 1).
	float tier = clamp(floor(inst.w * 3.0 + 0.5), 0.0, 3.0);
	vec4 border = tier1_border;
	if (tier >= 3.0) {
		border = tier4_border;
	} else if (tier >= 2.0) {
		border = tier3_border;
	} else if (tier >= 1.0) {
		border = tier2_border;
	}

	// Vien ngoai 1 px bao quanh ca thanh; trong long la nen toi.
	vec4 c = bar_bg;
	bool outer = p.x < 1.0 || p.x >= W - 1.0 || p.y < 1.0 || p.y >= H - 1.0;
	if (outer) {
		// ---- Vi tri pixel doc chu vi (0..39), chieu kim dong ho tu goc tren-trai.
		float s;
		if (pi.y < 1.0) {
			s = pi.x;
		} else if (pi.x >= W - 1.0) {
			s = (W - 1.0) + pi.y;
		} else if (pi.y >= H - 1.0) {
			s = (W - 1.0) + (H - 1.0) + (W - 1.0 - pi.x);
		} else {
			s = 2.0 * (W - 1.0) + (H - 1.0) + (H - 1.0 - pi.y);
		}
		float L = 2.0 * (W - 1.0) + 2.0 * (H - 1.0);

		// ---- Vat vat: tren/trai sang, duoi/phai toi (goc TL sang nhat, goc BR toi nhat).
		float side = 0.0;
		if (pi.y < 1.0 || pi.x < 1.0) {
			side += 1.0;
		}
		if (pi.y >= H - 1.0 || pi.x >= W - 1.0) {
			side -= 1.0;
		}
		vec3 bc = border.rgb;
		vec3 col = min(bc * (1.0 + 0.20 * side), vec3(1.0));
		vec3 hi = mix(bc, vec3(1.0), 0.55);
		vec3 spark = mix(bc, vec3(1.0), 0.92);

		float t = TIME;
		float ph = seed * L;
		float fx = fx_amount;

		if (tier < 0.5) {
			// ===== DONG: ham am, thinh thoang 1 pixel bat sang (nhu lua than).
			float slot = floor(t * 1.2 + seed * 9.0);
			float h = hash21(vec2(s, slot));
			float on = step(0.955, h);
			col = mix(col, hi, on * 0.85 * fx);
		} else if (tier < 1.5) {
			// ===== BAC: kim loai lanh, 1 tia sang chay vong quanh.
			col = mix(col, vec3(0.62, 0.70, 0.82), 0.12 * (1.0 + side * 0.5));
			float gpos = mod(t * glint_speed * L + ph, L);
			float g = glint(s, gpos, 3.2, L);
			col = mix(col, hi, g * 0.55 * fx);
			col = mix(col, spark, step(0.99, g) * 0.9 * fx);
		} else if (tier < 2.5) {
			// ===== VANG: hat chuoi (cu 3 pixel 1 hat sang), 2 tia sang doi xung.
			float bead = step(2.5, mod(s, 3.0));
			col = mix(col, hi, bead * 0.30);
			float gpos = mod(t * glint_speed * 1.25 * L + ph, L);
			float g = max(glint(s, gpos, 3.8, L), glint(s, gpos + L * 0.5, 3.8, L));
			col = mix(col, hi, g * 0.60 * fx);
			col = mix(col, spark, step(0.99, g) * 0.95 * fx);
			// Dinh goc nhap nhay (4 goc lech pha).
			vec2 cp = min(pi, vec2(W - 1.0, H - 1.0) - pi);
			float corner = step(cp.x + cp.y, 0.5);
			float pulse = step(0.5, sin(t * 3.0 + seed * 6.2831 + pi.x * 0.5 + pi.y));
			col = mix(col, spark, corner * pulse * 0.8 * fx);
		} else {
			// ===== KIM CUONG: cau vong chay doc vien, tia sang trang, sao nhap nhay.
			vec3 pr = prism(s / L * 1.5 - t * 0.35 + seed);
			col = mix(col, mix(pr, vec3(1.0), 0.18), (0.50 + 0.10 * side) * fx + 0.18 * (1.0 - fx));
			float gpos = mod(t * glint_speed * 1.5 * L + ph, L);
			float g = glint(s, gpos, 4.5, L);
			col = mix(col, vec3(1.0), g * 0.85 * fx);
			float slot = floor(t * 3.0 + seed * 11.0);
			float h = hash21(vec2(s * 1.37, slot));
			col = mix(col, vec3(1.0), step(0.93, h) * 0.9 * fx);
		}
		c = vec4(col, 1.0);
	} else {
		// Long trong: x1..14, chia 4 hang theo dung thu tu HP/stamina/mana.
		float x0 = 1.0;
		float x1 = W - 1.0;
		if (p.y < 3.0) {
			// 2 px HP.
			float fx = x0 + (x1 - x0) * clamp(inst.x, 0.0, 1.0);
			if (p.x < fx) {
				c = hp_fill;
			}
		} else if (p.y < 4.0) {
			// 1 px stamina.
			float fx = x0 + (x1 - x0) * clamp(inst.z, 0.0, 1.0);
			if (p.x < fx) {
				c = stamina_fill;
			}
		} else {
			// 1 px mana.
			float fx = x0 + (x1 - x0) * clamp(inst.y, 0.0, 1.0);
			if (p.x < fx) {
				c = mp_fill;
			}
		}
	}
	COLOR = vec4(c.rgb, 1.0);
}
