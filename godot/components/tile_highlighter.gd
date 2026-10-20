class_name TileHighlighter
extends Node2D
## Draws a highlight over the hovered grid cell using a shader
## (see shader/tile_highlight.gdshader). No TileMapLayer, no screen texture,
## no CanvasGroup.
##
## This node only does two things:
##   1. Move / resize its ColorRect onto the hovered cell (works for both the
##      32px arena and the 64px bench).
##   2. Expose every shader uniform as an @export so it can be tuned in the
##      Inspector (live through the Remote Inspector while the game runs).
##
## About `pad`: when > 0 the wave travels OUTSIDE the cell, so the ColorRect
## must be `pad * pixel_size` px larger on every side. The script handles the
## resize automatically; `cell_size` is always the CELL size.

const HIGHLIGHT_SHADER := preload("res://shader/tile_highlight.gdshader")
const NO_TILE := Vector2i(-9999, -9999)

@export var enabled := true : set = _set_enabled
@export var play_area: PlayArea

@export_group("Colors")
## Tint of the cell interior.
@export var fill_color := Color(1, 1, 1, 0.12) : set = _set_fill_color
## Color of the border and the wave.
@export var line_color := Color(1, 1, 1, 1.0) : set = _set_line_color
## Dark color used for the shadow row / wave shadow.
@export var shadow_color := Color(0.04, 0.06, 0.12, 0.85) : set = _set_shadow_color

@export_group("Pixel grid")
## Screen pixels per art pixel. Set N if the game is rendered at xN scale.
@export var pixel_size := 1.0 : set = _set_pixel_size
## How many art pixels the node extends beyond the cell on every side.
## 0 = the wave runs inside the cell; > 0 = the wave radiates outward.
@export var pad := 0.0 : set = _set_pad

@export_group("Border style")
## 0 = Marching ants, 1 = Corner brackets, 2 = Two-tone solid, 3 = Solid + dither.
@export_enum("Marching ants", "Corner brackets", "Two-tone solid", "Solid + dither")
var style := 2 : set = _set_style
## Border thickness in art pixels (1-3).
@export var line_width := 1.0 : set = _set_line_width
## Corner radius in art pixels. 0 = sharp pixel-art corners.
@export var corner_radius := 0.0 : set = _set_corner_radius
## Length of the corner brackets (style 1), in art pixels.
@export var bracket_len := 6.0 : set = _set_bracket_len
## Dash length for marching ants (style 0), in art pixels.
@export var dash_len := 3.0 : set = _set_dash_len

@export_group("Wave")
## Enable the radiating wave.
@export var wave_on := true : set = _set_wave_on
## 0 = Ring (repeats outward), 1 = Pop (pushes out then pulls back).
@export_enum("Ring", "Pop") var wave_style := 0 : set = _set_wave_style
## Draw a 1px dark shadow outside the ring (readable on bright backgrounds).
@export var wave_shadow := false : set = _set_wave_shadow
## Ring thickness in art pixels (1-3).
@export var wave_thickness := 2.0 : set = _set_wave_thickness
## Loop period in seconds (time for one full cycle).
@export var wave_period := 1.6 : set = _set_wave_period
## Fraction of the period the wave is running (the rest is idle). 1 = always.
@export var wave_duty := 0.75 : set = _set_wave_duty

@export_group("Animation")
## Animation steps per second (dashes, breathing, wave). 0 = smooth wave, other effects static.
@export var anim_speed := 8.0 : set = _set_anim_speed

var _hovered_tile := NO_TILE
var _visual: ColorRect
var _material: ShaderMaterial


func _ready() -> void:
	_visual = ColorRect.new()
	_visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_visual.visible = false
	_material = ShaderMaterial.new()
	_material.shader = HIGHLIGHT_SHADER
	_visual.material = _material
	add_child(_visual)
	_push_all_parameters()


func _process(_delta: float) -> void:
	if not enabled or play_area == null:
		return

	var tile: Vector2i = play_area.get_hovered_tile()
	if not play_area.is_tile_in_bounds(tile):
		tile = NO_TILE

	if tile != _hovered_tile:
		_hovered_tile = tile
		_update_visual()


## Tinh lai o dang sang. Goi khi vung doi kich thuoc LUC CHAY (vd SellPlace doi
## `zone_size` trong Inspector -> components/sell_place.gd): xoa o dang nho, frame
## sau _process se ve lai theo o hien tai voi kich thuoc moi.
func refresh() -> void:
	_hovered_tile = NO_TILE
	_update_visual()


func _update_visual() -> void:
	if _visual == null:
		return
	if _hovered_tile == NO_TILE:
		_visual.visible = false
		return

	var cell: Vector2 = Vector2(play_area.tile_size)
	var px_scale: float = maxf(pixel_size, 1.0)
	# Number of art pixels per axis, matching the shader's own formula.
	var cells: Vector2 = Vector2(maxf(floorf(cell.x / px_scale), 2.0), maxf(floorf(cell.y / px_scale), 2.0))
	var pad_px: float = floorf(pad)
	# The node must be `pad` art pixels larger than the cell on every side.
	var margin: Vector2 = Vector2.ONE * (pad_px * px_scale)

	_visual.position = to_local(play_area.get_global_from_tile(_hovered_tile) - cell * 0.5 - margin)
	_visual.size = (cells + Vector2(pad_px * 2.0, pad_px * 2.0)) * px_scale
	_material.set_shader_parameter("cell_size", cell)   # the CELL size, not the node size
	_visual.visible = true


func _push_all_parameters() -> void:
	if _material == null:
		return
	_material.set_shader_parameter("fill_color", fill_color)
	_material.set_shader_parameter("line_color", line_color)
	_material.set_shader_parameter("shadow_color", shadow_color)
	_material.set_shader_parameter("pixel_size", pixel_size)
	_material.set_shader_parameter("pad", pad)
	_material.set_shader_parameter("style", style)
	_material.set_shader_parameter("line_width", line_width)
	_material.set_shader_parameter("corner_radius", corner_radius)
	_material.set_shader_parameter("bracket_len", bracket_len)
	_material.set_shader_parameter("dash_len", dash_len)
	_material.set_shader_parameter("wave_on", wave_on)
	_material.set_shader_parameter("wave_style", wave_style)
	_material.set_shader_parameter("wave_shadow", wave_shadow)
	_material.set_shader_parameter("wave_thickness", wave_thickness)
	_material.set_shader_parameter("wave_period", wave_period)
	_material.set_shader_parameter("wave_duty", wave_duty)
	_material.set_shader_parameter("anim_speed", anim_speed)


# --- Setters: allow live tuning through the Remote Inspector ---
func _set_shader_parameter(param_name: String, value) -> void:
	if _material:
		_material.set_shader_parameter(param_name, value)

func _set_fill_color(value: Color) -> void: fill_color = value; _set_shader_parameter("fill_color", value)
func _set_line_color(value: Color) -> void: line_color = value; _set_shader_parameter("line_color", value)
func _set_shadow_color(value: Color) -> void: shadow_color = value; _set_shader_parameter("shadow_color", value)
func _set_pixel_size(value: float) -> void: pixel_size = value; _set_shader_parameter("pixel_size", value); _update_visual()
func _set_pad(value: float) -> void: pad = value; _set_shader_parameter("pad", value); _update_visual()
func _set_style(value: int) -> void: style = value; _set_shader_parameter("style", value)
func _set_line_width(value: float) -> void: line_width = value; _set_shader_parameter("line_width", value)
func _set_corner_radius(value: float) -> void: corner_radius = value; _set_shader_parameter("corner_radius", value)
func _set_bracket_len(value: float) -> void: bracket_len = value; _set_shader_parameter("bracket_len", value)
func _set_dash_len(value: float) -> void: dash_len = value; _set_shader_parameter("dash_len", value)
func _set_wave_on(value: bool) -> void: wave_on = value; _set_shader_parameter("wave_on", value)
func _set_wave_style(value: int) -> void: wave_style = value; _set_shader_parameter("wave_style", value)
func _set_wave_shadow(value: bool) -> void: wave_shadow = value; _set_shader_parameter("wave_shadow", value)
func _set_wave_thickness(value: float) -> void: wave_thickness = value; _set_shader_parameter("wave_thickness", value)
func _set_wave_period(value: float) -> void: wave_period = value; _set_shader_parameter("wave_period", value)
func _set_wave_duty(value: float) -> void: wave_duty = value; _set_shader_parameter("wave_duty", value)
func _set_anim_speed(value: float) -> void: anim_speed = value; _set_shader_parameter("anim_speed", value)

func _set_enabled(new_value: bool) -> void:
	enabled = new_value
	if not enabled:
		_hovered_tile = NO_TILE
		if _visual:
			_visual.visible = false
