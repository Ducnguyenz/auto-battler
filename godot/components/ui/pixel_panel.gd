@tool
extends ColorRect
## Panel nền phẳng dùng shader pixel_frame.
## `frame_px` phải bằng size node, nếu không viền sẽ vẽ sai khi resize trong Inspector. @tool để thấy trước trong editor.


## Đồng bộ khung hình theo size hiện tại.
func _ready() -> void:
	_sync_frame()


## Khi node đổi kích thước thì cập nhật lại khung hình.
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_sync_frame()


## Đẩy size node xuống shader làm `frame_px`.
func _sync_frame() -> void:
	if material is ShaderMaterial:
		(material as ShaderMaterial).set_shader_parameter("frame_px", size)
