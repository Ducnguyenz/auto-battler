shader_type canvas_item;

// Nền arena (ảnh đã bake) kiểu pixel-art. Gắn vào Sprite2D "BakedGround".
//
// RẺ: đúng 1 lần lấy mẫu texture, không vòng lặp, không noise, không đọc màn hình.
// Mọi hiệu ứng tính theo PIXEL CỦA TEXTURE (không theo pixel màn hình), nên khi camera
// di chuyển hay zoom, hoa văn dither đứng yên cùng với nền, không bị rung.
//
// Yêu cầu: Sprite2D KHÔNG bật Region (cần UV chạy 0..1 trên toàn ảnh).
// Muốn bật "sharp_bilinear" thì đặt Sprite2D -> Texture -> Filter = Linear.

// ---------------------------------------------------------------- lọc ảnh
// Sắc nét kiểu pixel mà không rung khi zoom lẻ (zoom 1.5x, 2.3x...).
uniform bool sharp_bilinear = true;

// ---------------------------------------------------------------- viền tối (vignette) dạng dither
group_uniforms vignette;
// 0 = tắt. Mức pha màu tối vào góc/viền arena.
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.55;
// Màu nhân vào vùng tối. Hơi xanh lạnh trông hợp pixel-art hơn là đen thuần.
uniform vec3 vignette_color : source_color = vec3(0.30, 0.33, 0.48);
// Bắt đầu tối từ khoảng cách nào tính từ tâm (0 = tâm, 1 = cạnh giữa, ~1.41 = góc).
uniform float vignette_start : hint_range(0.0, 1.4) = 0.62;
// Độ rộng của vùng chuyển từ sáng sang tối.
uniform float vignette_width : hint_range(0.05, 1.5) = 0.75;

// ---------------------------------------------------------------- vùng sáng (đèn / ánh sáng môi trường)
group_uniforms light_pool;
// 0 = tắt.
uniform float pool_strength : hint_range(0.0, 0.4) = 0.07;
uniform vec3 pool_color : source_color = vec3(1.0, 0.86, 0.62);
// Tâm và bán kính (theo UV 0..1) của vùng sáng.
uniform vec2 pool_center = vec2(0.5, 0.5);
uniform float pool_radius : hint_range(0.1, 1.5) = 0.8;
// Nhịp "thở" rất chậm của ánh sáng (0 = đứng yên). Rẻ: chỉ 1 phép sin.
uniform float breathe_amount : hint_range(0.0, 0.5) = 0.15;
uniform float breathe_speed = 0.8;

// ---------------------------------------------------------------- ô bàn cờ (giúp nhìn rõ ô đặt unit)
group_uniforms checker;
// 0 = tắt. Mức sáng/tối xen kẽ giữa các ô (nên để rất nhẹ).
uniform float checker_strength : hint_range(0.0, 0.2) = 0.035;
// Kích thước 1 ô tính bằng pixel của texture (tile của bạn là 32).
uniform float cell_size = 32.0;
// Lệch lưới (pixel texture) nếu lưới ô không bắt đầu đúng góc ảnh.
uniform vec2 grid_offset = vec2(0.0);
// Vùng áp dụng ô bàn cờ theo UV: x, y, rộng, cao. (0,0,1,1) = cả ảnh.
uniform vec4 play_rect = vec4(0.0, 0.0, 1.0, 1.0);

// ---------------------------------------------------------------- chỉnh màu nhẹ (mặc định = giữ nguyên)
group_uniforms grade;
uniform float saturation : hint_range(0.0, 2.0) = 1.0;
uniform float contrast : hint_range(0.5, 1.5) = 1.0;
uniform float brightness : hint_range(-0.3, 0.3) = 0.0;

group_uniforms dither;
// Số bậc sáng của hiệu ứng. Ít bậc = "pixel" hơn, nhiều bậc = mượt hơn.
uniform int levels : hint_range(2, 12) = 6;

group_uniforms;

const float BAYER4[16] = float[16](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0
);

// Ngưỡng Bayer 4x4 theo pixel texture (ổn định, không phụ thuộc zoom/camera)
float bayer(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	return (BAYER4[y * 4 + x] + 0.5) / 16.0;
}

// Làm tròn về `levels` bậc, có dither để chuyển bậc kiểu pixel-art.
float dither_q(float v, float th) {
	float n = float(levels);
	return floor(v * n + th) / n;
}

void fragment() {
	vec2 px = UV / TEXTURE_PIXEL_SIZE;   // toạ độ theo pixel texture

	// --- lấy mẫu ảnh nền (1 lần)
	vec2 uv = UV;
	if (sharp_bilinear) {
		vec2 seam = floor(px + 0.5);
		vec2 w = max(fwidth(px), vec2(1e-5));
		uv = (seam + clamp((px - seam) / w, vec2(-0.5), vec2(0.5))) * TEXTURE_PIXEL_SIZE;
	}
	vec4 tex = texture(TEXTURE, uv);
	vec3 col = tex.rgb;

	float th = bayer(floor(px));

	// --- chỉnh màu nhẹ
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, saturation);
	col = (col - 0.5) * contrast + 0.5 + brightness;

	// --- ô bàn cờ trong vùng play_rect
	if (checker_strength > 0.0001) {
		vec2 inside = step(play_rect.xy, UV) * step(UV, play_rect.xy + play_rect.zw);
		vec2 cell = floor((px - grid_offset) / cell_size);
		float chk = mod(cell.x + cell.y, 2.0) - 0.5;          // -0.5 hoặc +0.5
		col *= 1.0 + chk * 2.0 * checker_strength * inside.x * inside.y;
	}

	// --- vùng sáng (ấm, có nhịp thở), lượng tử hoá + dither
	if (pool_strength > 0.0001) {
		float d = length((UV - pool_center) * 2.0) / pool_radius;
		float pool = 1.0 - smoothstep(0.0, 1.0, d);
		float breathe = 1.0 + breathe_amount * sin(TIME * breathe_speed);
		col += pool_color * dither_q(pool, th) * pool_strength * breathe;
	}

	// --- viền tối dạng dither
	if (vignette_strength > 0.0001) {
		float d = length((UV - 0.5) * 2.0);
		float v = smoothstep(vignette_start, vignette_start + vignette_width, d);
		col = mix(col, col * vignette_color, dither_q(v, th) * vignette_strength);
	}

	COLOR *= vec4(clamp(col, 0.0, 1.0), tex.a);
}
