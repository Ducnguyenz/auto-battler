shader_type canvas_item;
render_mode unshaded;

// Pixel-art grid highlight + an outward ring wave (no glow, no blur).
// Keeps the legacy uniform names: cell_size, fill_color, line_color, line_width, corner_radius.
//
// style:
//   0 = Marching ants   1 = Corner brackets   2 = Two-tone solid   3 = Solid + dither
//
// WAVE:
//   pad > 0 : the ring travels from the cell edge OUTWARD up to `pad` pixels,
//             fading out by dithering (solid -> checker -> sparse), with a 1px
//             dark shadow outside for readability.
//             REQUIRES: the node (ColorRect) must be `pad * pixel_size` px larger
//             than the cell on every side; `cell_size` stays the CELL size.
//   pad = 0 : no room outward -> the ring travels from the cell CENTER to the edge.
//
// Performance: no texture reads, no loops, no exp/pow/sin.

group_uniforms colors;
uniform vec4 fill_color : source_color = vec4(1.0, 1.0, 1.0, 0.12);
uniform vec4 line_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.04, 0.06, 0.12, 0.85);

group_uniforms grid;
// CELL size in pixels. The script sets this from play_area.tile_size (arena 32, bench 64).
uniform vec2 cell_size = vec2(32.0, 32.0);
// Screen pixels per art pixel. Set N if the game is rendered at xN scale.
uniform float pixel_size : hint_range(1.0, 8.0, 1.0) = 1.0;
// Art pixels the node is larger than the cell on every side. 0 = wave runs inside the cell.
uniform float pad : hint_range(0.0, 12.0, 1.0) = 0.0;

group_uniforms look;
uniform int style : hint_enum("Marching ants", "Corner brackets", "Two-tone solid", "Solid + dither") = 2;
uniform float line_width : hint_range(1.0, 3.0, 1.0) = 1.0;
uniform float corner_radius : hint_range(0.0, 4.0, 1.0) = 1.0;
uniform float bracket_len : hint_range(2.0, 16.0, 1.0) = 6.0;
uniform float dash_len : hint_range(1.0, 8.0, 1.0) = 3.0;

group_uniforms wave;
uniform bool wave_on = true;
// 0 = Ring: one solid ring steps outward. 1 = Pop: the border pushes out then pulls back.
uniform int wave_style : hint_enum("Ring", "Pop") = 0;
// Draw a 1px dark shadow outside the ring (readable on bright backgrounds).
uniform bool wave_shadow = false;
// Ring thickness (art pixels).
uniform float wave_thickness : hint_range(1.0, 3.0, 1.0) = 1.0;
// Loop period (seconds).
uniform float wave_period : hint_range(0.4, 4.0) = 1.6;
// Fraction of the period the wave is running (the rest is idle). 1 = always.
uniform float wave_duty : hint_range(0.2, 1.0) = 0.75;

group_uniforms animation;
// Steps per second (dashes, breathing, wave). 0 = smooth wave, other effects static.
uniform float anim_speed : hint_range(0.0, 16.0) = 8.0;

void fragment() {
	// --- Pixel-art grid. q = position inside the CELL, p = position in the whole node (incl. pad)
	vec2 n = max(floor(cell_size / pixel_size), vec2(2.0));
	float pd = floor(pad);
	vec2 nt = n + 2.0 * pd;
	vec2 p = min(floor(UV * nt), nt - 1.0);
	vec2 q = p - pd;
	vec2 e = min(q, n - 1.0 - q);                    // negative when outside the cell
	float cut = floor(corner_radius);
	float d = min(min(e.x, e.y), e.x + e.y - cut);   // depth inside; < 0 = outside the shape
	float inside = step(0.0, d);

	float lw = floor(line_width);
	float k = floor(TIME * anim_speed);
	float breathe = mod(floor(k * 0.25), 2.0);
	float checker = mod(q.x + q.y, 2.0);
	float on_border = 1.0 - step(lw, d);
	float shadow_row = step(lw, d) * (1.0 - step(lw + 1.0, d));

	vec4 res = fill_color;
	vec4 lc = line_color;
	float lm = 0.0;
	float sm = 0.0;

	if (style == 0) {
		bool horiz = e.y <= e.x;
		bool top = q.y < n.y * 0.5;
		bool left = q.x < n.x * 0.5;
		float s;
		if (horiz) {
			s = top ? q.x : n.x + n.y + (n.x - 1.0 - q.x);
		} else {
			s = left ? 2.0 * n.x + n.y + (n.y - 1.0 - q.y) : n.x + q.y;
		}
		float dash = 1.0 - step(dash_len, mod(s + k, dash_len * 2.0));
		lm = on_border;
		lc = mix(shadow_color, line_color, dash);
	} else if (style == 1) {
		float b = step(breathe, d) * (1.0 - step(breathe + lw, d));
		float br = 1.0 - step(bracket_len, max(e.x, e.y));
		float sh = step(breathe + lw, d) * (1.0 - step(breathe + lw + 1.0, d));
		lm = b * br;
		sm = sh * br;
	} else if (style == 2) {
		lm = on_border;
		sm = shadow_row;
	} else {
		lm = on_border;
		float ph = mod(checker + breathe, 2.0);
		res.a = fill_color.a * 2.0 * (1.0 - ph);
	}

	res = mix(res, shadow_color, sm);
	res = mix(res, lc, lm);

	// --- RING WAVE ---------------------------------------------------------
	float tt = anim_speed > 0.0 ? k / anim_speed : TIME;
	float cyc = fract(tt / max(wave_period, 0.1)) / max(wave_duty, 0.05);
	float wf = (wave_on ? 1.0 : 0.0) * (1.0 - step(1.0, cyc));   // 1 while the wave is running
	float prog = clamp(cyc, 0.0, 1.0);

	// Fade in 3 flat steps (no dithering, no blur): 1.0 -> 0.67 -> 0.33
	float fade = ceil((1.0 - prog) * 3.0) / 3.0;
	float th = floor(wave_thickness);
	float has_pad = step(0.5, pd);

	// (a) OUTWARD wave: o = distance from the cell edge (pixels), only when pad > 0
	float o = -d;
	float span = max(pd - th - 1.0, 0.0);
	// Ring: steps outward. Pop: goes out then comes back (up then down).
	float mv = wave_style == 1 ? 1.0 - abs(prog * 2.0 - 1.0) : prog;
	float rp = 1.0 + floor(mv * (span + 0.999));
	float out_ring = step(rp, o) * (1.0 - step(rp + th, o)) * has_pad * (1.0 - inside);
	float out_shadow = step(rp + th, o) * (1.0 - step(rp + th + 1.0, o)) * has_pad * (1.0 - inside);

	// (b) INWARD wave from the center to the edge, only when pad = 0
	vec2 qc = q - (n - 1.0) * 0.5;
	float ri = floor(max(abs(qc.x), abs(qc.y)));
	float maxr = floor(max(n.x, n.y) * 0.5);
	float rpi = floor(prog * maxr);
	float in_ring = step(rpi, ri) * (1.0 - step(rpi + th, ri)) * (1.0 - has_pad) * inside;
	res = mix(res, line_color, in_ring * wf);

	// --- Compose
	vec4 base = vec4(res.rgb, res.a * inside);
	float sh_on = wave_shadow ? 1.0 : 0.0;
	vec4 outc = vec4(shadow_color.rgb, shadow_color.a * out_shadow * sh_on * wf);
	outc = mix(outc, vec4(line_color.rgb, line_color.a * fade), out_ring * wf);
	COLOR = mix(outc, base, inside);
}
