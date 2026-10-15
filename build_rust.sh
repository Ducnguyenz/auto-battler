#!/usr/bin/env bash
cd "$(dirname "$0")/rust"
echo "=== Building debug (godot/bin/debug)..."
cargo build
echo ""
echo "=== Building release (godot/bin/release)..."
cargo build --release
echo ""
echo "=== DLLs ==="
ls -lh ../godot/bin/debug/*.dll ../godot/bin/release/*.dll 2>/dev/null
echo ""
echo "Done. Open godot/project.godot then F5."
