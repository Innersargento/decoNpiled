class_name ToolOptionsScreen
extends ToolGridScreen
## Variacoes da ferramenta, ao lado do cursor (LevelEditorObjectOptions, 0x82147238).

const ART := "Textures/UI/%s.png"
const LIMITS := Rect2(102, 57, 1076, 553)
const PHASE_SECONDS := 60.0


func _setup() -> void:
	super()
	var tool := app.editing.editor.tool
	var grid := screen.element(_grid())
	var arts: Array[Node2D] = []
	for option: Array in tool.options:
		arts.append(IconArt.new(app.ctx.texture(ART % option[0]), grid.rect.size / Vector2(grid.grid)))
	screen.set_cells(arts)
	var panel := screen.element(_grid_panel()).rect
	var at: Vector2 = screen.get_global_transform().affine_inverse() \
			* app.editing.editor.view.to_screen(app.editing.editor.cursor)
	screen.element(_grid_panel()).rect.position = at.clamp(LIMITS.position, LIMITS.end - panel.size)
	_select(tool.option)


func _select(index: int) -> void:
	super(index)
	var option: Array = app.editing.editor.tool.options[index]
	var text := _text(option[1])
	screen.texts["OptionsTxt"] = text % (option[2] / PHASE_SECONDS) if text.contains("%") else text


func _choose(index: int) -> void:
	app.editing.editor.tool.option = index


func _grid() -> String:
	return "OptionsGrid"


func _grid_panel() -> String:
	return "OptionsPanel"


func _action() -> String:
	return "editor_options"
