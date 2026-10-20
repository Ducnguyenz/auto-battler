shader_type canvas_item;
// Thanh HP + stamina + mana cua unit, ve bang 1 quad 16x7 pixel sheet
// (= 32x14 pixel man hinh o instance scale 2) — thay cho 2 ProgressBar moi unit.
//
// Toa do trong quad (p = UV * quad_px, tinh bang PIXEL SHEET):
//   HP     : khung x 0..16, y 0..3  (vien tren y0, day y1..2; KHONG vien duoi)
//   stamina: khung x 0..16, y 3..4  (1 px vang, khong vien)
//   MP     : khung x 0..16, y 4..7  (day y4..5, vien duoi y6; KHONG vien tren)
// Nho vay HP -> stamina -> MP lien nhau, khong con vien toi o giua.
//
// INSTANCE_CUSTOM = (ti le hp 0..1, ti le mana 0..1, ti le stamina 0..1, ?)

uniform vec4 bar_bg : source_color = vec4(0.231373, 0.113725, 0.0980392, 1.0);
uniform vec4 hp_fill : source_color = vec4(0.0, 0.733333, 0.313726, 1.0);
uniform vec4 mp_fill : source_color = vec4(0.0, 0.654902, 0.937255, 1.0);
uniform vec4 stamina_fill : source_color = vec4(1.0, 0.839216, 0.258824, 1.0);

group_uniforms layout;
uniform vec2 quad_px = vec2(16.0, 7.0);
uniform vec4 hp_box = vec4(0.0, 0.0, 16.0, 3.0);
uniform vec4 stamina_box = vec4(0.0, 3.0, 16.0, 4.0);
uniform vec4 mp_box = vec4(0.0, 4.0, 16.0, 7.0);

varying vec4 inst;

void vertex() {
	inst = INSTANCE_CUSTOM;
}

// Ve 1 thanh tai pixel `p`: nen kin ca khung, phan day theo ti le.
// `top_edge` / `bottom_edge` = co ve vien 1 pixel o canh tuong ung khong.
// Tra ve true neu `p` nam trong khung (va ghi mau vao `c`).
bool bar_at(vec2 p, vec4 b, float ratio, vec4 fill,
		bool top_edge, bool bottom_edge, out vec4 c) {
	if (p.x < b.x || p.x >= b.z || p.y < b.y || p.y >= b.w) {
		return false;
	}
	float fx = b.x + (b.z - b.x) * clamp(ratio, 0.0, 1.0);
	c = bar_bg;
	if (p.x < fx) {
		c = fill;
		bool edge = p.x < b.x + 1.0 || p.x > fx - 1.0;
		if (top_edge && p.y < b.y + 1.0) {
			edge = true;
		}
		if (bottom_edge && p.y > b.w - 2.0) {
			edge = true;
		}
		if (edge) {
			c = bar_bg;
		}
	}
	return true;
}

// Stamina = 1 hang vang, khong vien; thut vao 1 px moi ben de khong lan ra
// vien ngoai cua thanh HP/MP.
bool stamina_at(vec2 p, vec4 b, float ratio, out vec4 c) {
	if (p.x < b.x || p.x >= b.z || p.y < b.y || p.y >= b.w) {
		return false;
	}
	float x0 = b.x + 1.0;
	float x1 = b.z - 1.0;
	float fx = x0 + (x1 - x0) * clamp(ratio, 0.0, 1.0);
	c = bar_bg;
	if (p.x >= x0 && p.x < fx) {
		c = stamina_fill;
	}
	return true;
}

void fragment() {
	// QuadMesh: uv.y = 0 o DAY quad -> lat lai de p.y = 0 la hang TREN cung
	// (hp_box/mp_box viet theo kieu "y tang = xuong duoi", giong Control).
	vec2 p = vec2(UV.x, 1.0 - UV.y) * quad_px;
	vec4 c = vec4(0.0);
	float a = 0.0;
	vec4 t;
	if (bar_at(p, hp_box, inst.x, hp_fill, true, false, t)) {
		c = t;
		a = 1.0;
	}
	if (stamina_at(p, stamina_box, inst.z, t)) {
		c = t;
		a = 1.0;
	}
	if (bar_at(p, mp_box, inst.y, mp_fill, false, true, t)) {
		c = t;
		a = 1.0;
	}
	COLOR = vec4(c.rgb, c.a * a);
}
