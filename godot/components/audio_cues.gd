class_name AudioCues
extends RefCounted
## Bang am thanh dung chung. Thay file o day la moi noi dung cue do doi theo.
##
## Mapping tam thoi theo bo sound hien co trong assets/sound:
##   buy / sell  -> coin_drop
##   reroll      -> reroll
##   unit place  -> touch_ground
##   xp buy      -> touch_ground (am ngan, hop voi nut giu de lap)
##   level up    -> levelup
##   combine     -> levelup (tam thoi, thay bang combine rieng khi co)
##   attack melee -> slash (ep7, khop voi vet chan MultiMesh)

const BUY := preload("res://assets/sound/coin_drop.mp3")
const SELL := preload("res://assets/sound/coin_drop.mp3")
const REROLL := preload("res://assets/sound/reroll.mp3")
const UNIT_PLACE := preload("res://assets/sound/touch_ground.mp3")
const XP := preload("res://assets/sound/touch_ground.mp3")
const LEVEL_UP := preload("res://assets/sound/levelup.mp3")
const COMBINE := preload("res://assets/sound/levelup.mp3")
const SLASH := preload("res://assets/sound/slash.mp3")
