extends Node
## Gan UI mo rong (trait panel + team size) vao HUD luc chay.
##
## Ly do khong sua arena.tscn: file scene dang duoc bao ve. Autoload nay lang
## nghe SceneTree, khi thay CanvasLayer ten "HUD" thi tu tim ArenaUnitGrid va
## them 2 Control vao. Nho vay khong can sua scene nao.

const TRAITS_SCENE := preload("res://scenes/traits/traits.tscn")
const TEAM_SIZE_SCENE := preload("res://scenes/team_size_ui/team_size_ui.tscn")
const PLAYER_STATS := preload("res://data/player/player_stats.tres")

const TRAITS_NODE := "Traits"
const TEAM_SIZE_NODE := "TeamSizeUI"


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
	if _attach_to_hud(hud):
		get_tree().process_frame.disconnect(_try_attach_current_scene)


## Tra ve true khi HUD da co du 2 UI (hoac vua duoc them).
func _attach_to_hud(hud: CanvasLayer) -> bool:
	if not is_instance_valid(hud):
		return false
	var arena := hud.get_parent()
	if arena == null:
		return false
	var grid := arena.get_node_or_null("Fields/ArenaUnitGrid") as UnitGrid
	if grid == null:
		return false

	if hud.get_node_or_null(TEAM_SIZE_NODE) == null:
		_add_team_size(hud, grid, _get_player_stats(hud))
	if hud.get_node_or_null(TRAITS_NODE) == null:
		_add_traits(hud, grid)
	return true


## Uu tien stats cua Shop de TeamSizeUI luon khop voi vang/level dang dung.
func _get_player_stats(hud: CanvasLayer) -> PlayerStats:
	var shop := hud.get_node_or_null("Shop") as Shop
	if shop != null and shop.player_stats != null:
		return shop.player_stats
	return PLAYER_STATS


func _add_team_size(hud: CanvasLayer, grid: UnitGrid, stats: PlayerStats) -> void:
	var team_size := TEAM_SIZE_SCENE.instantiate() as TeamSizeUI
	team_size.name = TEAM_SIZE_NODE
	team_size.player_stats = stats
	team_size.arena_grid = grid
	hud.add_child(team_size)
	team_size.anchor_left = 0.5
	team_size.anchor_right = 0.5
	team_size.offset_left = -23.0
	team_size.offset_right = 23.0
	team_size.offset_top = 4.0
	team_size.offset_bottom = 28.0
	team_size.grow_horizontal = Control.GROW_DIRECTION_BOTH


func _add_traits(hud: CanvasLayer, grid: UnitGrid) -> void:
	var traits := TRAITS_SCENE.instantiate() as Traits
	traits.name = TRAITS_NODE
	traits.arena_grid = grid
	hud.add_child(traits)
