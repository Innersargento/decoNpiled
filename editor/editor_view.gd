class_name EditorView
extends Node2D
## O que se ve no editor: a fase, os objetos por cima dela e as marcas do cursor (0x821460C8).

const CURSOR := Color8(0xFF, 0xA0, 0x00, 0xD0)
const CURSOR_RADIUS := 0.2
const CURSOR_PULSE := 0.02
const PULSE_SPEED := 10.0
const TILE_GHOST := Color8(0xFF, 0xD0, 0x00)
const GRID := Color8(0, 0, 0, 0x10)
const PATH := Color8(0x00, 0xFF, 0x00)
const PATH_STEPS := 100

var camera: LevelCamera
var level_view: LevelView
var objects: LevelObjects

var _things := Node2D.new()  # objetos: so redesenha quando mudam
var _marks := Node2D.new()
var _level: LevelData
var _shown: LevelData  # a fase, ou como ela ficaria com a ferramenta de area
var _tool: EditorTools.Tool
var _at: Vector2
var _time := 0.0
var _world: SimWorld


func _init(ctx: UIContext) -> void:
	level_view = LevelView.new(ctx.data)
	camera = level_view.camera
	objects = LevelObjects.new(ctx)
	add_child(level_view)
	for node: Node2D in [_things, _marks]:
		node.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		level_view.add_child(node)
	_things.draw.connect(_draw_things)
	_marks.draw.connect(_draw_marks)


## Chamar quando a fase mudar.
func show_level(level: LevelData) -> void:
	_level = level
	_world = null
	_show(level)


func update_marks(delta: float, tool: EditorTools.Tool, at: Vector2) -> void:
	_time = fmod(_time + delta, TAU / PULSE_SPEED)
	_tool = tool
	var moved := at != _at
	_at = at
	var preview := tool.preview(_level, at)
	if preview != null:
		if moved or _shown == _level:
			_show(preview)
	elif _shown != _level:
		_show(_level)
	level_view.fit()
	_marks.queue_redraw()


func to_level(screen_pos: Vector2) -> Vector2:
	return level_view.get_global_transform().affine_inverse() * screen_pos


func to_screen(level_pos: Vector2) -> Vector2:
	return level_view.get_global_transform() * level_pos


func _show(level: LevelData) -> void:
	_shown = level
	level_view.show_tiles(level)
	_things.queue_redraw()


func _pixel() -> float:
	return 1.0 / camera.zoom


func _draw_things() -> void:
	if _shown != null:
		for object in _shown.objects:
			objects.draw(_things, object, _pixel())


func _draw_marks() -> void:
	if _tool == null:
		return
	var pixel := _pixel()
	var pulse := cos(_time * PULSE_SPEED)
	_draw_grid(pixel)
	if _tool is EditorTools.TileTool:
		_draw_tile((_tool as EditorTools.TileTool).tile(), (180.0 + 30.0 * pulse) / 255.0)
	for object in _tool.ghosts(_at):
		objects.draw(_marks, object, pixel)
		if object.type in LevelObjects.DRONES:
			_draw_path(object, pixel)
	var frame := _tool.frame(_level, _at)
	if frame.has_area():
		_marks.draw_rect(Rect2(frame), Color.WHITE, false, pixel * 2.0)
	_marks.draw_arc(_at, CURSOR_RADIUS + CURSOR_PULSE * pulse, 0.0, TAU, 24, CURSOR, pixel * 3.0, true)


func _draw_grid(pixel: float) -> void:
	if _tool.snap == EditorTools.Snap.FREE:
		return
	var step := 1.0 if _tool.snap == EditorTools.Snap.TILE else 0.5
	var lines := PackedVector2Array()
	for i in int((_level.width - 2) / step) + 1:
		lines.append_array([Vector2(1.0 + i * step, 1.0), Vector2(1.0 + i * step, _level.height - 1.0)])
	for i in int((_level.height - 2) / step) + 1:
		lines.append_array([Vector2(1.0, 1.0 + i * step), Vector2(_level.width - 1.0, 1.0 + i * step)])
	_marks.draw_multiline(lines, GRID, pixel)


func _draw_tile(tile: int, alpha: float) -> void:
	_marks.draw_texture_rect_region(level_view.atlas, Rect2(_at.floor(), Vector2.ONE), tile_region(level_view.atlas, tile),
			Color(TILE_GHOST, alpha))


## Pedaco do atlas com este tile. A primeira linha dele e a de baixo na fase.
static func tile_region(atlas: Texture2D, tile: int) -> Rect2:
	var cell := (tile & 0xF) * 4 + ((tile >> 4) & 3)
	var part := Rect2(Vector2(cell % 8, floori(cell / 8.0)) * LevelView.ATLAS_CELL, Vector2.ONE * LevelView.ATLAS_CELL)
	part = part.grow(-LevelView.ATLAS_INSET)
	return Rect2(part.position * atlas.get_size(), part.size * atlas.get_size())


## O caminho que o drone faria (0x82239720).
func _draw_path(object: LevelData.LevelObject, pixel: float) -> void:
	if _world == null:
		_world = SimWorld.new(_level)
	var drone := SimDrones.Drone.new()
	drone.type = object.type
	drone.pos = object.position
	drone.setup(object, _world)
	for i in PATH_STEPS:
		if drone.target == drone.pos:
			break
		_marks.draw_line(drone.pos, drone.target, PATH, pixel * 1.5)
		drone.pos = drone.target
		drone.choose(_world)
