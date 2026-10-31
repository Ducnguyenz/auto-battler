extends Node
## Pool AudioStreamPlayer dung chung cho Music/SFX (giong ep13 / ep15).
##
## Moi scene player chi can khai bao cac AudioStreamPlayer con. `play()` tim
## player dang ranh, gan stream va phat; neu tat ca deu ban thi bo qua (khong
## cat tieng dang phat). `single = true` dung cho music: dung tat ca roi phat.
##
## S02E15 Bugfix 6: Khi phat xong (signal finished) hoac stop / exit_tree thi
## phai dat `player.stream = null` de tranh memory leak (giu reference resource
## va AudioStreamPlayback).


func _ready() -> void:
	for player: AudioStreamPlayer in get_children():
		if not player.finished.is_connected(_on_player_finished):
			player.finished.connect(_on_player_finished.bind(player))


func _on_player_finished(player: AudioStreamPlayer) -> void:
	if is_instance_valid(player):
		player.stream = null


## Tra ve true neu phat duoc, false neu stream rong hoac het player ranh.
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


func stop() -> void:
	for child in get_children():
		var player := child as AudioStreamPlayer
		if player != null:
			if player.playing:
				player.stop()
			player.stream = null


func _exit_tree() -> void:
	stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE or what == NOTIFICATION_WM_CLOSE_REQUEST:
		stop()


