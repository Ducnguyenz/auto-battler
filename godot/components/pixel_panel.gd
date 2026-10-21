@tool
extends ColorRect
## Panel nen phang dung shader pixel_frame.
## frame_px phai bang size node, neu khong vien se ve sai khi resize trong Inspector.
## @tool de thay truoc ngay trong editor.


func _ready() -> void:
	_sync_frame()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_sync_frame()


func _sync_frame() -> void:
	if material is ShaderMaterial:
		(material as ShaderMaterial).set_shader_parameter("frame_px", size)
