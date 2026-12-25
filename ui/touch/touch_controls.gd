class_name TouchControls
extends Node2D
## Botoes na tela para jogar no celular. Eles apertam as mesmas acoes do teclado e do controle,
## entao a partida nao sabe de onde veio o comando. Tambem e o editor da posicao dos botoes.

signal pressed(button: String)  # Pause, Restart ou Camera
signal tapped(pos: Vector2)  # toque fora dos botoes, ou no de pular
signal edited

## OFF: fora da partida. WAIT: a fase acabou e um toque continua. EDIT: arrastar os botoes.
enum Mode { OFF, PLAY, WAIT, EDIT }

const HOLD := {"Left": "game_left", "Right": "game_right", "Jump": "game_jump"}
const REACH := 1.25  # o dedo pode errar um pouco o botao
const IDLE_ALPHA := 0.55
const HELD_ALPHA := 0.85
const TOOLS := {"Minus": "SMALLER", "Plus": "LARGER", "Restart": "RESET", "Ok": "OK"}
const TOOL_SIZE := 92.0
const TOOL_STEP := 150.0
const RESIZE_STEP := 12.0

var mode := Mode.OFF:
	set = _set_mode

var _layout := TouchLayout.new()
var _font: BitmapFont
var _fingers: Dictionary = {}  # dedo -> posicao
var _held: Dictionary = {}  # botoes que apertaram a acao deles
var _chosen := "Jump"  # no editor
var _drag_finger := -1
var _drag_offset := Vector2.ZERO
var _art: Dictionary = {}


func _init(font: BitmapFont) -> void:
	_font = font
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for button: String in TouchLayout.DEFAULTS.keys() + TOOLS.keys():
		_art[button] = load(KeyArt.TOUCH_DIR + button + ".png")
	for button: String in HOLD:
		_art[button + "Pressed"] = load(KeyArt.TOUCH_DIR + button + "Pressed.png")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_fingers.clear()  # o aviso de que o dedo saiu pode nunca chegar
		_update_held()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_fingers[event.index] = event.position
			_touch(event.index, event.position)
		else:
			_fingers.erase(event.index)
			if event.index == _drag_finger:
				_drag_finger = -1
	elif event is InputEventScreenDrag:
		_fingers[event.index] = event.position
		if mode == Mode.EDIT and event.index == _drag_finger:
			_layout.move(_chosen, event.position + _drag_offset, _area())
			queue_redraw()
	else:
		return
	_update_held()


func button_rect(button: String) -> Rect2:
	return _layout.rect(button, _area())


func finish_editing() -> void:
	_layout.save()
	mode = Mode.OFF
	edited.emit()


func _set_mode(new_mode: Mode) -> void:
	if mode == new_mode:
		return
	mode = new_mode
	z_index = 10 if mode == Mode.EDIT else 0
	_drag_finger = -1
	_update_held()
	queue_redraw()


func _touch(finger: int, pos: Vector2) -> void:
	var button := _button_at(pos)
	match mode:
		Mode.PLAY:
			if button.is_empty() or button == "Jump":
				tapped.emit(pos)
			elif not HOLD.has(button):
				pressed.emit(button)
		Mode.WAIT:
			tapped.emit(pos)
		Mode.EDIT:
			_edit(finger, pos, button)


func _edit(finger: int, pos: Vector2, button: String) -> void:
	for tool: String in TOOLS:
		if _tool_rect(tool).has_point(pos):
			match tool:
				"Minus":
					_layout.resize(_chosen, -RESIZE_STEP)
				"Plus":
					_layout.resize(_chosen, RESIZE_STEP)
				"Restart":
					_layout.reset()
				"Ok":
					finish_editing()
			queue_redraw()
			return
	if not button.is_empty():
		_chosen = button
		_drag_finger = finger
		_drag_offset = button_rect(button).get_center() - pos
		queue_redraw()


func _update_held() -> void:
	var now := {}
	if mode == Mode.PLAY:
		for pos: Vector2 in _fingers.values():
			var button := _button_at(pos)
			if HOLD.has(button):
				now[button] = true
	if now == _held:
		return
	for button: String in HOLD:
		if now.has(button) and not _held.has(button):
			Input.action_press(HOLD[button])
		elif _held.has(button) and not now.has(button):
			Input.action_release(HOLD[button])
	_held = now
	queue_redraw()


## O botao mais perto do dedo, entre os que ele alcanca.
func _button_at(pos: Vector2) -> String:
	var best := ""
	var nearest := INF
	for button: String in TouchLayout.DEFAULTS:
		var rect := button_rect(button)
		var distance := pos.distance_to(rect.get_center()) / (rect.size.x * 0.5)
		if distance < minf(REACH, nearest):
			nearest = distance
			best = button
	return best


## A tela sem os recortes da camera do celular.
func _area() -> Rect2:
	var screen := get_viewport_rect()
	if not OS.has_feature("mobile"):
		return screen
	var safe := get_viewport().get_screen_transform().affine_inverse() * Rect2(DisplayServer.get_display_safe_area())
	return screen.intersection(safe) if safe.has_area() else screen


func _tool_rect(tool: String) -> Rect2:
	var middle := _area().get_center()
	var x := middle.x + (TOOLS.keys().find(tool) - (TOOLS.size() - 1) * 0.5) * TOOL_STEP
	return Rect2(Vector2(x, middle.y) - Vector2.ONE * TOOL_SIZE * 0.5, Vector2.ONE * TOOL_SIZE)


func _draw() -> void:
	if mode == Mode.PLAY:
		for button: String in TouchLayout.DEFAULTS:
			var held := _held.has(button)
			draw_texture_rect(_art[button + "Pressed"] if held else _art[button], button_rect(button), false,
					Color(1, 1, 1, HELD_ALPHA if held else IDLE_ALPHA))
	elif mode == Mode.EDIT:
		_draw_editor()


func _draw_editor() -> void:
	draw_rect(get_viewport_rect(), UIScreen.BODY)
	var middle := _area().get_center()
	_font.draw(self, "Drag the buttons to move them.\nTouch one to change its size.",
			Rect2(middle.x - 300, middle.y - 190, 600, 60), UIScreen.LIGHT, 1, 1)
	for tool: String in TOOLS:
		var rect := _tool_rect(tool)
		draw_texture_rect(_art[tool], rect, false)
		_font.draw(self, TOOLS[tool], Rect2(rect.position.x - 30, rect.end.y + 8, rect.size.x + 60, 30),
				UIScreen.LIGHT, 1, 1)
	for button: String in TouchLayout.DEFAULTS:
		var rect := button_rect(button)
		draw_texture_rect(_art[button], rect, false)
		if button == _chosen:
			draw_arc(rect.get_center(), rect.size.x * 0.5 + 4, 0, TAU, 64, UIScreen.FOCUS, 5.0, true)
