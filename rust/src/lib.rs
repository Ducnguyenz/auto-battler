// godot_rust_template — spinning logo (tối giản, theo cấu trúc demo gdext).
// Rust định nghĩa node `Main` (extends Node2D), tự xoay Sprite2D con mỗi frame.

use godot::classes::Sprite2D;
use godot::prelude::*;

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
