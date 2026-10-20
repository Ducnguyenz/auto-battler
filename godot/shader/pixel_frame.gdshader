shader_type canvas_item;
render_mode unshaded;

// ============================================================================
// KHUNG PHANG cho HUD (ep8): nen + vien + thanh do day.
// Khong bo goc, khong bevel, khong van -> dung chat lieu cua bai giang:
//   nen den trong suot, vien 1 px, hover vien vang.
//
// Dung cho: PixelButton, XpBar, chip nen (shop).
// 1 widget = 1 ColorRect = 1 draw call; doi trang thai = set_shader_parameter.
// ============================================================================

group_uniforms geometry;
uniform vec2 frame_px = vec2(64.0, 26.0);
uniform float pixel : hint_range(1.0, 4.0, 1.0) = 2.0;
uniform float border : hint_range(0.0, 4.0, 1.0) = 1.0;

group_uniforms colors;
uniform vec4 bg_color : source_color = vec4(0.0, 0.0, 0.0, 0.45);
uniform vec4 border_color : source_color = vec4(0.72, 0.76, 0.82, 1.0);
uniform vec4 hover_color : source_color = vec4(0.98, 0.98, 0.51, 1.0);
uniform vec4 fill_color : source_color = vec4(0.337, 0.635, 0.882, 1.0);
uniform vec4 fill_hi_color : source_color = vec4(1.0, 1.0, 1.0, 0.28);

group_uniforms state;
// -1 = khong ve thanh do day; 0..1 = do day.
uniform float fill : hint_range(-1.0, 1.0, 0.01) = -1.0;
// 1 = thanh day tu phai sang trai (shop ben trai).
uniform float fill_from_right = 0.0;
uniform float hover : hint_range(0.0, 1.0) = 0.0;
uniform float press : hint_range(0.0, 1.0) = 0.0;
uniform float disabled : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// --- Pixel grid
	vec2 n = max(floor(frame_px / pixel), vec2(4.0));
	vec2 p = floor(UV * n);
	vec2 e = min(p, n - 1.0 - p);
	float d = min(e.x, e.y);

	if (d < 0.0) {
		COLOR = vec4(0.0);
	} else {
		float lw = floor(border);
		float on_border = 1.0 - step(lw, d);
		vec3 col = bg_color.rgb;
		float alpha = bg_color.a;

		// --- Thanh do day (XP)
		if (fill >= 0.0) {
			float w = floor((n.x - lw * 2.0) * clamp(fill, 0.0, 1.0));
			float fx = p.x - lw;
			if (fill_from_right > 0.5) {
				fx = n.x - lw - 1.0 - p.x;
			}
			float inside = step(0.0, fx) * (1.0 - step(w, fx));
			col = mix(col, fill_color.rgb, inside);
			alpha = max(alpha, fill_color.a * inside);
			// 1 px sang o tren thanh
			float hi = inside * (1.0 - step(1.0, p.y - lw));
			col = mix(col, fill_hi_color.rgb, hi * fill_hi_color.a);
		}

		if (on_border > 0.5) {
			col = mix(border_color.rgb, hover_color.rgb, hover);
			alpha = max(alpha, border_color.a);
		} else {
			alpha = clamp(alpha + hover * 0.10, 0.0, 1.0);
		}

		col *= 1.0 - press * 0.30;
		alpha *= 1.0 - press * 0.10;
		alpha *= mix(1.0, 0.55, disabled);

		COLOR = vec4(col, alpha);
	}
}
