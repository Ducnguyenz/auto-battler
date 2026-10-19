shader_type canvas_item;
// Thanh HP + mana cua unit, ve bang 1 quad 16x6 pixel sheet (= 32x12 pixel man
// hinh o instance scale 2) — thay cho 2 ProgressBar moi unit.
//
// Toa do trong quad (p = UV * quad_px, tinh bang PIXEL SHEET):
//   HP: khung x 0..16, y 0..4     (the giu: y -56..-48 so voi goc unit)
//   MP: khung x 0..16, y 3..6     (the giu: y -50..-44)  -> chong nhau 1 hang
// Mana ve SAU nen nam tren phan chong nhau — giong thu tu node HealthBar roi
// ManaBar trong unit.tscn. Mau/kich thuoc lay dung tu StyleBoxFlat cua scene do
// (border_width = 1 pixel Control = 1 pixel sheet).
//
// INSTANCE_CUSTOM = (ti le hp 0..1, ti le mana 0..1, ?, ?)

uniform vec4 bar_bg : source_color = vec4(0.231373, 0.113725, 0.0980392, 1.0);
uniform vec4 hp_fill : source_color = vec4(0.0, 0.733333, 0.313726, 1.0);
uniform vec4 mp_fill : source_color = vec4(0.0, 0.654902, 0.937255, 1.0);

group_uniforms layout;
uniform vec2 quad_px = vec2(16.0, 6.0);
uniform vec4 hp_box = vec4(0.0, 0.0, 16.0, 4.0);
uniform vec4 mp_box = vec4(0.0, 3.0, 16.0, 6.0);

varying vec4 inst;

void vertex() {
	inst = INSTANCE_CUSTOM;
}

// Ve 1 thanh tai pixel `p`: nen kin ca khung, phan day theo ti le + vien 1 pixel
// quanh phan day (giong StyleBoxFlat co border cua ProgressBar).
// Tra ve true neu `p` nam trong khung (va ghi mau vao `c`).
bool bar_at(vec2 p, vec4 b, float ratio, vec4 fill, out vec4 c) {
	if (p.x < b.x || p.x >= b.z || p.y < b.y || p.y >= b.w) {
		return false;
	}
	float fx = b.x + (b.z - b.x) * clamp(ratio, 0.0, 1.0);
	c = bar_bg;
	if (p.x < fx) {
		c = fill;
		if (p.x < b.x + 1.0 || p.x > fx - 1.0 || p.y < b.y + 1.0 || p.y > b.w - 1.0) {
			c = bar_bg;
		}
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
	if (bar_at(p, hp_box, inst.x, hp_fill, t)) {
		c = t;
		a = 1.0;
	}
	if (bar_at(p, mp_box, inst.y, mp_fill, t)) {
		c = t;
		a = 1.0;
	}
	COLOR = vec4(c.rgb, c.a * a);
}
