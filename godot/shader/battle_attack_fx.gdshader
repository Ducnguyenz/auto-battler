shader_type canvas_item;
// Vet chan melee (ep7) — thay attack_smear_effect.tscn cua khoa hoc bang 1 quad
// trong MultiMesh. Khong dung texture: ve cung tron thay doi theo tien do nen
// khong can sprite sheet hieu ung.
//
// INSTANCE_CUSTOM = (dir_x, dir_y, progress, active)
//   dir_x/dir_y: huong danh theo pixel, da ma hoa * 0.5 + 0.5
//   progress   : 0..1 tien do vet chan
//   active     : 0 = an (unit khong danh), 1 = hien
//
// Goc toa do: p = (UV - 0.5) * 2 -> x sang phai, y len tren (QuadMesh co uv.y = 0
// o day), nen phai lat truc y cua huong man hinh (y huong xuong).

render_mode blend_add, unshaded;

group_uniforms colors;
uniform vec4 core_color : source_color = vec4(1.0, 0.97, 0.86, 1.0);
uniform vec4 edge_color : source_color = vec4(0.62, 0.86, 1.0, 1.0);
uniform float strength : hint_range(0.0, 3.0) = 1.0;

group_uniforms shape;
// Nua goc cua cung vet chan (radian).
uniform float arc_half : hint_range(0.3, 2.5) = 1.15;
// Ban kinh trong / ngoai cua dai sang (don vi nua canh quad = 36 px).
uniform float radius_inner : hint_range(0.0, 1.0) = 0.44;
uniform float radius_outer : hint_range(0.0, 1.0) = 0.78;
// Do rong vet mo dan sau dau vet.
uniform float trail_sharpness = 3.0;

varying vec4 inst;

void vertex() {
	inst = INSTANCE_CUSTOM;
}

void fragment() {
	if (inst.w < 0.5) {
		COLOR = vec4(0.0);
	} else {
		// Huong danh: man hinh (y xuong) -> khong gian shader (y len).
		vec2 screen_dir = inst.xy * 2.0 - 1.0;
		vec2 dir = vec2(screen_dir.x, -screen_dir.y);
		if (dot(dir, dir) < 0.0001) {
			dir = vec2(1.0, 0.0);
		}
		dir = normalize(dir);
		vec2 perp = vec2(-dir.y, dir.x);

		vec2 p = (UV - 0.5) * 2.0;
		float along = dot(p, dir);
		float side = dot(p, perp);
		float radius = length(p);
		float angle = atan(side, along);

		// Dai sang hinh cung: loi sac + quan sang mo quanh.
		float band_core = smoothstep(radius_inner, radius_inner + 0.05, radius)
			* (1.0 - smoothstep(radius_outer - 0.05, radius_outer, radius));
		float band_glow = smoothstep(radius_inner - 0.10, radius_inner, radius)
			* (1.0 - smoothstep(radius_outer, radius_outer + 0.12, radius));
		float window = 1.0 - smoothstep(arc_half * 0.55, arc_half, abs(angle));

		// Dau vet quet tu -arc_half den +arc_half theo progress; duoi vet mo dan.
		float progress = clamp(inst.z, 0.0, 1.0);
		float head = mix(-arc_half, arc_half, progress);
		float behind = head - angle;            // > 0 = dau vet da quet qua
		float trail = smoothstep(-0.08, 0.10, behind)
			* exp(-max(behind, 0.0) * trail_sharpness);
		float edge = smoothstep(-0.16, 0.0, behind);
		float fade = 1.0 - smoothstep(0.70, 1.0, progress);

		float a_core = band_core * window * trail * fade;
		float a_glow = band_glow * window * trail * fade * 0.30;
		float alpha = a_core + a_glow * (1.0 - a_core);

		vec3 col = mix(edge_color.rgb, core_color.rgb,
			clamp(a_core * 2.2, 0.0, 1.0));
		// Dau vet sang hon de doc duoc huong danh.
		col = mix(col, vec3(1.0), edge * 0.30);
		COLOR = vec4(col, clamp(alpha * strength, 0.0, 1.0));
	}
}
