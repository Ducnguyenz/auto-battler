//! tileset_pack: ghép các tile ĐANG DÙNG của một Godot TileSet vào 1 atlas nhỏ.
//!
//! Vấn đề: Godot nạp cả ảnh atlas gốc (320x704, 416x2656...) dù chỉ dùng vài ô
//! -> tốn VRAM. Tool này đọc tileset.tres + các scene (.tscn), tìm đúng những tile
//! được đặt trên TileMapLayer, cắt từng ô rồi ghép vào 1 atlas nhỏ, xuất:
//!   <out>/tileset_packed.png   atlas chỉ chứa các tile đó
//!   <out>/tileset_packed.tres  TileSet mới (1 atlas source id 0, giữ terrain/thuộc tính)
//!   <scene>_packed.tscn        bản sao scene với tile_map_data dịch lại, trỏ TileSet mới
//! File gốc KHÔNG bị sửa.
//!
//! Port từ reference `tileset_pack` (bản CLI) sang thư viện để gọi từ GDScript.

use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::fs;
use std::path::{Path, PathBuf};

use base64::{engine::general_purpose::STANDARD, Engine as _};
use image::{imageops, RgbaImage};

type Res<T> = Result<T, String>;

// ------------------------------------------------------------------ dữ liệu

pub(crate) struct Atlas {
    pub(crate) texture: String,                  // đường dẫn res:// của ảnh
    pub(crate) size: (i32, i32),      // texture_region_size
    pub(crate) margins: (i32, i32),
    pub(crate) sep: (i32, i32),                  // separation
    pub(crate) tiles: BTreeSet<(i32, i32, i32)>, // (ax, ay, alt) các tile có khai báo
    pub(crate) props: BTreeMap<(i32, i32, i32), Vec<(String, String)>>, // thuộc tính (terrain...)
}

impl Atlas {
    fn new() -> Self {
        Atlas {
            texture: String::new(),
            size: (16, 16),
            margins: (0, 0),
            sep: (0, 0),
            tiles: BTreeSet::new(),
            props: BTreeMap::new(),
        }
    }
}

pub(crate) struct TileSetData {
    pub(crate) atlases: BTreeMap<i32, Atlas>, // theo source id
    pub(crate) main_lines: Vec<String>, // dòng trong [resource], trừ sources/*
    pub(crate) tile_size: (i32, i32),
}

enum Sec {
    None,
    Atlas(String),
    Main,
}

/// Một ô trong tile_map_data (12 byte, little-endian).
#[derive(Clone, Copy)]
pub(crate) struct Cell {
    pub(crate) x: i16,
    pub(crate) y: i16,
    pub(crate) src: u16,
    pub(crate) ax: u16,
    pub(crate) ay: u16,
    pub(crate) alt: u16, // chứa cờ lật/xoay (vd 4096 = flip_h), giữ nguyên khi dịch
}

// ------------------------------------------------------------------ tiện ích văn bản

/// Lấy ` key="value"`. Có khoảng trắng phía trước để `id=` không khớp nhầm `uid=`.
fn attr(line: &str, key: &str) -> Option<String> {
    let k = format!(" {key}=\"");
    let i = line.find(&k)? + k.len();
    let j = line[i..].find('"')? + i;
    Some(line[i..j].to_string())
}

fn between_quotes(s: &str) -> Res<&str> {
    let a = s.find('"').ok_or("thiếu dấu nháy")?;
    let b = s.rfind('"').ok_or("thiếu dấu nháy")?;
    if b <= a {
        return Err("chuỗi sai định dạng".into());
    }
    Ok(&s[a + 1..b])
}

/// "Vector2i(32, 32)" -> (32, 32)
fn vec2i(s: &str) -> Res<(i32, i32)> {
    let a = s.find('(').ok_or("thiếu '('")?;
    let b = s.find(')').ok_or("thiếu ')'")?;
    let mut it = s[a + 1..b].split(',');
    let x = it.next().ok_or("thiếu x")?.trim().parse::<i32>().map_err(|e| e.to_string())?;
    let y = it.next().ok_or("thiếu y")?.trim().parse::<i32>().map_err(|e| e.to_string())?;
    Ok((x, y))
}

/// "3:2/0/terrain = 1" -> (3, 2, 0, "terrain", "1"); "3:2/0 = 0" -> (3, 2, 0, "", "0")
fn parse_tile_line(line: &str) -> Option<(i32, i32, i32, String, String)> {
    let (left, val) = line.split_once(" = ")?;
    let (head, rest) = left.split_once('/')?;
    let (xs, ys) = head.split_once(':')?;
    let ax: i32 = xs.parse().ok()?;
    let ay: i32 = ys.parse().ok()?;
    let (alt_s, prop) = match rest.split_once('/') {
        Some((a, p)) => (a, p),
        None => (rest, ""),
    };
    let alt: i32 = alt_s.parse().ok()?;
    Some((ax, ay, alt, prop.to_string(), val.to_string()))
}

/// `res://a/b` -> `<root>/a/b`; đường dẫn thường giữ nguyên.
pub fn res_to_fs(root: &Path, res: &str) -> PathBuf {
    match res.strip_prefix("res://") {
        Some(r) => root.join(r),
        None => PathBuf::from(res),
    }
}

// ------------------------------------------------------------------ đọc tileset.tres

pub(crate) fn parse_tileset(path: &Path) -> Res<TileSetData> {
    let text = fs::read_to_string(path).map_err(|e| format!("không đọc được {}: {e}", path.display()))?;
    let mut ext: HashMap<String, String> = HashMap::new();
    let mut subs: HashMap<String, Atlas> = HashMap::new();
    let mut src_map: BTreeMap<i32, String> = BTreeMap::new();
    let mut main_lines: Vec<String> = Vec::new();
    let mut tile_size: Option<(i32, i32)> = None;
    let mut sec = Sec::None;

    for line in text.lines() {
        if line.starts_with('[') {
            sec = Sec::None;
            if line.starts_with("[ext_resource") {
                if let (Some(id), Some(p)) = (attr(line, "id"), attr(line, "path")) {
                    ext.insert(id, p);
                }
            } else if line.starts_with("[sub_resource type=\"TileSetAtlasSource\"") {
                let id = attr(line, "id").ok_or("sub_resource thiếu id")?;
                subs.insert(id.clone(), Atlas::new());
                sec = Sec::Atlas(id);
            } else if line.starts_with("[resource]") {
                sec = Sec::Main;
            }
            continue;
        }
        if line.trim().is_empty() {
            continue;
        }
        match &sec {
            Sec::Atlas(id) => {
                let a = subs.get_mut(id).ok_or("atlas không tồn tại")?;
                if let Some(v) = line.strip_prefix("texture = ") {
                    a.texture = between_quotes(v)?.to_string();
                } else if let Some(v) = line.strip_prefix("texture_region_size = ") {
                    a.size = vec2i(v)?;
                } else if let Some(v) = line.strip_prefix("margins = ") {
                    a.margins = vec2i(v)?;
                } else if let Some(v) = line.strip_prefix("separation = ") {
                    a.sep = vec2i(v)?;
                } else if let Some((ax, ay, alt, prop, val)) = parse_tile_line(line) {
                    if prop.is_empty() {
                        a.tiles.insert((ax, ay, alt));
                    } else if prop.starts_with("size_in_atlas") {
                        return Err("TileSet có tile nhiều ô (size_in_atlas), tool chưa hỗ trợ".into());
                    } else {
                        a.props.entry((ax, ay, alt)).or_default().push((prop, val));
                    }
                }
            }
            Sec::Main => {
                if let Some(v) = line.strip_prefix("sources/") {
                    let (n, rest) = v.split_once(' ').ok_or("dòng sources/ sai định dạng")?;
                    let n: i32 = n.parse().map_err(|_| "id source không phải số")?;
                    src_map.insert(n, between_quotes(rest)?.to_string());
                } else {
                    if let Some(v) = line.strip_prefix("tile_size = ") {
                        tile_size = Some(vec2i(v)?);
                    }
                    main_lines.push(line.to_string());
                }
            }
            Sec::None => {}
        }
    }

    let tile_size = tile_size.ok_or("TileSet thiếu tile_size")?;
    let mut atlases = BTreeMap::new();
    for (sid, sub) in src_map {
        let mut a = subs
            .remove(&sub)
            .ok_or_else(|| format!("source {sid} trỏ tới sub_resource không tồn tại: {sub}"))?;
        let tex_path = ext.get(&a.texture).cloned().unwrap_or_else(|| a.texture.clone());
        a.texture = tex_path;
        atlases.insert(sid, a);
    }
    Ok(TileSetData { atlases, main_lines, tile_size })
}

// ------------------------------------------------------------------ tile_map_data

const KEY: &str = "tile_map_data = PackedByteArray(\"";

/// Vị trí (start, end) của chuỗi base64 trong từng tile_map_data của scene.
fn tilemap_blobs(text: &str) -> Vec<(usize, usize)> {
    let mut out = Vec::new();
    let mut i = 0;
    while let Some(p) = text[i..].find(KEY) {
        let s = i + p + KEY.len();
        let Some(e) = text[s..].find('"') else { break };
        out.push((s, s + e));
        i = s + e;
    }
    out
}

pub(crate) fn decode_cells(b64: &str) -> Res<Vec<Cell>> {
    let raw = STANDARD.decode(b64).map_err(|e| format!("base64 sai: {e}"))?;
    if raw.len() < 2 {
        return Err("tile_map_data rỗng".into());
    }
    let ver = u16::from_le_bytes([raw[0], raw[1]]);
    if ver != 0 {
        return Err(format!("tile_map_data version {ver} chưa được hỗ trợ (chỉ hỗ trợ 0)"));
    }
    let body = &raw[2..];
    if body.len() % 12 != 0 {
        return Err("độ dài tile_map_data không chia hết cho 12".into());
    }
    Ok(body
        .chunks_exact(12)
        .map(|c| Cell {
            x: i16::from_le_bytes([c[0], c[1]]),
            y: i16::from_le_bytes([c[2], c[3]]),
            src: u16::from_le_bytes([c[4], c[5]]),
            ax: u16::from_le_bytes([c[6], c[7]]),
            ay: u16::from_le_bytes([c[8], c[9]]),
            alt: u16::from_le_bytes([c[10], c[11]]),
        })
        .collect())
}

fn encode_cells(cells: &[Cell]) -> String {
    let mut buf: Vec<u8> = Vec::with_capacity(2 + cells.len() * 12);
    buf.extend_from_slice(&0u16.to_le_bytes()); // version 0
    for c in cells {
        buf.extend_from_slice(&c.x.to_le_bytes());
        buf.extend_from_slice(&c.y.to_le_bytes());
        buf.extend_from_slice(&c.src.to_le_bytes());
        buf.extend_from_slice(&c.ax.to_le_bytes());
        buf.extend_from_slice(&c.ay.to_le_bytes());
        buf.extend_from_slice(&c.alt.to_le_bytes());
    }
    STANDARD.encode(buf)
}

/// Một khối [node ...] trong scene: tên, parent, thứ tự trong parent,
/// vị trí các blob tile_map_data, và id ext_resource của tile_set.
struct SceneNode {
    name: String,
    parent: String,
    index: i32,
    blobs: Vec<(usize, usize)>,
    tile_set_ext: Option<String>,
}

/// Bóc các khối node của scene để sinh inherited scene.
fn parse_nodes(text: &str) -> Vec<SceneNode> {
    let mut nodes: Vec<SceneNode> = Vec::new();
    let mut counts: HashMap<String, i32> = HashMap::new();
    let mut cur: Option<usize> = None;
    let mut off = 0usize;
    const TMD: &str = "tile_map_data = PackedByteArray(\"";
    const TS: &str = "tile_set = ExtResource(\"";
    for line in text.split_inclusive('\n') {
        let start = off;
        off += line.len();
        if line.starts_with("[node ") {
            let name = attr(line, "name").unwrap_or_default();
            let parent = attr(line, "parent").unwrap_or_default();
            let idx = *counts.get(&parent).unwrap_or(&0);
            counts.insert(parent.clone(), idx + 1);
            nodes.push(SceneNode { name, parent, index: idx, blobs: Vec::new(), tile_set_ext: None });
            cur = Some(nodes.len() - 1);
        } else if line.starts_with(TMD) {
            if let Some(i) = cur {
                let b = start + TMD.len();
                if let Some(e) = text[b..].find('"') {
                    nodes[i].blobs.push((b, b + e));
                }
            }
        } else if let Some(rest) = line.strip_prefix(TS) {
            if let Some(i) = cur {
                if let Some(e) = rest.find('"') {
                    nodes[i].tile_set_ext = Some(rest[..e].to_string());
                }
            }
        }
    }
    nodes
}

/// id ext_resource của TileSet có `path` bằng đường dẫn tileset nguồn.
fn tileset_ext_id(text: &str, tileset_res: &str) -> Option<String> {
    for line in text.lines() {
        if line.starts_with("[ext_resource type=\"TileSet\"")
            && attr(line, "path").as_deref() == Some(tileset_res)
        {
            return attr(line, "id");
        }
    }
    None
}

/// uid trong header .tscn (giữ lại để tham chiếu không đổi).
fn existing_uid(path: &Path) -> Option<String> {
    let text = fs::read_to_string(path).ok()?;
    attr(text.lines().next()?, "uid")
}

// ------------------------------------------------------------------ API

/// Kết quả một lần pack (để trả về cho GDScript).
pub struct Report {
    pub tiles: usize,
    pub src_images: usize,
    pub atlas_w: u32,
    pub atlas_h: u32,
    pub vram_mib: f64,
    pub png_res: String,
    pub tres_res: String,
    pub scenes: Vec<String>,
}

/// Thống kê trước khi ghi (không tạo file).
pub struct Info {
    pub tiles: usize,
    pub src_images: usize,
    pub cols: u32,
    pub rows: u32,
    pub atlas_w: u32,
    pub atlas_h: u32,
    pub vram_before_mib: f64,
    pub vram_after_mib: f64,
}

struct Plan {
    ts: TileSetData,
    order: Vec<(u16, u16, u16)>,
    new_xy: HashMap<(u16, u16, u16), (u16, u16)>,
    cols: u32,
    rows: u32,
    scenes: Vec<(String, String)>,
    tex_paths: BTreeSet<PathBuf>,
}

/// Đọc tileset + scene, gom tile đang dùng và tính layout atlas mới.
fn plan(project: &Path, tileset: &str, scenes_in: &[String], cols: u32) -> Res<Plan> {
    let ts = parse_tileset(&res_to_fs(project, tileset))?;
    let (tw, th) = (ts.tile_size.0 as u32, ts.tile_size.1 as u32);
    if tw == 0 || th == 0 {
        return Err("tile_size không hợp lệ".into());
    }

    // 1) gom tile đang dùng: (source, ax, ay). alt của ô chỉ chứa cờ lật/xoay nên giữ nguyên.
    let mut scenes: Vec<(String, String)> = Vec::new();
    let mut used: BTreeSet<(u16, u16, u16)> = BTreeSet::new();
    for sp in scenes_in {
        let p = res_to_fs(project, sp);
        let text = fs::read_to_string(&p).map_err(|e| format!("không đọc được {}: {e}", p.display()))?;
        for (s, e) in tilemap_blobs(&text) {
            for c in decode_cells(&text[s..e])? {
                used.insert((c.src, c.ax, c.ay));
            }
        }
        scenes.push((sp.clone(), text));
    }
    if used.is_empty() {
        return Err("Không tìm thấy ô tile nào trong các scene".into());
    }

    // mọi tile đã dùng phải tồn tại trong TileSet và có kích thước đúng 1 ô
    let mut missing: Vec<(u16, u16, u16)> = Vec::new();
    for &(src, ax, ay) in &used {
        match ts.atlases.get(&(src as i32)) {
            Some(a) if a.tiles.contains(&(ax as i32, ay as i32, 0)) => {
                if a.size != ts.tile_size {
                    return Err(format!(
                        "source {src}: texture_region_size {:?} khác tile_size {:?}, tool chưa hỗ trợ",
                        a.size, ts.tile_size
                    ));
                }
            }
            _ => missing.push((src, ax, ay)),
        }
    }
    if !missing.is_empty() {
        missing.truncate(5);
        return Err(format!("Có ô trỏ tới tile không tồn tại trong TileSet (source, ax, ay): {missing:?}"));
    }

    // 2) layout atlas mới (BTreeSet đã sắp theo source, ax, ay)
    let order: Vec<(u16, u16, u16)> = used.iter().copied().collect();
    let cols = cols.min(order.len() as u32).max(1);
    let rows = (order.len() as u32).div_ceil(cols);
    let mut new_xy: HashMap<(u16, u16, u16), (u16, u16)> = HashMap::new();
    for (i, t) in order.iter().enumerate() {
        new_xy.insert(*t, ((i as u32 % cols) as u16, (i as u32 / cols) as u16));
    }

    let tex_paths: BTreeSet<PathBuf> = order
        .iter()
        .map(|&(src, _, _)| res_to_fs(project, &ts.atlases[&(src as i32)].texture))
        .collect();

    Ok(Plan { ts, order, new_xy, cols, rows, scenes, tex_paths })
}

fn tex_size(p: &Path) -> Option<(u32, u32)> {
    image::image_dimensions(p).ok()
}

/// Chỉ phân tích, không ghi file.
pub fn analyze(project: &Path, tileset: &str, scenes: &[String], cols: u32) -> Res<Info> {
    let p = plan(project, tileset, scenes, cols)?;
    let (tw, th) = (p.ts.tile_size.0 as u32, p.ts.tile_size.1 as u32);
    let mut before: u64 = 0;
    for tp in &p.tex_paths {
        if let Some((w, h)) = tex_size(tp) {
            before += w as u64 * h as u64 * 4;
        }
    }
    let (aw, ah) = (p.cols * tw, p.rows * th);
    Ok(Info {
        tiles: p.order.len(),
        src_images: p.tex_paths.len(),
        cols: p.cols,
        rows: p.rows,
        atlas_w: aw,
        atlas_h: ah,
        vram_before_mib: before as f64 / 1_048_576.0,
        vram_after_mib: (aw as u64 * ah as u64 * 4) as f64 / 1_048_576.0,
    })
}

/// Ghép tile + ghi atlas/tileset/scene mới.
pub fn pack(project: &Path, tileset: &str, scenes: &[String], out: &str, cols: u32) -> Res<Report> {
    let p = plan(project, tileset, scenes, cols)?;
    let ts = &p.ts;
    let (tw, th) = (ts.tile_size.0 as u32, ts.tile_size.1 as u32);

    // 3) ghép ảnh
    let mut atlas_img = RgbaImage::new(p.cols * tw, p.rows * th);
    let mut tex_cache: HashMap<PathBuf, RgbaImage> = HashMap::new();
    let mut src_images: BTreeSet<PathBuf> = BTreeSet::new();
    for &(src, ax, ay) in &p.order {
        let at = &ts.atlases[&(src as i32)];
        let tex_path = res_to_fs(project, &at.texture);
        src_images.insert(tex_path.clone());
        if !tex_cache.contains_key(&tex_path) {
            let img = image::open(&tex_path)
                .map_err(|e| format!("không mở được ảnh {}: {e}", tex_path.display()))?
                .to_rgba8();
            tex_cache.insert(tex_path.clone(), img);
        }
        let img = &tex_cache[&tex_path];
        let px = at.margins.0 + ax as i32 * (at.size.0 + at.sep.0);
        let py = at.margins.1 + ay as i32 * (at.size.1 + at.sep.1);
        if px < 0 || py < 0 || (px as u32 + tw) > img.width() || (py as u32 + th) > img.height() {
            return Err(format!(
                "Tile ({src}, {ax}, {ay}) nằm ngoài ảnh {} ({}x{})",
                tex_path.display(),
                img.width(),
                img.height()
            ));
        }
        let tile = imageops::crop_imm(img, px as u32, py as u32, tw, th).to_image();
        let (nx, ny) = p.new_xy[&(src, ax, ay)];
        imageops::replace(&mut atlas_img, &tile, (nx as u32 * tw) as i64, (ny as u32 * th) as i64);
    }

    let out_res = out.trim_end_matches('/').to_string();
    let png_res = format!("{out_res}/tileset_packed.png");
    let tres_res = format!("{out_res}/tileset_packed.tres");
    fs::create_dir_all(res_to_fs(project, &out_res)).map_err(|e| e.to_string())?;
    atlas_img
        .save(res_to_fs(project, &png_res))
        .map_err(|e| format!("không ghi được PNG: {e}"))?;

    // 4) TileSet mới (giữ terrain/thuộc tính của tile đã dùng, dịch toạ độ sang atlas mới)
    let mut t = String::new();
    t.push_str("[gd_resource type=\"TileSet\" format=3]\n\n");
    t.push_str(&format!("[ext_resource type=\"Texture2D\" path=\"{png_res}\" id=\"1_packed\"]\n\n"));
    t.push_str("[sub_resource type=\"TileSetAtlasSource\" id=\"TileSetAtlasSource_packed\"]\n");
    t.push_str("texture = ExtResource(\"1_packed\")\n");
    t.push_str(&format!("texture_region_size = Vector2i({}, {})\n", ts.tile_size.0, ts.tile_size.1));
    for &(src, ax, ay) in &p.order {
        let (nx, ny) = p.new_xy[&(src, ax, ay)];
        t.push_str(&format!("{nx}:{ny}/0 = 0\n"));
        if let Some(list) = ts.atlases[&(src as i32)].props.get(&(ax as i32, ay as i32, 0)) {
            for (prop, val) in list {
                t.push_str(&format!("{nx}:{ny}/0/{prop} = {val}\n"));
            }
        }
    }
    t.push_str("\n[resource]\n");
    for l in &ts.main_lines {
        t.push_str(l);
        t.push('\n');
    }
    t.push_str("sources/0 = SubResource(\"TileSetAtlasSource_packed\")\n");
    fs::write(res_to_fs(project, &tres_res), t).map_err(|e| format!("không ghi được .tres: {e}"))?;

    // 5) scene KẾ THỪA: chỉ override tile_map_data + tile_set, mọi thứ khác
    //    (weather, unit, camera, vị trí...) lấy theo scene gốc -> sửa scene gốc
    //    là bản packed tự cập nhật, không bị "đóng băng" giá trị cũ.
    let mut written: Vec<String> = Vec::new();
    for (sp, text) in &p.scenes {
        let nodes = parse_nodes(text);
        let ts_ext_id = tileset_ext_id(text, tileset);
        let src_fs = res_to_fs(project, sp);
        let stem = src_fs.file_stem().and_then(|s| s.to_str()).unwrap_or("scene");
        let ext = src_fs.extension().and_then(|s| s.to_str()).unwrap_or("tscn");
        let out_fs = src_fs.with_file_name(format!("{stem}_packed.{ext}"));

        let base_uid = existing_uid(&src_fs);
        let out_uid = existing_uid(&out_fs);

        let mut sc = String::new();
        match &out_uid {
            Some(u) => sc.push_str(&format!("[gd_scene load_steps=3 format=4 uid=\"{u}\"]\n\n")),
            None => sc.push_str("[gd_scene load_steps=3 format=4]\n\n"),
        }
        match &base_uid {
            Some(u) => sc.push_str(&format!(
                "[ext_resource type=\"PackedScene\" uid=\"{u}\" path=\"{sp}\" id=\"1_base\"]\n")),
            None => sc.push_str(&format!(
                "[ext_resource type=\"PackedScene\" path=\"{sp}\" id=\"1_base\"]\n")),
        }
        sc.push_str(&format!("[ext_resource type=\"TileSet\" path=\"{tres_res}\" id=\"2_packed\"]\n"));

        let root_name = nodes
            .iter()
            .find(|n| n.parent.is_empty())
            .map(|n| n.name.clone())
            .unwrap_or_else(|| "Arena".to_string());
        sc.push_str(&format!("\n[node name=\"{root_name}\" instance=ExtResource(\"1_base\")]\n"));

        for n in &nodes {
            if n.blobs.is_empty() || n.parent.is_empty() {
                continue;
            }
            // chỉ override node đang thật sự dùng tileset nguồn
            if let Some(want) = &ts_ext_id {
                if n.tile_set_ext.as_deref() != Some(want.as_str()) {
                    continue;
                }
            }
            if n.blobs.len() != 1 {
                return Err(format!(
                    "node '{}' có {} khối tile_map_data, tool chỉ hỗ trợ 1",
                    n.name, n.blobs.len()
                ));
            }
            let (bs, be) = n.blobs[0];
            let cells = decode_cells(&text[bs..be])?;
            let remapped: Vec<Cell> = cells
                .iter()
                .map(|c| {
                    let (nx, ny) = p.new_xy[&(c.src, c.ax, c.ay)];
                    Cell { x: c.x, y: c.y, src: 0, ax: nx, ay: ny, alt: c.alt }
                })
                .collect();
            sc.push_str(&format!(
                "\n[node name=\"{}\" parent=\"{}\" index=\"{}\"]\n",
                n.name, n.parent, n.index
            ));
            sc.push_str(&format!("tile_map_data = PackedByteArray(\"{}\")\n", encode_cells(&remapped)));
            sc.push_str("tile_set = ExtResource(\"2_packed\")\n");
        }

        fs::write(&out_fs, sc).map_err(|e| format!("không ghi được {}: {e}", out_fs.display()))?;
        let out_res_path = sp
            .rsplit_once('/')
            .map(|(dir, _)| format!("{dir}/{stem}_packed.{ext}"))
            .unwrap_or_else(|| format!("{stem}_packed.{ext}"));
        written.push(out_res_path);
    }

    let (aw, ah) = (atlas_img.width(), atlas_img.height());
    Ok(Report {
        tiles: p.order.len(),
        src_images: src_images.len(),
        atlas_w: aw,
        atlas_h: ah,
        vram_mib: (aw as u64 * ah as u64 * 4) as f64 / 1_048_576.0,
        png_res,
        tres_res,
        scenes: written,
    })
}
