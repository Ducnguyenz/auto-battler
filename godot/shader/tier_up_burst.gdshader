shader_type canvas_item;
render_mode blend_add;
// Hieu ung tang bac cho unit (CombineBurst) — v2.
// 1 quad trong suot, 1 draw call, khong doc texture / screen_texture.
// Moi thu tinh theo LUOI PIXEL (don vi o = pixel_size), mau chia bac -> pixel-art sac net.
//
// 4 cap, MOI CAP CO "CHU KY" RIENG de nhin la biet ngay cap may (kieu TFT):
//   1 DONG      : no ember ngan — vong don + 10 tia lua bay len, tam ngan
//   2 BAC       : nang cap lanh — vong doi + sao 4 canh (cross flare) + tia cheo + lap lanh
//   3 VANG      : bung sang — song xung kich + 12 tia mat troi xoay + TRU SANG + dong xu bay len
//   4 KIM CUONG : hoanh trang — song hinh thoi + vong tron TACH MAU (RGB) + 16 tia cau vong
//                 + sao 8 canh + tru lang kinh + manh kim cuong bay + lap lanh
//
// Chuoi gop (vd 2 con 2 sao co san + mua 3 con 1 sao): UnitCombiner choi tung cap NOI TIEP
// (cap 2 truoc, cap 3 sau). Muon 2 hieu ung chong nhau khong giong het nhau, dat `seed` khac nhau.
//
// Goi tu CombineBurst: set progress 0..1, tier 1..4, accent theo tier (giu nguyen nhu cu).

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float tier : hint_range(1.0, 4.0) = 2.0;
uniform vec4 accent : source_color = vec4(0.72, 0.45, 0.20, 1.0);
uniform vec2 resolution = vec2(96.0, 112.0);
uniform float pixel_size : hint_range(1.0, 8.0) = 2.0;
uniform float intensity : hint_range(0.0, 2.0) = 1.0;

group_uniforms optional;
// Doi seed -> hat / lap lanh moc cho khac (2 hieu ung chong nhau khong trung lap).
uniform float seed : hint_range(0.0, 64.0) = 0.0;
// 0 = tat tru sang o cap 3-4.
uniform float pillar_on : hint_range(0.0, 1.0) = 1.0;
uniform float rotation_speed : hint_range(0.0, 3.0) = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Luong tu hoa x (0..1) thanh n bac.
float band(float x, float n) {
	return floor(clamp(x, 0.0, 1.0) * n + 0.5) / n;
}

vec3 prism(float t) {
	return 0.5 + 0.5 * cos(TAU * (t + vec3(0.0, 0.33, 0.67)));
}

// Bang mau 3 diem: toi -> giua -> sang.
vec3 ramp(float v, vec3 lo, vec3 mid, vec3 hi) {
	v = clamp(v, 0.0, 1.0);
	return v < 0.5 ? mix(lo, mid, v * 2.0) : mix(mid, hi, v * 2.0 - 1.0);
}

// Vong tron / hinh thoi dang vanh, 3 bac sang (giua dam, ria nhat).
float ring(float r, float rr, float w) {
	return band(1.0 - abs(r - rr) / w, 3.0);
}

// Tia sang thon dan ve 2 dau. along/across = toa do doc / ngang tia, len = chieu dai,
// thick = do day theo pixel, pxu = kich thuoc 1 pixel (don vi chuan hoa).
float beam(float along, float across, float len, float thick, float pxu) {
	float tape = 1.0 - clamp(abs(along) / max(len, 0.0001), 0.0, 1.0);
	float w = pxu * (0.4 + thick * tape);
	return step(abs(across), w) * step(abs(along), len) * band(tape * 1.6, 3.0);
}

// Hat vuong pixel bay ra, moi hat song lau khac nhau. gravity > 0 roi xuong, rise bay len.
float sparks(vec2 p, float t, int count, float sd, float r0, float r1,
		float gravity, float rise, float size_px, float pxu) {
	float acc = 0.0;
	for (int i = 0; i < 14; i++) {
		if (i >= count) {
			break;
		}
		float fi = float(i);
		float h = hash21(vec2(fi, sd));
		float a = fi * 2.399963 + sd * 0.73 + 0.6 * sin(fi * 1.7 + t * 3.0);
		float life = 0.55 + 0.45 * h;
		float tt = clamp(t / life, 0.0, 1.0);
		float rad = mix(r0, r1, 1.0 - pow(1.0 - tt, 2.0)) * (0.75 + 0.5 * h);
		vec2 sp = vec2(cos(a), sin(a)) * rad + vec2(0.0, -rise * tt + gravity * tt * tt);
		vec2 d = abs(p - sp);
		float m = max(d.x, d.y);
		float head = step(m, pxu * size_px * 0.5);
		float halo = step(m, pxu * size_px);
		acc += (head + halo * 0.35) * (1.0 - tt) * step(t, life);
	}
	return acc;
}

// Lap lanh: o 4x4, moi o 1 hat; luc dinh nhap nhay thanh dau cong. c = toa do o (pixel).
float glitter(vec2 c, float t, float r, float rmin, float rmax, float sd) {
	vec2 gc = floor(c / 4.0);
	vec2 lc = c - gc * 4.0;
	float h = hash21(gc + sd);
	float tw = fract(h * 9.0 + t * 2.5);
	float live = step(0.70, h) * (1.0 - step(0.30, tw));
	vec2 dd = abs(lc - vec2(1.0 + floor(fract(h * 3.7) * 2.0), 1.0 + floor(fract(h * 5.3) * 2.0)));
	float l1 = dd.x + dd.y;
	float peak = 1.0 - step(0.12, tw);
	float shape = mix(1.0 - step(0.5, l1), 1.0 - step(1.5, l1), peak);
	float zone = step(rmin, r) * (1.0 - step(rmax, r));
	return shape * live * zone;
}

void fragment() {
	float t = clamp(progress, 0.0, 1.0);
	float ease = 1.0 - pow(1.0 - t, 3.0);
	float quick = 1.0 - pow(1.0 - t, 6.0);
	float fade = pow(1.0 - t, 1.1);

	// ---- Luoi pixel: c = toa do o, (0,0) = o giua quad.
	float px = max(pixel_size, 1.0);
	vec2 cells = max(floor(resolution / px), vec2(2.0));
	vec2 c = floor(UV * cells) - floor(cells * 0.5);
	float pxu = 1.0 / cells.y;               // 1 pixel theo don vi chuan hoa (cao quad = 1)
	vec2 p = c * pxu;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float ti = clamp(tier, 1.0, 4.0);
	float rot = rotation_speed;

	// Mo dan o mep quad de hieu ung khong bi cat cung.
	vec2 pe = (c + 0.5) * pxu;
	float m = max(abs(pe.x) / (0.5 * cells.x * pxu), abs(pe.y) / 0.5);
	float edge = band(1.0 - smoothstep(0.78, 1.0, m), 4.0);

	// ---- Thanh phan chung: chop sang tam
	float flash = step(r, 0.16 * (1.0 - clamp(t * 4.0, 0.0, 1.0)));
	float core = band(exp(-dot(p, p) * 60.0) * pow(1.0 - t, 2.6), 4.0);

	vec3 col = vec3(0.0);

	if (ti < 1.5) {
		// ================= 1. DONG: ember pop =================
		float rr = mix(0.04, 0.34, ease);
		float rg = ring(r, rr, mix(0.030, 0.012, t)) * fade;
		float rg2 = ring(r, rr * 0.62, 0.012) * fade * 0.5;
		float emb = sparks(p, t, 10, ti + seed, 0.06, 0.34, 0.16, 0.10, 2.0, pxu);
		float v = flash + core * 0.9 + rg * 0.85 + rg2 * 0.5 + emb;
		col = ramp(v, accent.rgb * 0.55, accent.rgb * 1.15, vec3(1.0, 0.86, 0.58)) * step(0.04, v);
	} else if (ti < 2.5) {
		// ================= 2. BAC: sao 4 canh lanh =================
		float rr = mix(0.05, 0.40, ease);
		float rg = ring(r, rr, mix(0.026, 0.010, t)) * fade;
		float rg2 = ring(r, rr * 0.70, 0.010) * fade * 0.7;
		float len = mix(0.06, 0.38, quick);
		float star = beam(p.x, p.y, len, 0.9, pxu) + beam(p.y, p.x, len * 0.85, 0.9, pxu);
		vec2 pd = vec2(p.x + p.y, p.x - p.y) * 0.70711;
		star += 0.7 * (beam(pd.x, pd.y, len * 0.55, 0.5, pxu) + beam(pd.y, pd.x, len * 0.55, 0.5, pxu));
		star *= 1.0 - t;
		float gl = glitter(c, t, r, 0.08, 0.40, ti + seed) * fade * 2.0;
		float v = flash + core + rg * 0.95 + rg2 * 0.8 + star * 0.95 + gl;
		col = ramp(v, accent.rgb * 0.45, accent.rgb * 1.05, vec3(0.90, 0.97, 1.0)) * step(0.04, v);
	} else if (ti < 3.5) {
		// ================= 3. VANG: bung sang + tru sang =================
		float rr = mix(0.05, 0.46, ease);
		float rg = ring(r, rr, mix(0.034, 0.012, t)) * fade;
		float t2 = clamp((t - 0.12) / 0.88, 0.0, 1.0);
		float rg2 = ring(r, mix(0.04, 0.38, 1.0 - pow(1.0 - t2, 3.0)), 0.012) * (1.0 - t2) * step(0.12, t);

		// 12 tia mat troi xoay cham
		float rays = band(pow(max(cos(ang * 12.0 + t * 1.4 * rot), 0.0), 6.0), 3.0);
		rays *= band(smoothstep(0.08, 0.20, r) * (1.0 - smoothstep(0.34, 0.50, r)), 3.0) * fade;

		// Tru sang vuon len tren (y am = phia tren), cuon vach len
		float up = -p.y;
		float hn = clamp(up / 0.5, 0.0, 1.0);
		float pw = mix(0.060, 0.012, hn);
		float pill = step(abs(p.x), pw) * step(-0.06, up) * band(1.0 - hn, 3.0);
		pill *= quick * (1.0 - smoothstep(0.35, 0.80, t)) * pillar_on;
		pill *= 0.55 + 0.45 * step(0.5, fract(up / pxu * 0.25 - t * 6.0));

		float vb = beam(p.y, p.x, mix(0.10, 0.46, quick), 1.2, pxu) * (1.0 - t);
		float hb = beam(p.x, p.y, mix(0.08, 0.30, quick), 0.8, pxu) * (1.0 - t);
		float coins = sparks(p, t, 12, 3.0 + seed, 0.05, 0.36, 0.0, 0.22, 2.0, pxu);

		float v = flash + core + rg + rg2 * 0.6 + rays * 0.8 + pill * 0.9 + (vb + hb) * 0.9 + coins;
		col = ramp(v, vec3(0.55, 0.30, 0.05), accent.rgb, vec3(1.0, 0.97, 0.80)) * step(0.04, v);
	} else {
		// ================= 4. KIM CUONG: hoanh trang lang kinh =================
		// Song hinh thoi (L1) 2 lop
		float l1 = abs(p.x) + abs(p.y);
		float dr = mix(0.05, 0.52, ease);
		float dia = ring(l1, dr, mix(0.034, 0.012, t)) * fade;
		float dia2 = ring(l1, dr * 0.58, 0.012) * fade * 0.7;

		// Vong tron TACH MAU: 3 vong R,G,B lech nhau 1 chut -> vien cau vong
		float cr = mix(0.05, 0.44, ease);
		vec3 chroma = vec3(ring(r, cr - 0.014, 0.012),
			ring(r, cr, 0.012), ring(r, cr + 0.014, 0.012)) * fade;

		// 16 tia, mau theo goc
		float rays = band(pow(max(cos(ang * 16.0 - t * 0.8 * rot), 0.0), 10.0), 3.0);
		rays *= band(smoothstep(0.08, 0.20, r) * (1.0 - smoothstep(0.36, 0.52, r)), 3.0) * fade;
		vec3 rayc = prism(ang / TAU + t * 0.4);

		// Sao 8 canh
		float len = mix(0.08, 0.42, quick);
		float star = beam(p.x, p.y, len, 1.1, pxu) + beam(p.y, p.x, len * 0.9, 1.1, pxu);
		vec2 pd = vec2(p.x + p.y, p.x - p.y) * 0.70711;
		star += 0.8 * (beam(pd.x, pd.y, len * 0.6, 0.7, pxu) + beam(pd.y, pd.x, len * 0.6, 0.7, pxu));
		star *= 1.0 - t;

		// Tru lang kinh: mau cuon theo do cao
		float up = -p.y;
		float hn = clamp(up / 0.5, 0.0, 1.0);
		float pw = mix(0.085, 0.016, hn);
		float pill = step(abs(p.x), pw) * step(-0.06, up) * band(1.0 - hn, 3.0);
		pill *= quick * (1.0 - smoothstep(0.40, 0.85, t)) * pillar_on;
		pill *= 0.55 + 0.45 * step(0.5, fract(up / pxu * 0.25 - t * 6.0));
		vec3 pillc = prism(up * 1.5 - t * 1.2);

		// 10 manh kim cuong (hinh thoi nho) bay ra, moi manh 1 mau
		vec3 dp = vec3(0.0);
		for (int i = 0; i < 10; i++) {
			float fi = float(i);
			float h = hash21(vec2(fi, 4.0 + seed));
			float a = fi * 2.399963 + seed;
			float life = 0.6 + 0.4 * h;
			float tt = clamp(t / life, 0.0, 1.0);
			float rad = mix(0.06, 0.40, 1.0 - pow(1.0 - tt, 2.0)) * (0.8 + 0.4 * h);
			vec2 d = abs(p - vec2(cos(a), sin(a)) * rad);
			float shape = 1.0 - step(pxu * (2.0 + 1.5 * h), d.x + d.y);
			dp += prism(h + t * 0.5) * shape * (1.0 - tt) * step(t, life);
		}

		float gl = glitter(c, t, r, 0.06, 0.46, 4.0 + seed) * fade * 2.0;
		vec3 glc = prism(hash21(floor(c / 4.0) + seed) + t);

		vec3 white = vec3(0.86, 0.97, 1.0);
		col = white * (flash + core * 1.1 + dia * 1.1 + dia2 * 0.8 + star * 1.0);
		col += chroma * 1.25;
		col += rayc * rays * 1.2;
		col += pillc * pill * 1.1;
		col += dp * 1.3;
		col += mix(glc, vec3(1.0), 0.5) * gl;
		col += mix(accent.rgb, vec3(1.0), 0.5) * core * 0.3;
	}

	// Posterize toan bo -> bang mau cung, giong pixel-art.
	col = floor(col * 6.0 + 0.5) / 6.0;
	COLOR = vec4(col * edge * intensity, 1.0);
}
