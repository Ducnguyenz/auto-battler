#!/usr/bin/env bash
# Restore Rust toolchain từ open_sh nếu chưa có (persist session)
[ -x /content/drive/MyDrive/open_sh/setup_rust.sh ] && source /content/drive/MyDrive/open_sh/setup_rust.sh

cd "$(dirname "$0")/rust"
echo "=== Building debug (godot/bin/debug)..."
cargo build
echo ""
echo "=== Building release (godot/bin/release)..."
cargo build --release
echo ""
echo "=== Linux .so (nếu build target linux) ==="
ls -lh ../godot/bin/debug/*.so ../godot/bin/release/*.so 2>/dev/null
ls -lh ../godot/bin/debug/*.dll ../godot/bin/release/*.dll 2>/dev/null
echo ""
echo "Done. Open godot/project.godot then F5."
