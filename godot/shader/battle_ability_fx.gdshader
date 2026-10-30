shader_type canvas_item;
// Hieu ung ky nang ep9 (vet chem...) — thay AnimationPlayer + Sprite2D cua
// bjorn_swing.tscn bang 1 quad texture trong MultiMesh. Moi texture 1 lop rieng
// (BattleField.set_ability_fx), instance transform da chua vi tri + goc quay +
// ti le, nen shader chi can lay mau va do dam.
//
// INSTANCE_CUSTOM.r = do dam 0..1 (1 = hien ro, 0 = trong suot). BattleField ghi
// do dam theo tien do hieu ung de vet chem mo dan truoc khi bi go.

render_mode blend_mix, unshaded;

uniform sampler2D tex : source_color, filter_nearest, repeat_disable;
// Nhan sang nhe de vet chem noi tren nen toi (1.0 = giu nguyen mau goc).
uniform float boost : hint_range(0.5, 3.0) = 1.2;
// An han pixel trong suot (alpha duoi nguong) cho sach vien pixel art.
uniform float alpha_cutoff : hint_range(0.0, 0.5) = 0.02;

varying vec4 inst;

void vertex() {
	inst = INSTANCE_CUSTOM;
}

void fragment() {
	// QuadMesh cua MultiMesh co v = 0 o DAY quad, con texture import co v = 0 o
	// hang TREN -> lat y, giong unit_mesh.gdshader / battle_projectile.gdshader.
	vec4 c = texture(tex, vec2(UV.x, 1.0 - UV.y));
	if (c.a <= alpha_cutoff || inst.r <= 0.001) {
		discard;
	}
	COLOR = vec4(c.rgb * boost, c.a * clamp(inst.r, 0.0, 1.0));
}
