class_name SceneSpawner
extends Node
## Tao mot instance tu PackedScene va gan vao parent chi dinh.
##
## Dung de gom logic instantiate()/add_child() ve mot cho, tranh lap lai va
## tranh quen kiem tra null. Khong tu chay moi frame, khong giu instance sau khi
## tra ve — caller quan li vong doi cua node vua tao.

@export var scene: PackedScene


## Tao scene va them vao `parent`. Neu bo trong `parent`, lay owner/get_parent().
## Tra ve null va bao loi neu scene/parent khong hop le.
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
