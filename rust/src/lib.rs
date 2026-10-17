// godot_rust_template — Rust extension cho project Auto Battler.
//
// Gồm:
//   - `Main`          : node xoay logo (theo demo gdext).
//   - `TilesetPacker` : ghép tile ĐANG DÙNG của TileSet vào 1 atlas nhỏ
//                       (cắt ô dùng, bỏ phần ảnh không dùng) để giảm VRAM.

mod tileset_pack;
mod arena_bake;
mod arena_baker;

use godot::classes::Sprite2D;
use godot::prelude::*;
use std::path::PathBuf;

struct GodotRustTemplate;

#[gdextension]
unsafe impl ExtensionLibrary for GodotRustTemplate {}

/// Node gốc — Rust điều khiển node này (giống `main_scene.rs` trong demo gdext).
#[derive(GodotClass)]
#[class(base=Node2D)]
pub struct Main {
    /// Sprite2D con (tên "Icon") — tham chiếu node khi ready.
    icon: OnReady<Gd<Sprite2D>>,
    /// Vị trí xoay (radian).
    angle: f32,
    base: Base<Node2D>,
}

#[godot_api]
impl INode2D for Main {
    fn init(base: Base<Node2D>) -> Self {
        Self {
            // Đọc node con "Icon" từ scene. OnReady defer khi ready.
            icon: OnReady::from_node("Icon"),
            angle: 0.0,
            base,
        }
    }

    fn process(&mut self, delta: f64) {
        // Xoay logo mặc định Godot 60°/giây.
        self.angle += 60.0f32.to_radians() * delta as f32;
        self.icon.set_rotation(self.angle);
    }
}

fn scene_list(scenes: &PackedStringArray) -> Vec<String> {
    scenes.to_vec().into_iter().map(|s| s.to_string()).collect()
}

/// Ghép tile đang dùng của một Godot TileSet thành atlas nhỏ, giảm VRAM.
///
/// Dùng từ GDScript:
/// ```gdscript
/// var tp := TilesetPacker.new()
/// var info := tp.analyze("E:/.../godot", "res://scenes/arena/tileset.tres",
///     ["res://scenes/arena/arena.tscn"], 16)
/// print(info)   # tiles, vram_before_mib, vram_after_mib
/// var rep := tp.pack("E:/.../godot", "res://scenes/arena/tileset.tres",
///     ["res://scenes/arena/arena.tscn"], "res://scenes/arena/packed", 16)
/// print(rep)
/// ```
///
/// File gốc KHÔNG bị sửa: tool ghi `tileset_packed.png`, `tileset_packed.tres`
/// và `<scene>_packed.tscn` (trỏ tileset mới, tile_map_data đã dịch).
#[derive(GodotClass)]
#[class(base=RefCounted, tool)]
pub struct TilesetPacker {
    base: Base<RefCounted>,
}

#[godot_api]
impl IRefCounted for TilesetPacker {
    fn init(base: Base<RefCounted>) -> Self {
        Self { base }
    }
}

#[godot_api]
impl TilesetPacker {
    /// Phân tích trước khi ghi: đếm tile dùng, kích thước atlas mới, VRAM trước/sau.
    #[func]
    fn analyze(
        &self,
        project_path: GString,
        tileset: GString,
        scenes: PackedStringArray,
        cols: i32,
    ) -> VarDictionary {
        let mut d = VarDictionary::new();
        let proj = PathBuf::from(project_path.to_string());
        let list = scene_list(&scenes);
        match tileset_pack::analyze(&proj, &tileset.to_string(), &list, cols.max(1) as u32) {
            Ok(i) => {
                d.set("ok", true);
                d.set("tiles", i.tiles as i64);
                d.set("src_images", i.src_images as i64);
                d.set("cols", i.cols as i64);
                d.set("rows", i.rows as i64);
                d.set("atlas_w", i.atlas_w as i64);
                d.set("atlas_h", i.atlas_h as i64);
                d.set("vram_before_mib", i.vram_before_mib);
                d.set("vram_after_mib", i.vram_after_mib);
            }
            Err(e) => {
                d.set("ok", false);
                d.set("error", &Variant::from(GString::from(&e)));
            }
        }
        d
    }

    /// Ghép + ghi atlas/tileset/scene mới. `out_dir` là res:// hoặc đường dẫn tuyệt đối.
    /// Trả về: ok, tiles, src_images, atlas_w/h, vram_mib, png, tres, scenes (array).
    #[func]
    fn pack(
        &self,
        project_path: GString,
        tileset: GString,
        scenes: PackedStringArray,
        out_dir: GString,
        cols: i32,
    ) -> VarDictionary {
        let mut d = VarDictionary::new();
        let proj = PathBuf::from(project_path.to_string());
        let list = scene_list(&scenes);
        match tileset_pack::pack(&proj, &tileset.to_string(), &list, &out_dir.to_string(), cols.max(1) as u32) {
            Ok(r) => {
                d.set("ok", true);
                d.set("tiles", r.tiles as i64);
                d.set("src_images", r.src_images as i64);
                d.set("atlas_w", r.atlas_w as i64);
                d.set("atlas_h", r.atlas_h as i64);
                d.set("vram_mib", r.vram_mib);
                d.set("png", &Variant::from(GString::from(&r.png_res)));
                d.set("tres", &Variant::from(GString::from(&r.tres_res)));
                let mut arr = PackedStringArray::new();
                for s in &r.scenes {
                    let gs = GString::from(s);
                    arr.push(&gs);
                }
                d.set("scenes", &Variant::from(arr));
            }
            Err(e) => {
                d.set("ok", false);
                d.set("error", &Variant::from(GString::from(&e)));
            }
        }
        d
    }
}
