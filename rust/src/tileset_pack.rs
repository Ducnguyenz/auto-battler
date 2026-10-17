//! Đọc và parse Godot TileSet (.tres) — dùng chung cho `arena_bake`.
//!
//! Chỉ giữ phần **parse**: cấu trúc atlas, kích thước ô, và giải mã `tile_map_data`
//! của scene. Việc cắt/ghép ảnh do `arena_bake.rs` đảm nhiệm.
//!
//! (Trước đây module này còn có class `TilesetPacker` để cắt atlas nhỏ —
//! đã bỏ vì `arena_bake` đảm nhiệm luôn, không còn tool nào gọi tới.)

use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::fs;
use std::path::{Path, PathBuf};

use base64::{engine::general_purpose::STANDARD, Engine as _};

type Res<T> = Result<T, String>;

pub(crate) struct Atlas {
    /// Đường dẫn res:// của ảnh atlas
    pub(crate) texture: String,
    /// texture_region_size
    pub(crate) size: (i32, i32),
    /// margins
    pub(crate) margins: (i32, i32),
    /// separation
    pub(crate) sep: (i32, i32),
    /// (ax, ay, alt) các tile có khai báo trong atlas
    pub(crate) tiles: BTreeSet<(i32, i32, i32)>,
    /// Thuộc tính của từng tile (terrain, custom data...)
    pub(crate) props: BTreeMap<(i32, i32, i32), Vec<(String, String)>>,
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
    /// Atlas theo source id
    pub(crate) atlases: BTreeMap<i32, Atlas>,
    /// tile_size của cả TileSet
    pub(crate) tile_size: (i32, i32),
}

enum Sec {
    None,
    Atlas(String),
    Main,
}

/// Một ô trong `tile_map_data` (12 byte, little-endian).
#[derive(Clone, Copy)]
pub(crate) struct Cell {
    /// toạ độ ô trong lưới
    pub(crate) x: i16,
    /// toạ độ ô trong lưới
    pub(crate) y: i16,
    /// source id (atlas nào)
    pub(crate) src: u16,
    /// toạ độ ô trong atlas
    pub(crate) ax: u16,
    /// toạ độ ô trong atlas
    pub(crate) ay: u16,
    /// cờ lật/xoay (vd 4096 = flip_h)
    pub(crate) alt: u16,
}

// ------------------------------------------------------------------ tiện ích văn bản

/// Lấy giá trị thuộc tính dạng ` key="value"`. Có khoảng trắng phía trước để
/// `id=` không khớp nhầm `uid=`.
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
pub(crate) fn res_to_fs(root: &Path, res: &str) -> PathBuf {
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
        // ext_resource id -> path res:// thật
        let tex_path = ext.get(&a.texture).cloned().unwrap_or_else(|| a.texture.clone());
        a.texture = tex_path;
        atlases.insert(sid, a);
    }
    Ok(TileSetData { atlases, tile_size })
}

// ------------------------------------------------------------------ tile_map_data

/// Giải mã chuỗi base64 của `tile_map_data` thành danh sách ô.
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