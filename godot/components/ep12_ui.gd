extends Node
## Gan UI cua ep12 (trait panel + team size) vao HUD luc chay.
##
## Ly do khong sua arena.tscn: file scene dang duoc bao ve. Autoload nay lang
## nghe SceneTree, khi thay CanvasLayer ten "HUD" thi tu tim ArenaUnitGrid va
## them 2 Control vao. Nho vay khong can sua scene nao.

const TRAITS_SCENE := preload("res://scenes/traits/traits.tscn")
const TEAM_SIZE_SCENE := preload("res://scenes/team_size_ui/team_size_ui.tscn")
const PLAYER_STATS := preload("res://data/player/player_stats.tres")


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	get_tree().process_frame.connect(_try_attach_current_scene)


func _on_node_added(node: Node) -> void:
	if node is CanvasLayer and node.name == "HUD":
		_attach_to_hud.call_deferred(node)


## Truong hop scene chinh da duoc them vao truoc khi autoload kip nghe
## `node_added` (hay gap khi bam F5 thang vao arena.tscn).
func _try_attach_current_scene() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var hud := scene.get_node_or_null("HUD") as CanvasLayer
	if hud == null:
		return
	_attach_to_hud(hud)
	if hud.get_node_or_null("Traits") != null:
		get_tree().process_frame.disconnect(_try_attach_current_scene)


func _attach_to_hud(hud: CanvasLayer) -> void:
	if not is_instance_valid(hud) or hud.get_node_or_null("Traits") != null:
		return
	var arena := hud.get_parent()
	if arena == null:
		return
	var grid := arena.get_node_or_null("Fields/ArenaUnitGrid") as UnitGrid
	if grid == null:
		return

	var team_size := TEAM_SIZE_SCENE.instantiate() as TeamSizeUI
	team_size.player_stats = PLAYER_STATS
	team_size.arena_grid = grid
	hud.add_child(team_size)
	team_size.anchor_left = 0.5
	team_size.anchor_right = 0.5
	team_size.offset_left = -23.0
	team_size.offset_right = 23.0
	team_size.offset_top = 4.0
	team_size.offset_bottom = 28.0
	team_size.grow_horizontal = Control.GROW_DIRECTION_BOTH

	var traits := TRAITS_SCENE.instantiate() as Traits
	traits.arena_grid = grid
	hud.add_child(traits)
