shader_type canvas_item;
// Ve 1 icon item 8x8 trong MultiMeshInstance2D (components/item_field.gd).
// Tat ca item nam chung 1 atlas ngang; INSTANCE_CUSTOM.x = chi so cot.
// Them vien toi 1 px de icon do tren nen sang van doc duoc.

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform float icon_count = 1.0;
uniform vec4 outline_color : source_color = vec4(0.04, 0.03, 0.02, 1.0);

varying vec4 inst;

void vertex() {
	inst = INSTANCE_CUSTOM;
}

vec4 sample_icon(vec2 uv) {
	float idx = floor(inst.x + 0.5);
	// QuadMesh co uv.y = 0 o DAY quad, con v = 0 cua atlas la hang TREN cung
	// -> phai lat y, neu khong icon bi lat nguoc so voi icon trong shop.
	vec2 auv = vec2((idx + clamp(uv.x, 0.0, 0.999)) / icon_count,
		clamp(1.0 - uv.y, 0.0, 0.999));
	return texture(atlas, auv);
}

void fragment() {
	vec2 px = vec2(1.0 / (icon_count * 8.0), 1.0 / 8.0);
	vec4 c = sample_icon(UV);
	vec4 col = vec4(0.0);
	if (c.a > 0.35) {
		col = c;
	} else {
		// Vien 4 huong trong pham vi icon (khong lem sang icon ben canh).
		float ring = 0.0;
		ring = max(ring, sample_icon(UV + vec2(px.x, 0.0)).a);
		ring = max(ring, sample_icon(UV - vec2(px.x, 0.0)).a);
		ring = max(ring, sample_icon(UV + vec2(0.0, px.y)).a);
		ring = max(ring, sample_icon(UV - vec2(0.0, px.y)).a);
		if (ring > 0.35) {
			col = outline_color;
		}
	}
	COLOR = col;
}
