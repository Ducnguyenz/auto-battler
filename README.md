# rust-godot-template

Template tối giản: **Godot 4.7 + Rust (gdext 0.5.5)** — một logo Godot mặc định xoay.
Cấu trúc **y hệt demo gdext** (`dodge-the-creeps`).

## Cấu trúc

```
godot-rust-template/
├── godot/                 # project Godot (res://)
│   ├── project.godot      # main scene = main.tscn
│   ├── main.tscn          # Main (Rust class) + Sprite2D "Icon"
│   ├── icon.svg           # logo Godot mặc định (xoay)
│   └── rust.gdextension   # khai báo DLL (entry gdext_rust_init)
├── rust/                  # crate Rust (gdext)
│   ├── .cargo/config.toml # target-dir -> godot/bin
│   ├── Cargo.toml
│   └── src/lib.rs         # class Main (Rust) tự xoay Sprite2D
└── build_rust.cmd / .sh   # build ra godot/bin/{debug,release}
```

## Chạy

```bash
# 1. Build Rust (DLL -> godot/bin/)
cd rust
cargo build               # debug  (F5 dùng bản này)
cargo build --release     # release

# 2. Mở godot/project.godot bằng Godot 4.7 → F5
```

> ⚠️ **Bắt buộc build debug** — Godot F5 mặc định dùng `windows.debug.x86_64`.
> ⚠️ DLL nằm trong `godot/bin/` (trong res://) để tránh lỗi `res://../../` không resolve.

## Cách hoạt động (y hệt chuẩn gdext)

- **Rust** định nghĩa class `Main` (extends Node2D, như `main_scene.rs` trong demo).
- `Main.process(delta)` tự xoay Sprite2D con "Icon" 60°/giây.
- **Godot** scene `main.tscn` chỉ khai báo `[node name="Main" type="Main"]` + Sprite2D con.

```rust
// rust/src/lib.rs (cốt lõi)
#[derive(GodotClass)]
#[class(base=Node2D)]
pub struct Main {
    icon: OnReady<Gd<Sprite2D>>,
    angle: f32,
    base: Base<Node2D>,
}
#[godot_api]
impl INode2D for Main {
    fn process(&mut self, delta: f64) {
        self.angle += 60.0f32.to_radians() * delta as f32;
        self.icon.set_rotation(self.angle);
    }
}
```

## Yêu cầu

- Godot 4.7.x
- Rust MinGW toolchain (Windows) / Linux / macOS
- gdext 0.5.5 (feature `api-4-7`)

Reference: [godot-rust/gdext](https://github.com/godot-rust/gdext), [demo-projects](https://github.com/godot-rust/demo-projects)
