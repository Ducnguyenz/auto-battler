shader_type canvas_item;
// HIEU UNG BAN UNIT: con vat tan dan thanh khoi vang roi bien mat.
// Dung cho ColorRect 32x48 cua components/fx/sell_burst.gd.
//
// VI SAO LA ColorRect chu khong phai Sprite2D + region: UV cua ColorRect LUON la
// 0..1 tren khung ve, nen shader tu tinh UV trong sheet tu `uv_rect`. Sprite2D co
// `region_enabled` map UV theo kieu khac (theo toa do texture that), de bi lech
// sang frame ben canh.
//
// Cach tan: chia khung thanh KHOI pixel (block), moi khoi co 1 so ngau nhien. Khoi
// nao co so < nguong thi bien mat; nguong tang dan TU CHAN len (UV.y lon = chan),
// nen con vat "bi an" tu duoi len nhu dang chay thanh dong vang. Khoi nam ngay tren
// duong tan duoc to vang + phat sang -> vien tan loe len.

uniform sampler2D sheet : source_color, filter_nearest, repeat_disable;
// Vung frame trong sheet (UV): xy = goc trai-tren, zw = goc phai-duoi.
uniform vec4 uv_rect = vec4(0.0, 0.0, 1.0, 1.0);
// 0 = con nguyen, 1 = tan het.
uniform float progress : hint_range(0.0, 1.0) = 0.0;
// Kich thuoc 1 khoi tan (pixel sheet; 1 pixel sheet = 2 pixel man hinh).
uniform float block = 1.0;
// Kich thuoc 1 frame (pixel sheet) — de chia khoi theo frame.
uniform vec2 frame_px = vec2(16.0, 24.0);
// Mau vang cua vien tan.
uniform vec4 gold : source_color = vec4(1.0, 0.84, 0.32, 1.0);
// Lech ngau nhien: 2 lan ban lien tiep khong tan giong het nhau.
uniform float seed = 0.0;
// 1 = lat ngang (unit dang quay mat sang phai).
uniform float flip = 0.0;

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 tex_px = 1.0 / vec2(textureSize(sheet, 0));
	// UV trong sheet; tru 1 nua pixel o canh phai/duoi de khong lay sang frame ben.
	vec2 local_uv = UV;
	if (flip > 0.5) {
		local_uv.x = 1.0 - local_uv.x;
	}
	vec2 uv = mix(uv_rect.xy, uv_rect.zw, local_uv);
	uv = min(uv, uv_rect.zw - tex_px * 0.5);

	vec4 tex = texture(sheet, uv);
	if (tex.a < 0.5) {
		discard;   // pixel trong cua sheet: khong ve gi
	}

	// Khoi pixel (theo pixel sheet) + nguong tan.
	vec2 cell = floor(local_uv * frame_px / max(block, 0.5));
	float h = hash12(cell + vec2(seed, seed * 1.7));
	// Tan tu CHAN len: pixel cang thap (UV.y lon) bi an truoc.
	float cut = progress * 1.6 - (1.0 - local_uv.y) * 0.55;
	if (h < cut) {
		discard;
	}

	// Vien tan: khoi sap bi an (h vua tren cut) -> to vang + phat sang.
	// LUU Y: chi tinh cho pixel CON HIEN (h > cut), nen khoang cach la h - cut.
	float rim = (1.0 - smoothstep(0.0, 0.22, h - cut)) * step(0.001, progress);
	// Nhap nhay theo nhip 24Hz cho giong "chay" chu khong tat phang.
	float flicker = 0.75 + 0.25 * hash12(cell + floor(TIME * 24.0));

	vec3 c = tex.rgb;
	c = mix(c, gold.rgb, clamp(rim * 0.9 + progress * 0.25, 0.0, 1.0));
	c += gold.rgb * rim * 1.3 * flicker;

	float a = tex.a * mix(1.0, 0.85 + 0.15 * flicker, rim);
	COLOR = vec4(c, a);
}
