shader_type canvas_item;
// Vien dan ep8 — thay Projectile (Node2D + Sprite2D + HitBox) cua khoa hoc bang
// 1 quad texture trong MultiMesh. Moi texture 1 MultiMeshInstance2D rieng (xem
// BattleField.set_projectiles), instance transform da chua vi tri + goc xoay +
// ti le, nen shader chi can lay mau + alpha tu texture.
//
// Khong dung INSTANCE_CUSTOM: dan rat nho va bien mat ngay khi trung, khong can
// fade rieng tung vien.

render_mode blend_mix, unshaded;

uniform sampler2D tex : source_color, filter_nearest, repeat_disable;
// Nhan sang nhe de dan noi tren nen toi (1.0 = giu nguyen mau goc).
uniform float boost : hint_range(0.5, 3.0) = 1.15;
// An han pixel trong suot (alpha duoi nguong) cho sach vien pixel art.
uniform float alpha_cutoff : hint_range(0.0, 0.5) = 0.02;

void fragment() {
	// QuadMesh cua MultiMesh co v = 0 o DAY quad, con texture import co v = 0 o
	// hang TREN -> lat y, giong unit_mesh.gdshader (neu khong mui ten bi lat doc).
	vec4 c = texture(tex, vec2(UV.x, 1.0 - UV.y));
	if (c.a <= alpha_cutoff) {
		discard;
	}
	COLOR = vec4(c.rgb * boost, c.a);
}
