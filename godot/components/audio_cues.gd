class_name AudioCues
extends RefCounted
## Bảng âm thanh dùng chung. Thay file ở đây là mọi nơi dùng cue đó đổi theo.
## Ánh xạ tạm theo bộ sound hiện có trong assets/sound: buy/sell -> coin_drop,
## reroll -> reroll, đặt unit -> touch_ground, mua XP -> touch_ground (âm ngắn, hợp nút giữ-lặp),
## lên cấp -> levelup, gộp -> levelup (tạm), đánh cận chiến -> slash.

const BUY := preload("res://assets/sound/coin_drop.mp3")
const SELL := preload("res://assets/sound/coin_drop.mp3")
const REROLL := preload("res://assets/sound/reroll.mp3")
const UNIT_PLACE := preload("res://assets/sound/touch_ground.mp3")
const XP := preload("res://assets/sound/touch_ground.mp3")
const LEVEL_UP := preload("res://assets/sound/levelup.mp3")
const COMBINE := preload("res://assets/sound/levelup.mp3")
const SLASH := preload("res://assets/sound/slash.mp3")
