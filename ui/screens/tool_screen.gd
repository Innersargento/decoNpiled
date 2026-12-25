class_name ToolScreen
extends ToolGridScreen
## Grade com as 40 ferramentas do editor (LevelEditorSelectObject).

const ICONS := ["Clear", "Fill", "Copy", "Move"]
const CLASSIC := 0
const ART_ZOOM := 0.7
const FILL := 0.45  # um objeto grande encolhe para caber: metade da celula, com folga


func _setup() -> void:
	super()
	var grid := screen.element(_grid())
	var area := grid.rect.size / Vector2(grid.grid)
	var arts: Array[Node2D] = []
	for i in app.editing.editor.tools.size():
		arts.append(_art(i, area))
	screen.set_cells(arts)
	_select(app.editing.editor.tool_index)


func _art(index: int, area: Vector2) -> Node2D:
	if index < ICONS.size():
		return IconArt.new(app.ctx.texture("Textures/%s.png" % ICONS[index]), area)
	var tool := app.editing.editor.tools[index]
	if tool is EditorTools.TileTool:
		var atlas := app.ctx.texture("Textures/TileTexture.dds")
		var icon := IconArt.new(atlas, area)
		icon.region = EditorView.tile_region(atlas, (tool as EditorTools.TileTool).shape)
		icon.upside_down = true  # o atlas esta de baixo para cima
		icon.color = UIScreen.DARK
		return icon
	var type: int = tool.get("type")
	var character := app.ctx.character(LevelObjects.path(type))
	var pose := "stand" if type == LevelData.ObjectType.PLAYER_START else "idle"
	var bounds := character.bounds(Transform2D.IDENTITY, character.pose(pose))
	var reach := maxf(bounds.position.abs().max(bounds.end.abs()).x, bounds.position.abs().max(bounds.end.abs()).y)
	var art := CharacterArt.new(character, pose, area, minf(ART_ZOOM, FILL / reach), false)
	art.colors = app.costumes.colors(CLASSIC)
	return art


func _select(index: int) -> void:
	super(index)
	screen.texts["OptionsTxt"] = _text(app.editing.editor.tools[index].text_id)


func _choose(index: int) -> void:
	app.editing.editor.select_tool(index)


func _grid() -> String:
	return "GridBox"


func _grid_panel() -> String:
	return "PanelSelect"


func _action() -> String:
	return "editor_objects"
