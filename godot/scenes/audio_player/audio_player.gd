extends Node
## Pool AudioStreamPlayer dung chung cho Music/SFX (giong ep13).
##
## Moi scene player chi can khai bao cac AudioStreamPlayer con. `play()` tim
## player dang ranh, gan stream va phat; neu tat ca deu ban thi bo qua (khong
## cat tieng dang phat). `single = true` dung cho music: dung tat ca roi phat.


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
	for player: AudioStreamPlayer in get_children():
		player.stop()
