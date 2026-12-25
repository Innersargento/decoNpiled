class_name ToolGridScreen
extends ScreenController
## Base das duas grades do editor. Segurar o gatilho e soltar ja confirma; um toque rapido
## deixa a grade aberta (0x82146CD8).

const HOLD := 0.25

var _held_for := 0.0
var _holding := false


func navigate(nav: UIScreen.Nav, _held: bool) -> void:
	var size := screen.element(_grid()).grid
	var cell := Vector2i(screen.grid_selected % size.x, floori(float(screen.grid_selected) / size.x))
	cell += [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN][nav]
	var index := posmod(cell.y, size.y) * size.x + posmod(cell.x, size.x)
	if index < screen.cells.size() and index != screen.grid_selected:
		_play(SOUND_MOVE)
		_select(index)


func hover(pos: Vector2) -> void:
	var cell := screen.cell_at(_grid(), pos)
	if cell >= 0 and cell < screen.cells.size() and cell != screen.grid_selected:
		_select(cell)


func click(pos: Vector2) -> bool:
	hover(pos)
	if screen.cell_at(_grid(), pos) == screen.grid_selected:
		app.accept(self)
	elif not screen.is_over("DarkenBackground", pos):
		return false
	elif not _panel_rect().has_point(pos):
		app.cancel(self)
	return true


func accept() -> void:
	_play(SOUND_CLICK)
	_choose(screen.grid_selected)
	close()


func process(delta: float) -> void:
	if not _holding:
		return
	_held_for += delta
	if not Input.is_action_pressed(_action()):
		_holding = false
		if _held_for > HOLD:
			app.accept(self)


func _setup() -> void:
	_holding = Input.is_action_pressed(_action())


func _panel_rect() -> Rect2:
	var panel := screen.element(_grid_panel())
	return panel.rect


func _grid() -> String:
	return ""


func _grid_panel() -> String:
	return ""


func _action() -> String:
	return ""


func _select(index: int) -> void:
	screen.grid_selected = index


func _choose(_index: int) -> void:
	pass
