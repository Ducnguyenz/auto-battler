shader_type canvas_item;

// Hiển thị ảnh nền đã bake (toàn bộ TileMapLayer gộp thành 1 texture).
// Gắn vào Sprite2D "BakedGround" (bake_arena.cmd tự tạo).
//
// TỐI GIẢN: 1 lần lấy mẫu texture, không tính toán, không cập nhật theo thời gian.
// Chất lượng lọc do texture_filter của Sprite2D quyết định:
//   1 = Nearest -> pixel sắc nét
//   2 = Linear  -> mượt khi zoom lẻ (tool đặt mặc định)
//
// Cần "sharp bilinear" (sắc pixel mà không rung khi zoom lẻ) thì thêm:
//   vec2 px = UV / TEXTURE_PIXEL_SIZE;
//   vec2 seam = floor(px + 0.5);
//   vec2 w = max(fwidth(px), vec2(1e-5));
//   uv = (seam + clamp((px - seam) / w, vec2(-0.5), vec2(0.5))) * TEXTURE_PIXEL_SIZE;
// và đặt texture_filter = 2.

void fragment() {
	COLOR = texture(TEXTURE, UV);
}
