class_name LevelEditor
extends Node2D
## O editor de fases em uso: cursor, ferramentas, camera e desfazer (LevelEditorState, 0x82142FB8).
## Os menus dele sao telas comuns, em ui/screens/, e quem as abre e o App.

signal wants(what: String)  # "menu", "objects", "options" ou "test"
signal warned(title_id: int, body_id: int)
signal sounded(sound: String)

enum Phase { DOWN, MOVE, UP }

const DEFAULT_SIZE := Vector2i(33, 25)
const WIDTHS := Vector2i(20, 50)
const HEIGHTS := Vector2i(15, 30)
const SPEED := 12.0  # tiles por segundo com o analogico
const SMOOTH := 0.2  # quanto a velocidade se aproxima da pedida a cada passo
const STRAIGHT := 0.34906586  # abaixo disso o outro eixo do analogico e ignorado
const REPEAT_DELAY := 0.4
const REPEAT_INTERVAL := 0.08
const STEPS := {
	"editor_step_left": Vector2.LEFT, "editor_step_right": Vector2.RIGHT, "editor_step_up": Vector2(0, 1),
	"editor_step_down": Vector2(0, -1),
}
const FIRST_TOOL := 8  # o tile cheio
const MAX_ZOOM := 90.0
const ZOOM_STEP := 1.15
const PAINT_STEP := 0.5  # tiles entre dois pontos de um traco rapido

var level: LevelData  # null ate a primeira fase
var dirty := false
var tools := EditorTools.create()
var tool: EditorTools.Tool
var tool_index := FIRST_TOOL
var cursor := Vector2.ZERO
var view: EditorView

var _history := LevelHistory.new()
var _velocity := Vector2.ZERO
var _placing := false
var _erasing := false
var _pressed_at := Vector2.ZERO
var _repeat := 0.0
var _pointing := false  # mouse ou dedo: a camera so anda quando pedem
var _panning := false
var _active := false


func _init(ctx: UIContext) -> void:
	view = EditorView.new(ctx)
	add_child(view)
	tool = tools[tool_index]


func _ready() -> void:
	view.show_level(LevelData.empty(DEFAULT_SIZE.x, DEFAULT_SIZE.y))
	view.camera.reset(Vector2(DEFAULT_SIZE))


func open_level(new_level: LevelData, is_dirty: bool) -> void:
	level = new_level
	dirty = is_dirty
	_history.clear()
	cursor = Vector2(level.width, level.height) * 0.5
	tool.reset()
	view.show_level(level)
	view.camera.reset(Vector2(level.width, level.height))
	_pointing = KeyArt.device != KeyArt.Device.PAD  # com mouse ou toque, comeca vendo a fase inteira


## Troca nome e tamanho. Diminuir perde o que ficar de fora.
func change_settings(new_name: String, size: Vector2i) -> void:
	if new_name == level.name and size == Vector2i(level.width, level.height):
		return
	if size != Vector2i(level.width, level.height):
		level = level.resized(size.x, size.y)
		_history.clear()
		cursor = _clamp(cursor)
		tool.reset()
		view.show_level(level)
		view.camera.reset(Vector2(size))
	level.name = new_name
	level.name_id = -1
	dirty = true


func select_tool(index: int) -> void:
	tool.reset()
	tool_index = index
	tool = tools[index]


## O que falta para poder salvar: id do aviso, ou 0 (0x821464F8).
func problem() -> int:
	var starts := 0
	var exits := 0
	for object in level.objects:
		starts += int(object.type == LevelData.ObjectType.PLAYER_START)
		exits += int(object.type == LevelData.ObjectType.EXIT_DOOR)
	return 0 if starts == 1 and exits >= 1 else 2201


## Com um menu por cima, o editor fica parado.
func set_active(active: bool) -> void:
	if active == _active:
		return
	_active = active
	_placing = false
	_erasing = false
	_panning = false
	_velocity = Vector2.ZERO


func can_undo() -> bool:
	return _history.can_undo()


func can_redo() -> bool:
	return _history.can_redo()


func undo() -> void:
	if can_undo():
		_history.undo(level)
		_changed()


func redo() -> void:
	if can_redo():
		_history.redo(level)
		_changed()


func turn(way: int) -> void:
	if tool.can_turn():
		tool.turn(way)
		sounded.emit(ScreenController.SOUND_CLICK)


func cycle_camera() -> void:
	_pointing = false
	view.camera.cycle_mode()


## Onde a camera esta, para o teste da fase continuar dali.
func camera_spot() -> Array:
	return [view.camera.center, view.camera.zoom]


## Volta do teste sem a camera saltar.
func show_from(spot: Array) -> void:
	view.camera.center = spot[0]
	view.camera.zoom = spot[1]
	view.level_view.fit()


## Barra de ajuda, montada por codigo no original (0x82148A48).
func hint() -> Dictionary:
	var entry := {0: ["", tool.text_id]}
	if KeyArt.device == KeyArt.Device.TOUCH:
		return entry
	entry[3] = ["PLACE", tool.action_id()]
	if tool.can_erase():
		entry[4] = ["ERASE", 10038 if not tool.marks_area() else 20]
	if can_undo():
		entry[1] = ["UNDO", 10039]
	entry[2] = ["TEST", 10034]
	entry[5] = ["OBJECTS", 10035]
	if not tool.options.is_empty():
		entry[6] = ["OPTIONS", 10036]
	if tool.can_turn():
		entry[7] = ["ROTATE", 2012]
	return entry


# --- Comandos ---

func handle(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse(event)
		return
	if event.is_action_released("editor_place"):
		_placing = false
	elif event.is_action_released("editor_erase"):
		_erasing = false
	if not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey and event.is_command_or_control_pressed():
		if event.keycode == KEY_Y or event.keycode == KEY_Z and event.shift_pressed:
			redo()
		elif event.keycode == KEY_Z:
			undo()
	elif event.is_action_pressed("editor_place"):
		_use_pad()
		_press(false)
	elif event.is_action_pressed("editor_erase"):
		_use_pad()
		_press(true)
	elif event.is_action_pressed("editor_undo"):
		undo()
	elif event.is_action_pressed("editor_redo"):
		redo()
	elif event.is_action_pressed("editor_turn_left"):
		turn(-1)
	elif event.is_action_pressed("editor_turn_right"):
		turn(1)
	elif event.is_action_pressed("editor_objects"):
		wants.emit("objects")
	elif event.is_action_pressed("editor_options"):
		ask_options()
	elif event.is_action_pressed("editor_test"):
		wants.emit("test")
	elif event.is_action_pressed("camera_mode"):
		cycle_camera()


func ask_options() -> void:
	if not tool.options.is_empty():
		wants.emit("options")


## Traco com o mouse ou com o dedo, em pontos da janela.
func stroke(phase: Phase, pos: Vector2, erasing := false) -> void:
	_pointing = true
	var from := cursor
	cursor = _clamp(view.to_level(pos))
	match phase:
		Phase.DOWN:
			_pressed_at = cursor
			_press(erasing)
		Phase.MOVE:
			_paint(from)
		Phase.UP:
			_paint(from)
			# arrastar tambem marca a area de um canto a outro
			if _placing and tool.marks_area() and tool.frame(level, cursor).has_area() \
					and Vector2i(_pressed_at) != Vector2i(cursor):
				_result(tool.use(level, _history, cursor))
			_placing = false
			_erasing = false


## So leva o cursor, para mirar antes de soltar o dedo.
func aim(pos: Vector2) -> void:
	_pointing = true
	cursor = _clamp(view.to_level(pos))


## Aproxima ou afasta sem tirar do lugar o ponto `pos` da tela.
func zoom_at(pos: Vector2, factor: float) -> void:
	_pointing = true
	var camera := view.camera
	var kept := view.to_level(pos)
	var whole := LevelCamera.whole_zoom(camera.size)
	camera.zoom = clampf(camera.zoom * factor, whole, MAX_ZOOM)
	view.level_view.fit()
	camera.center += kept - view.to_level(pos)
	if camera.zoom <= whole:
		camera.reset(camera.size)
	_keep_camera()


func pan(pixels: Vector2) -> void:
	_pointing = true
	view.camera.center -= Vector2(pixels.x, -pixels.y) / view.camera.zoom
	_keep_camera()


func _process(delta: float) -> void:
	if level == null:
		return
	if _active:
		_steer(delta)
		if _placing or _erasing:
			_paint(cursor)
	if not _pointing:
		view.camera.update(delta, cursor, cursor,
				Input.get_vector("camera_left", "camera_right", "camera_down", "camera_up") if _active else Vector2.ZERO)
	view.update_marks(delta, tool, cursor)


## Analogico: anda solto e gruda nas direcoes retas. Direcional: um encaixe por vez (0x821458A8).
func _steer(delta: float) -> void:
	var stick := Input.get_vector("editor_move_left", "editor_move_right", "editor_move_down", "editor_move_up")
	if stick != Vector2.ZERO:
		_use_pad()
		if stick.length() > 0.9:
			if absf(stick.y) < STRAIGHT:
				stick = Vector2(signf(stick.x), 0.0)
			elif absf(stick.x) < STRAIGHT:
				stick = Vector2(0.0, signf(stick.y))
	_velocity += (stick * SPEED - _velocity) * SMOOTH
	if not _pointing:
		cursor = _clamp(cursor + _velocity * delta)
	for action: String in STEPS:
		if Input.is_action_just_pressed(action):
			_repeat = REPEAT_DELAY
		elif Input.is_action_pressed(action):
			_repeat -= delta
			if _repeat > 0.0:
				continue
			_repeat = REPEAT_INTERVAL
		else:
			continue
		_use_pad()
		var from := cursor
		var step := 1.0 if tool.snap != EditorTools.Snap.HALF else 0.5
		cursor = _clamp(EditorTools.snap_to(cursor, tool.snap) + (STEPS[action] as Vector2) * step)
		_paint(from)


func _use_pad() -> void:
	_pointing = false


func _press(erasing: bool) -> void:
	_placing = not erasing
	_erasing = erasing
	if erasing:
		_result(tool.erase(level, _history, cursor), true)
	else:
		_result(tool.use(level, _history, cursor))


## Continua o traco ate o cursor, sem pular tiles.
func _paint(from: Vector2) -> void:
	if not (_placing or _erasing):
		return
	var steps := maxi(ceili(from.distance_to(cursor) / PAINT_STEP), 1)
	for i in steps:
		var at := from.lerp(cursor, float(i + 1) / steps)
		if _erasing:
			_result(tool.drag_erase(level, _history, at), true)
		elif tool.paints():
			_result(tool.drag(level, _history, at))


func _result(result: EditorTools.Result, erased := false) -> void:
	match result:
		EditorTools.Result.DONE:
			sounded.emit(ScreenController.SOUND_BACK if erased else ScreenController.SOUND_CLICK)
			_changed()
		EditorTools.Result.FULL:
			_placing = false
			warned.emit(2011, 2010)


func _changed() -> void:
	dirty = true
	view.show_level(level)


func _mouse(event: InputEventMouse) -> void:
	if event is InputEventMouseMotion:
		if _panning:
			pan(event.relative)
		elif _placing or _erasing:
			stroke(Phase.MOVE, event.position)
		else:
			aim(event.position)
		return
	var button := event as InputEventMouseButton
	match button.button_index:
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
			stroke(Phase.DOWN if button.pressed else Phase.UP, button.position, button.button_index == MOUSE_BUTTON_RIGHT)
		MOUSE_BUTTON_MIDDLE:
			_panning = button.pressed
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if button.pressed:
				zoom_at(button.position, ZOOM_STEP if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / ZOOM_STEP)


func _clamp(at: Vector2) -> Vector2:
	return at.clamp(Vector2.ONE, Vector2(level.width, level.height) - Vector2.ONE * 1.02)


func _keep_camera() -> void:
	view.camera.center = view.camera.center.clamp(Vector2.ZERO, view.camera.size)
	view.level_view.fit()
