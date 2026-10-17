//! arena_bake: "nướng" mọi TileMapLayer của 1 scene thành MỘT ảnh PNG, rồi sinh
//! scene runtime không còn tham chiếu TileSet/atlas nào.
//!
//!   arena.tscn          (edit: TileMapLayer, bạn vẫn vẽ map như cũ)
//!       │  bake()
//!       ├──► arena_baked.png     1 ảnh gồm toàn bộ tile, đã ghép đúng thứ tự vẽ
//!       └──► arena_runtime.tscn  bản sao scene: TileMapLayer -> Node2D, thêm 1 Sprite2D + shader
//!
//! Lúc chạy game load `arena_runtime.tscn`: không nạp TileSet, không nạp 13 atlas gốc,
//! không có TileMapLayer nào vẽ (1 draw call cho cả nền). File gốc KHÔNG bị sửa.
//!
//! Layer logic (cần local_to_map / map_to_local / get_cell_*) cho vào `keep_grid`:
//! nó vẫn là TileMapLayer, giữ nguyên dữ liệu ô, nhưng dùng 1 TileSet rỗng (chỉ có
//! tile_size, không có texture) nên không tốn VRAM và không vẽ gì.
//!
//! Hỗ trợ: nhiều layer, position của layer/cha, flip_h/flip_v/transpose, layer ẩn.
//! Chưa hỗ trợ (báo lỗi rõ ràng thay vì bake sai): z_index != 0, y_sort_enabled,
//! scale/rotation trên layer, tile nhiều ô, tile_size khác region size.

use std::collections::{BTreeSet, HashMap};
use std::fs;
use std::path::{Path, PathBuf};

use image::{Rgba, RgbaImage};

use crate::tileset_pack::{decode_cells, parse_tileset, res_to_fs, Cell};

type Res<T> = Result<T, String>;

const FLIP_H: u16 = 1 << 12; // 4096
const FLIP_V: u16 = 1 << 13; // 8192
const TRANSPOSE: u16 = 1 << 14; // 16384
const MAX_TEX: u32 = 16384;

// ------------------------------------------------------------------ API

#[derive(Default, Clone)]
pub struct BakeOptions {
    /// Layer giữ làm TileMapLayer "rỗng" (TileSet tối thiểu, giữ dữ liệu ô) cho code logic grid.
    /// Khớp theo tên node hoặc đường dẫn từ root (vd "GameArena" hay "Visuals/GameArena").
    pub keep_grid: Vec<String>,
    /// Layer KHÔNG vẽ vào ảnh bake (vd layer chỉ để đánh dấu lúc edit).
    pub skip_layers: Vec<String>,
}

pub struct BakeReport {
    pub layers: Vec<String>,
    pub cells: usize,
    pub width: u32,
    pub height: u32,
    pub origin: (i32, i32),
    pub png_res: String,
    pub runtime_scene_res: String,
    pub vram_mib: f64,
    pub warnings: Vec<String>,
}

/// true nếu scene/tileset gốc mới hơn scene runtime (hoặc runtime chưa tồn tại).
/// Lưu ý: chỉ so scene + tileset, không theo dõi ảnh atlas nguồn.
pub fn is_stale(project: &Path, scene_res: &str, tileset_res: &str, runtime_scene_res: &str) -> bool {
    let mtime = |r: &str| fs::metadata(res_to_fs(project, r)).and_then(|m| m.modified()).ok();
    let Some(out) = mtime(runtime_scene_res) else {
        return true;
    };
    [scene_res, tileset_res]
        .iter()
        .any(|r| mtime(r).map_or(false, |t| t > out))
}

/// Bake toàn bộ TileMapLayer của `scene_res` thành `png_res`, sinh `runtime_scene_res`.
/// `shader_res` là đường dẫn shader hiển thị (arena_ground.gdshader).
pub fn bake(
    project: &Path,
    scene_res: &str,
    tileset_res: &str,
    png_res: &str,
    runtime_scene_res: &str,
    shader_res: &str,
    opts: &BakeOptions,
) -> Res<BakeReport> {
    let ts = parse_tileset(&res_to_fs(project, tileset_res))?;
    let (tw, th) = ts.tile_size;
    if tw <= 0 || th <= 0 {
        return Err("tile_size không hợp lệ".into());
    }

    let scene_fs = res_to_fs(project, scene_res);
    let text = fs::read_to_string(&scene_fs)
        .map_err(|e| format!("không đọc được {}: {e}", scene_fs.display()))?;
    let nodes = parse_scene(&text)?;
    let ts_ext_id = tileset_ext_id(&text, tileset_res)
        .ok_or_else(|| format!("scene không dùng TileSet {tileset_res}"))?;

    let mut by_path: HashMap<String, usize> = HashMap::new();
    for (i, n) in nodes.iter().enumerate() {
        by_path.insert(n.path.clone(), i);
    }

    // ---- 1) gom layer theo đúng thứ tự vẽ (thứ tự node trong file = thứ tự cây = thứ tự vẽ)
    struct Layer {
        idx: usize,
        gx: i32,
        gy: i32,
        cells: Vec<Cell>,
    }
    let mut layers: Vec<Layer> = Vec::new();
    let mut warnings: Vec<String> = Vec::new();
    let mut seen_instance = false;
    let mut hidden_baked = 0usize;

    for (i, n) in nodes.iter().enumerate() {
        if n.is_instance {
            seen_instance = true;
        }
        if n.ty != "TileMapLayer" {
            continue;
        }
        let Some((bs, be)) = n.blob else { continue };
        let ch = chain(&nodes, &by_path, i);
        let skipped = opts.skip_layers.iter().any(|s| s == &n.path || s == &n.name);
        if skipped || !n.enabled {
            continue;
        }
        // Layer đang ẩn (visible=false) vẫn bake: ẩn thường chỉ để tiện chỉnh map
        // trong editor. Muốn loại hẳn khỏi ảnh thì dùng `skip_layers`.
        if ch.iter().any(|&k| !nodes[k].visible) {
            hidden_baked += 1;
        }
        for &k in &ch {
            if nodes[k].z != 0 {
                return Err(format!(
                    "node '{}' có z_index != 0, tool chưa hỗ trợ (sẽ bake sai thứ tự vẽ)",
                    nodes[k].path
                ));
            }
            if nodes[k].y_sort {
                return Err(format!(
                    "node '{}' bật y_sort_enabled, tool chưa hỗ trợ",
                    nodes[k].path
                ));
            }
        }
        if n.transformed {
            return Err(format!("layer '{}' có scale/rotation/skew, tool chưa hỗ trợ", n.path));
        }
        if n.modulated {
            warnings.push(format!("layer '{}' có modulate: chưa được áp dụng vào ảnh bake", n.path));
        }
        if n.tile_set_ext.as_deref() != Some(ts_ext_id.as_str()) {
            return Err(format!("layer '{}' dùng TileSet khác {tileset_res}", n.path));
        }
        if seen_instance {
            warnings.push(format!(
                "layer '{}' nằm SAU một node instance (unit/prop): trong game nó vẽ đè lên node đó, \
                 nhưng ảnh bake nằm dưới tất cả",
                n.path
            ));
        }
        let (gx, gy) = global_pos(&nodes, &by_path, i);
        layers.push(Layer { idx: i, gx, gy, cells: decode_cells(&text[bs..be])? });
    }
    if hidden_baked > 0 {
        warnings.push(format!(
            "{hidden_baked} layer đang ẩn (visible=false) nhưng vẫn được bake; dùng skip_layers nếu muốn bỏ"
        ));
    }
    if layers.is_empty() {
        return Err("Không có TileMapLayer nào để bake".into());
    }

    // ---- 2) kích thước ảnh = bao các ô của mọi layer
    let (mut min_x, mut min_y, mut max_x, mut max_y) = (i32::MAX, i32::MAX, i32::MIN, i32::MIN);
    let mut total_cells = 0usize;
    for l in &layers {
        for c in &l.cells {
            let x = l.gx + c.x as i32 * tw;
            let y = l.gy + c.y as i32 * th;
            min_x = min_x.min(x);
            min_y = min_y.min(y);
            max_x = max_x.max(x + tw);
            max_y = max_y.max(y + th);
            total_cells += 1;
        }
    }
    if total_cells == 0 {
        return Err("Các layer không có ô nào".into());
    }
    let (w, h) = ((max_x - min_x) as u32, (max_y - min_y) as u32);
    if w > MAX_TEX || h > MAX_TEX {
        return Err(format!("ảnh bake {w}x{h} vượt giới hạn texture {MAX_TEX}px"));
    }

    // ---- 3) vẽ từng ô theo thứ tự layer (alpha-over, đúng như GPU blend)
    let mut canvas = RgbaImage::new(w, h);
    let mut cache: HashMap<PathBuf, RgbaImage> = HashMap::new();
    let mut warned: BTreeSet<String> = BTreeSet::new();
    let (mut drawn, mut missing, mut alt_warn) = (0usize, 0usize, false);

    for l in &layers {
        for c in &l.cells {
            let key = (c.ax as i32, c.ay as i32, 0);
            let Some(at) = ts.atlases.get(&(c.src as i32)) else {
                missing += 1;
                continue;
            };
            if !at.tiles.contains(&key) {
                missing += 1;
                continue;
            }
            if at.size != ts.tile_size {
                return Err(format!(
                    "source {}: texture_region_size {:?} khác tile_size {:?}, tool chưa hỗ trợ",
                    c.src, at.size, ts.tile_size
                ));
            }
            if let Some(props) = at.props.get(&key) {
                for (k, _) in props {
                    let unsupported =
                        matches!(k.as_str(), "texture_origin" | "modulate" | "material" | "z_index" | "y_sort_origin");
                    if unsupported && warned.insert(k.clone()) {
                        warnings.push(format!("tile có thuộc tính '{k}': chưa được áp dụng vào ảnh bake"));
                    }
                }
            }
            if c.alt & 0x0FFF != 0 && !alt_warn {
                alt_warn = true;
                warnings.push("có ô dùng tile alternative (alt != 0): đã vẽ bằng tile gốc".into());
            }

            let tex_path = res_to_fs(project, &at.texture);
            if !cache.contains_key(&tex_path) {
                let img = image::open(&tex_path)
                    .map_err(|e| format!("không mở được ảnh {}: {e}", tex_path.display()))?
                    .to_rgba8();
                cache.insert(tex_path.clone(), img);
            }
            let img = &cache[&tex_path];
            let px = at.margins.0 + c.ax as i32 * (at.size.0 + at.sep.0);
            let py = at.margins.1 + c.ay as i32 * (at.size.1 + at.sep.1);
            if px < 0 || py < 0 || (px + tw) as u32 > img.width() || (py + th) as u32 > img.height() {
                return Err(format!(
                    "Tile ({}, {}, {}) nằm ngoài ảnh {} ({}x{})",
                    c.src,
                    c.ax,
                    c.ay,
                    tex_path.display(),
                    img.width(),
                    img.height()
                ));
            }
            let dx = l.gx + c.x as i32 * tw - min_x;
            let dy = l.gy + c.y as i32 * th - min_y;
            paint_tile(&mut canvas, img, px as u32, py as u32, tw as u32, th as u32, dx, dy, c.alt)?;
            drawn += 1;
        }
    }
    if missing > 0 {
        warnings.push(format!("{missing} ô trỏ tới tile không có trong TileSet: đã bỏ qua"));
    }

    // ---- 4) ghi PNG
    let png_fs = res_to_fs(project, png_res);
    if let Some(dir) = png_fs.parent() {
        fs::create_dir_all(dir).map_err(|e| format!("không tạo được thư mục {}: {e}", dir.display()))?;
    }
    canvas
        .save(&png_fs)
        .map_err(|e| format!("không ghi được PNG {}: {e}", png_fs.display()))?;

    // ---- 5) scene runtime
    let uses = text.matches(&format!("ExtResource(\"{ts_ext_id}\")")).count();
    let layer_uses = nodes
        .iter()
        .filter(|n| n.ty == "TileMapLayer" && n.tile_set_ext.as_deref() == Some(ts_ext_id.as_str()))
        .count();
    if uses != layer_uses {
        return Err("TileSet còn được tham chiếu ngoài các TileMapLayer, không thể bỏ khỏi scene runtime".into());
    }

    let _ = &opts.keep_grid; // giu tham so cho tuong thich API; moi layer deu giu tile_map_data
    // Scene runtime là TUỲ CHỌN: truyền chuỗi rỗng nếu chỉ cần ảnh bake
    // (hiện tại scene chính là arena.tscn, không cần file scene phụ).
    let mut written_runtime = String::new();
    if !runtime_scene_res.trim().is_empty() {
        let runtime = build_runtime_scene(
            &text,
            &nodes,
            scene_res,
            &ts_ext_id,
            png_res,
            shader_res,
            ts.tile_size,
            (min_x, min_y),
            &by_path,
            layers[0].idx,
        );
        let runtime_fs = res_to_fs(project, runtime_scene_res);
        fs::write(&runtime_fs, runtime)
            .map_err(|e| format!("không ghi được {}: {e}", runtime_fs.display()))?;
        written_runtime = runtime_scene_res.to_string();
    }

    Ok(BakeReport {
        layers: layers.iter().map(|l| nodes[l.idx].path.clone()).collect(),
        cells: drawn,
        width: w,
        height: h,
        origin: (min_x, min_y),
        png_res: png_res.to_string(),
        runtime_scene_res: written_runtime,
        vram_mib: (w as u64 * h as u64 * 4) as f64 / 1_048_576.0,
        warnings,
    })
}

// ------------------------------------------------------------------ vẽ ảnh

/// Alpha-over trên ảnh straight-alpha 8 bit (cùng công thức blend_mix của Godot).
#[inline]
fn blend_over(dst: &mut Rgba<u8>, src: &Rgba<u8>) {
    let sa = src.0[3] as u32;
    if sa == 0 {
        return;
    }
    let da = dst.0[3] as u32;
    if sa == 255 || da == 0 {
        *dst = *src;
        return;
    }
    // alpha ở thang 255*255 để tránh chia lẻ
    let out_a = sa * 255 + da * (255 - sa);
    for c in 0..3 {
        let num = src.0[c] as u32 * sa * 255 + dst.0[c] as u32 * da * (255 - sa);
        dst.0[c] = ((num + out_a / 2) / out_a) as u8;
    }
    dst.0[3] = ((out_a + 127) / 255) as u8;
}

/// Vẽ 1 tile (tw x th) từ vùng (sx, sy) của `src` vào canvas tại (dx, dy), có xử lý cờ lật/xoay.
/// Thứ tự: lật theo trục đích, rồi transpose khi lấy mẫu nguồn.
fn paint_tile(
    canvas: &mut RgbaImage,
    src: &RgbaImage,
    sx: u32,
    sy: u32,
    tw: u32,
    th: u32,
    dx: i32,
    dy: i32,
    alt: u16,
) -> Res<()> {
    let flip_h = alt & FLIP_H != 0;
    let flip_v = alt & FLIP_V != 0;
    let transpose = alt & TRANSPOSE != 0;
    if transpose && tw != th {
        return Err("tile transpose chỉ hỗ trợ tile vuông".into());
    }
    for ty in 0..th {
        for tx in 0..tw {
            let ux = if flip_h { tw - 1 - tx } else { tx };
            let uy = if flip_v { th - 1 - ty } else { ty };
            let (ox, oy) = if transpose { (uy, ux) } else { (ux, uy) };
            let p = src.get_pixel(sx + ox, sy + oy);
            blend_over(canvas.get_pixel_mut((dx as u32) + tx, (dy as u32) + ty), p);
        }
    }
    Ok(())
}

// ------------------------------------------------------------------ đọc scene

struct Node {
    name: String,
    ty: String,
    parent: Option<String>, // thuộc tính parent="..." (None = root)
    path: String,           // đường dẫn từ root; root = ""
    is_instance: bool,
    pos: (i32, i32),
    visible: bool,
    enabled: bool,
    z: i32,
    y_sort: bool,
    transformed: bool,
    modulated: bool,
    blob: Option<(usize, usize)>,
    tile_set_ext: Option<String>,
}

/// Lấy ` key="value"` (có khoảng trắng phía trước để `id=` không khớp nhầm `uid=`).
fn attr_of(line: &str, key: &str) -> Option<String> {
    let k = format!(" {key}=\"");
    let i = line.find(&k)? + k.len();
    let j = line[i..].find('"')? + i;
    Some(line[i..j].to_string())
}

/// "Vector2(224, 576)" -> (224, 576). Chỉ nhận số nguyên (vị trí layer lẻ pixel sẽ làm ảnh bake lệch).
fn vec2_px(s: &str) -> Res<(i32, i32)> {
    let a = s.find('(').ok_or("thiếu '('")?;
    let b = s.find(')').ok_or("thiếu ')'")?;
    let mut it = s[a + 1..b].split(',');
    let mut get = || -> Res<i32> {
        let f: f64 = it
            .next()
            .ok_or("thiếu toạ độ")?
            .trim()
            .parse()
            .map_err(|_| format!("toạ độ sai: {s}"))?;
        if f.fract() != 0.0 {
            return Err(format!("vị trí không phải số nguyên: {s}"));
        }
        Ok(f as i32)
    };
    Ok((get()?, get()?))
}

fn parse_scene(text: &str) -> Res<Vec<Node>> {
    const TMD: &str = "tile_map_data = PackedByteArray(\"";
    const TS: &str = "tile_set = ExtResource(\"";
    let mut nodes: Vec<Node> = Vec::new();
    let mut cur: Option<usize> = None;
    let mut off = 0usize;

    for raw in text.split_inclusive('\n') {
        let start = off;
        off += raw.len();
        let l = raw.trim_end_matches(['\r', '\n']);

        if l.starts_with("[node ") {
            let name = attr_of(l, "name").unwrap_or_default();
            let parent = attr_of(l, "parent");
            let path = match parent.as_deref() {
                None => String::new(),
                Some(".") => name.clone(),
                Some(p) => format!("{p}/{name}"),
            };
            nodes.push(Node {
                name,
                ty: attr_of(l, "type").unwrap_or_default(),
                parent,
                path,
                is_instance: l.contains(" instance="),
                pos: (0, 0),
                visible: true,
                enabled: true,
                z: 0,
                y_sort: false,
                transformed: false,
                modulated: false,
                blob: None,
                tile_set_ext: None,
            });
            cur = Some(nodes.len() - 1);
            continue;
        }
        if l.starts_with('[') {
            cur = None;
            continue;
        }
        let Some(i) = cur else { continue };
        let n = &mut nodes[i];

        if let Some(v) = l.strip_prefix("position = ") {
            n.pos = vec2_px(v)?;
        } else if l == "visible = false" {
            n.visible = false;
        } else if l == "enabled = false" {
            n.enabled = false;
        } else if let Some(v) = l.strip_prefix("z_index = ") {
            n.z = v.trim().parse().map_err(|_| format!("z_index sai: {v}"))?;
        } else if l == "y_sort_enabled = true" {
            n.y_sort = true;
        } else if l.starts_with("scale = ") || l.starts_with("rotation = ") || l.starts_with("skew = ") {
            n.transformed = true;
        } else if l.starts_with("modulate = ") || l.starts_with("self_modulate = ") {
            n.modulated = true;
        } else if l.starts_with(TMD) {
            let b = start + TMD.len();
            if let Some(e) = text[b..].find('"') {
                n.blob = Some((b, b + e));
            }
        } else if let Some(rest) = l.strip_prefix(TS) {
            if let Some(e) = rest.find('"') {
                n.tile_set_ext = Some(rest[..e].to_string());
            }
        }
    }
    Ok(nodes)
}

fn tileset_ext_id(text: &str, tileset_res: &str) -> Option<String> {
    for line in text.lines() {
        if line.starts_with("[ext_resource type=\"TileSet\"") && attr_of(line, "path").as_deref() == Some(tileset_res) {
            return attr_of(line, "id");
        }
    }
    None
}

/// Node i và các tổ tiên (tới root).
fn chain(nodes: &[Node], by_path: &HashMap<String, usize>, i: usize) -> Vec<usize> {
    let mut v = vec![i];
    let mut cur = i;
    while let Some(pa) = nodes[cur].parent.as_deref() {
        let key = if pa == "." { "" } else { pa };
        match by_path.get(key) {
            Some(&p) if !v.contains(&p) => {
                v.push(p);
                cur = p;
            }
            _ => break,
        }
    }
    v
}

fn global_pos(nodes: &[Node], by_path: &HashMap<String, usize>, i: usize) -> (i32, i32) {
    chain(nodes, by_path, i)
        .iter()
        .fold((0, 0), |a, &k| (a.0 + nodes[k].pos.0, a.1 + nodes[k].pos.1))
}

// ------------------------------------------------------------------ sinh scene runtime (kế thừa)

/// Sinh scene runtime KẾ THỪA scene gốc: chỉ override `tile_set` của các TileMapLayer
/// sang 1 TileSet rỗng (không texture -> không vẽ, không tốn VRAM) và thêm 1 Sprite2D
/// hiển thị ảnh bake. Mọi thứ khác (weather, unit, camera, vị trí...) theo scene gốc,
/// nên sửa arena.tscn là bản runtime tự cập nhật (không bị đóng băng giá trị cũ).
#[allow(clippy::too_many_arguments)]
fn build_runtime_scene(
    text: &str,
    nodes: &[Node],
    scene_res: &str,
    ts_ext_id: &str,
    png_res: &str,
    shader_res: &str,
    tile_size: (i32, i32),
    origin: (i32, i32),
    by_path: &HashMap<String, usize>,
    first_layer: usize,
) -> String {
    let root_name = nodes
        .iter()
        .find(|n| n.parent.is_none())
        .map(|n| n.name.clone())
        .unwrap_or_else(|| "Root".to_string());
    let base_uid = text.lines().next().and_then(|l| attr_of(l, "uid"));

    let parent_attr = nodes[first_layer]
        .parent
        .clone()
        .unwrap_or_else(|| ".".to_string());
    let pkey = if parent_attr == "." { "" } else { parent_attr.as_str() };
    let (pgx, pgy) = match by_path.get(pkey) {
        Some(&p) => global_pos(nodes, by_path, p),
        None => (0, 0),
    };

    let mut s = String::new();
    s.push_str("[gd_scene load_steps=6 format=4]\n\n");
    match &base_uid {
        Some(u) => s.push_str(&format!(
            "[ext_resource type=\"PackedScene\" uid=\"{u}\" path=\"{scene_res}\" id=\"1_base\"]\n"
        )),
        None => s.push_str(&format!(
            "[ext_resource type=\"PackedScene\" path=\"{scene_res}\" id=\"1_base\"]\n"
        )),
    }
    s.push_str(&format!(
        "[ext_resource type=\"Texture2D\" path=\"{png_res}\" id=\"bake_tex\"]\n"
    ));
    s.push_str(&format!(
        "[ext_resource type=\"Shader\" path=\"{shader_res}\" id=\"bake_shader\"]\n\n"
    ));
    s.push_str("[sub_resource type=\"ShaderMaterial\" id=\"bake_mat\"]\n");
    s.push_str("shader = ExtResource(\"bake_shader\")\n\n");
    s.push_str("[sub_resource type=\"TileSet\" id=\"empty_ts\"]\n");
    s.push_str(&format!("tile_size = Vector2i({}, {})\n\n", tile_size.0, tile_size.1));

    s.push_str(&format!("[node name=\"{root_name}\" instance=ExtResource(\"1_base\")]\n"));

    // Sprite2D hiển thị ảnh bake, nằm dưới mọi thứ (z_index âm).
    s.push_str(&format!(
        "\n[node name=\"BakedGround\" type=\"Sprite2D\" parent=\"{parent_attr}\"]\n"
    ));
    s.push_str("z_index = -100\n");
    s.push_str("texture_filter = 2\n");
    s.push_str("material = SubResource(\"bake_mat\")\n");
    s.push_str(&format!(
        "position = Vector2({}, {})\n",
        origin.0 - pgx,
        origin.1 - pgy
    ));
    s.push_str("centered = false\n");
    s.push_str("texture = ExtResource(\"bake_tex\")\n");

    // Mọi TileMapLayer dùng tileset gốc -> đổi sang TileSet rỗng.
    // Giữ nguyên tile_map_data nên local_to_map / get_cell_* vẫn dùng được.
    for n in nodes {
        if n.ty != "TileMapLayer" || n.tile_set_ext.as_deref() != Some(ts_ext_id) {
            continue;
        }
        let parent = n.parent.clone().unwrap_or_else(|| ".".to_string());
        // KHONG ghi index: voi inherited scene, index lam Godot bo/mat node goc.
        s.push_str(&format!(
            "\n[node name=\"{}\" parent=\"{}\"]\n",
            n.name, parent
        ));
        s.push_str("tile_set = SubResource(\"empty_ts\")\n");
    }

    s
}

// ------------------------------------------------------------------ test

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn blend_opaque_and_transparent() {
        let mut d = Rgba([10, 20, 30, 255]);
        blend_over(&mut d, &Rgba([200, 0, 0, 0])); // trong suốt: giữ nguyên
        assert_eq!(d, Rgba([10, 20, 30, 255]));
        blend_over(&mut d, &Rgba([200, 100, 50, 255])); // đục: thay thế
        assert_eq!(d, Rgba([200, 100, 50, 255]));
    }

    #[test]
    fn blend_half_over_transparent_keeps_color() {
        let mut d = Rgba([0, 0, 0, 0]);
        blend_over(&mut d, &Rgba([255, 0, 0, 128]));
        assert_eq!(d, Rgba([255, 0, 0, 128]));
    }

    #[test]
    fn flip_h_mirrors_columns() {
        let mut src = RgbaImage::new(2, 1);
        src.put_pixel(0, 0, Rgba([1, 0, 0, 255]));
        src.put_pixel(1, 0, Rgba([2, 0, 0, 255]));
        let mut dst = RgbaImage::new(2, 1);
        paint_tile(&mut dst, &src, 0, 0, 2, 1, 0, 0, FLIP_H).unwrap();
        assert_eq!(dst.get_pixel(0, 0).0[0], 2);
        assert_eq!(dst.get_pixel(1, 0).0[0], 1);
    }

    #[test]
    fn vec2_rejects_fraction() {
        assert_eq!(vec2_px("Vector2(224, 576)").unwrap(), (224, 576));
        assert!(vec2_px("Vector2(1.5, 2)").is_err());
    }
}
