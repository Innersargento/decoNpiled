class_name PerformanceScreen
extends ScreenController
## Escolhe o que o PerformanceOverlay mostra. O original nao tem esta tela: ela usa o painel
## do Settings com outras linhas.

const LAYOUT := "Settings"
const KEPT := ["RenderablePanel1", "OkBtn"]
const FIRST_ID := 1100
const PANEL_Y := -19.0  # termina junto com o do Settings, que fica por baixo e cresce com o Renderer
const FIRST_ROW := 102.0
const ROW := 43.0
const BOX := Vector2(120, 38)
## [opcao, nome, explicacao na barra de ajuda]
const ROWS := [
	["PerfOverlay", "Show overlay", "Show performance numbers\nover the game."],
	["PerfFps", "FPS", "Frames per second, and the\nlowest of the last 120 frames."],
	["PerfFrame", "Frame time", "How long each frame takes, the\nworst of the last 120."],
	["PerfLimit", "Bottleneck", "What is keeping the game from\nrunning at full speed."],
	["PerfCpu", "CPU time", "Processor time per frame: game,\nscreens and sending the draws."],
	["PerfGpu", "GPU", "Time waiting for the GPU, and\nits load if the device tells it."],
	["PerfDraws", "Draws", "Draw calls, window size\nand triangles."],
	["PerfMemory", "Memory", "Memory used by the game\nand still free."],
	["PerfDevice", "Device", "Processor load, clock\nand temperature."],
	["PerfGraph", "Graph", "Time of the last 120 frames.\nThe line is the target."],
]

var _saved: Callable


## `saved` recebe as opcoes desta tela depois de gravadas.
func on_saved(saved: Callable) -> void:
	_saved = saved


func hint() -> Dictionary:
	for row: Array in ROWS:
		if row[0] == screen.focus_name():
			var entry := app.ctx.help.lookup(LAYOUT, "SelectionBoxGore").duplicate()
			entry[0] = ["", row[2]]
			return entry
	return super()


func cancel() -> void:
	if screen.values != _current():
		app.ask(1320, close)
	else:
		close()


## Desfaz a previa se a pessoa saiu sem salvar.
func close() -> void:
	app.apply_settings()
	super()


func _setup() -> void:
	for e in screen.element("Panel").children:
		if e.name not in KEPT:
			screen.hidden_elements[e.name] = true
	screen.hidden_elements["DarkenBackground"] = true  # o Settings, por baixo, ja escurece
	screen.texts["RenderablePanel1"] = "PERFORMANCE"
	screen.values = _current()
	var ok := screen.element("OkBtn")
	for i in ROWS.size():
		_add_row(i, ok.id)
	var bottom := FIRST_ROW + ROWS.size() * ROW
	ok.rect.position.y = bottom + 6.0
	ok.number = 1
	ok.nav[UIScreen.Nav.UP] = FIRST_ID + ROWS.size() - 1
	ok.nav[UIScreen.Nav.DOWN] = FIRST_ID
	screen.element("RenderablePanel1").rect.size.y = bottom + 74.0 - screen.element("RenderablePanel1").rect.position.y
	screen.element("Panel").rect.position.y = PANEL_Y + (SettingsScreen.ROW * 0.5 if Renderer.can_choose() else 0.0)
	screen.set_focus(PerformanceOverlay.ENABLED)
	_update_disabled()


func _add_row(i: int, ok_id: int) -> void:
	var y := FIRST_ROW + i * ROW
	var label := ScreenData.Element.new()
	label.type = ScreenData.Type.STATIC_TEXT
	label.name = ROWS[i][0] + "Txt"
	label.rect = Rect2(16, y, 280, BOX.y)
	label.align = 5
	label.color = UIScreen.LIGHT
	screen.add_element("Panel", label)
	screen.texts[label.name] = ROWS[i][1].to_upper()
	var box := ScreenData.Element.new()
	box.type = ScreenData.Type.SELECTION_BOX
	box.id = FIRST_ID + i
	box.name = ROWS[i][0]
	box.rect = Rect2(Vector2(300, y), BOX)
	box.nav[UIScreen.Nav.UP] = box.id - 1 if i > 0 else ok_id
	box.nav[UIScreen.Nav.DOWN] = box.id + 1 if i < ROWS.size() - 1 else ok_id
	screen.add_element("Panel", box)
	screen.options[box.name] = PackedStringArray([_text(12), _text(11)])


func _current() -> Dictionary:
	var out := {}
	for row: Array in ROWS:
		out[row[0]] = app.settings.values[row[0]]
	return out


## Sem o overlay ligado, nao ha o que escolher.
func _update_disabled() -> void:
	screen.disabled.clear()
	if screen.values[PerformanceOverlay.ENABLED] == 0:
		for row: Array in ROWS.slice(1):
			screen.disabled[row[0]] = true


func _on_value_changed(element: String) -> void:
	super(element)
	_update_disabled()
	app.performance.configure(screen.values)


func _on_activated(button: String) -> void:
	if button != "OkBtn":
		return
	_play(SOUND_CLICK)
	app.settings.save(app.settings.values.merged(screen.values, true))
	if _saved.is_valid():
		_saved.call(screen.values)
	close()
