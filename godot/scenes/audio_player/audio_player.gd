extends Node
## Pool AudioStreamPlayer dùng chung cho Music/SFX.
## Mỗi scene player chỉ cần khai báo các AudioStreamPlayer con. `play()` tìm player đang rảnh, gán stream và phát; nếu tất cả đều bận thì bỏ qua (không cắt tiếng đang phát). `single = true` dùng cho music: dừng tất cả rồi phát.
## Khi phát xong (signal finished) hoặc stop/exit_tree thì phải đặt `player.stream = null` để tránh memory leak.


## Nối signal finished cho mọi player con để dọn stream khi phát xong.
func _ready() -> void:
	for player: AudioStreamPlayer in get_children():
		if not player.finished.is_connected(_on_player_finished):
			player.finished.connect(_on_player_finished.bind(player))


## Phát xong thì bỏ stream để giải phóng tài nguyên.
func _on_player_finished(player: AudioStreamPlayer) -> void:
	if is_instance_valid(player):
		player.stream = null


## Trả về true nếu phát được, false nếu stream rỗng hoặc hết player rảnh.
func play(audio: AudioStream, single := false) -> bool:
	if audio == null:
		return false
	if single:
		stop()
	for player: AudioStreamPlayer in get_children():
		if not player.playing:
			player.stream = audio
			player.play()
			return true
	return false


## Dừng mọi player con và bỏ stream.
func stop() -> void:
	for child in get_children():
		var player := child as AudioStreamPlayer
		if player != null:
			if player.playing:
				player.stop()
			player.stream = null


## Rời cây thì dừng hết và dọn stream.
func _exit_tree() -> void:
	stop()


## Khi ứng dụng sắp đóng thì dừng hết player.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE or what == NOTIFICATION_WM_CLOSE_REQUEST:
		stop()


