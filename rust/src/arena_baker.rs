//! Lớp gdext mỏng gọi `arena_bake` từ GDScript (chạy được cả trong editor).
//! Toàn bộ logic nằm ở arena_bake.rs (thuần Rust, không phụ thuộc Godot).

use std::path::PathBuf;

use godot::classes::ProjectSettings;
use godot::prelude::*;

use crate::arena_bake::{bake, is_stale, BakeOptions};

/// `tool` bắt buộc: không có thì class không chạy trong editor -> EditorScript gọi không được.
#[derive(GodotClass)]
#[class(base=RefCounted, tool)]
pub struct ArenaBaker {
    base: Base<RefCounted>,
}

/// Thư mục gốc project trên đĩa.
fn project_root() -> PathBuf {
    let res: GString = "res://".into();
    PathBuf::from(ProjectSettings::singleton().globalize_path(&res).to_string())
}

/// PackedStringArray -> Vec<String>.
fn to_vec(a: &PackedStringArray) -> Vec<String> {
    a.to_vec().iter().map(|s| s.to_string()).collect()
}

#[godot_api]
impl IRefCounted for ArenaBaker {
    fn init(base: Base<RefCounted>) -> Self {
        Self { base }
    }
}

#[godot_api]
impl ArenaBaker {
    /// Bake scene -> ảnh + scene runtime. Trả về báo cáo (bắt đầu bằng "OK") hoặc "ERROR: ...".
    #[func]
    fn bake(
        &self,
        scene: GString,
        tileset: GString,
        png: GString,
        runtime_scene: GString,
        shader: GString,
        keep_grid: PackedStringArray,
        skip_layers: PackedStringArray,
    ) -> GString {
        let opts = BakeOptions { keep_grid: to_vec(&keep_grid), skip_layers: to_vec(&skip_layers) };
        let r = bake(
            &project_root(),
            &scene.to_string(),
            &tileset.to_string(),
            &png.to_string(),
            &runtime_scene.to_string(),
            &shader.to_string(),
            &opts,
        );
        match r {
            Ok(rep) => {
                let mut s = format!(
                    "OK: {} layer ({}) | {} o | anh {}x{} (~{:.2} MiB VRAM) | origin {:?}\n  -> {}\n  -> {}",
                    rep.layers.len(),
                    rep.layers.join(", "),
                    rep.cells,
                    rep.width,
                    rep.height,
                    rep.vram_mib,
                    rep.origin,
                    rep.png_res,
                    rep.runtime_scene_res
                );
                for w in &rep.warnings {
                    s.push_str(&format!("\n  ! {w}"));
                }
                GString::from(s.as_str())
            }
            Err(e) => GString::from(format!("ERROR: {e}").as_str()),
        }
    }

    /// true nếu scene/tileset gốc mới hơn scene runtime (dùng để nhắc bake lại).
    #[func]
    fn is_stale(&self, scene: GString, tileset: GString, runtime_scene: GString) -> bool {
        is_stale(
            &project_root(),
            &scene.to_string(),
            &tileset.to_string(),
            &runtime_scene.to_string(),
        )
    }
}
