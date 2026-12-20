class_name SceneSpawner
extends Node
## Tạo một instance từ PackedScene và gắn vào parent chỉ định.
## Gom logic instantiate()/add_child() về một chỗ, tránh lặp lại và quên kiểm tra null.
## Không giữ instance sau khi trả về — bên gọi quản lý vòng đời của node vừa tạo.

## Scene mẫu để tạo instance.
@export var scene: PackedScene


## Tạo scene và thêm vào `parent`. Để trống thì lấy `owner`/`get_parent()`.
## Trả null và báo lỗi nếu scene/parent không hợp lệ.
func spawn_scene(parent: Node = null) -> Node:
	if scene == null:
		push_error("SceneSpawner: chua gan scene.")
		return null

	if parent == null:
		parent = owner if owner != null else get_parent()
	if parent == null or not is_instance_valid(parent):
		push_error("SceneSpawner: parent khong hop le.")
		return null

	var instance := scene.instantiate()
	if instance == null:
		push_error("SceneSpawner: khong the instantiate scene.")
		return null

	parent.add_child(instance)
	return instance
