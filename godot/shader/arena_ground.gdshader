shader_type canvas_item;
render_mode blend_mix;

// Hiển thị ảnh nền đã bake (toàn bộ TileMapLayer gộp thành 1 texture).
// Gắn vào Sprite2D "BakedGround" (bake tool tự tạo, texture_filter = Linear).
//
// sharp = true : "sharp bilinear" - pixel vuông vức, KHÔNG rung/hở khe khi camera zoom lẻ
//                hoặc cửa sổ co giãn (scale không nguyên). Cần texture_filter = Linear.
// sharp = false: lấy mẫu nearest thuần (giống TileMap mặc định).

uniform bool sharp = true;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);

varying vec4 node_modulate;

void vertex() {
	node_modulate = COLOR;   // modulate của node (weather/hiệu ứng khác có thể tween)
}

void fragment() {
	vec2 px = UV / TEXTURE_PIXEL_SIZE;    // toạ độ theo texel
	vec2 uv;
	if (sharp) {
		vec2 seam = floor(px + 0.5);
		vec2 w = max(fwidth(px), vec2(1e-5));
		uv = seam + clamp((px - seam) / w, vec2(-0.5), vec2(0.5));
	} else {
		uv = floor(px) + 0.5;
	}
	COLOR = texture(TEXTURE, uv * TEXTURE_PIXEL_SIZE) * node_modulate * tint;
}
