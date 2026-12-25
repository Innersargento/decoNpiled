class_name EditorTouch
extends Node2D
## Editor no celular: botoes nas laterais, um dedo coloca, dois dedos movem e aproximam.
## Nao existe no original.

signal pressed(button: String)

const LEFT := ["Pause", "Objects", "Options", "Turn"]
const RIGHT := ["Play", "Undo", "Redo", "Erase", "Camera"]
const SIZE := 84.0
const GAP := 14.0
const MARGIN := 16.0
const SLACK := 14.0  # o dedo treme: ate aqui ainda e um toque
const ALPHA := 0.8
const OFF_ALPHA := 0.25

var erasing := false

var _editor: LevelEditor
var _fingers: Dictionary = {}  # dedo -> posicao, so os que estao na fase
var _start := Vector2.ZERO
var _waiting := false  # um dedo desceu e ainda nao se sabe se coloca, arrasta ou move a camera
var _stroking := false
var _art: Dictionary = {}


func _init(_font: BitmapFont, editor: LevelEditor) -> void:
	_editor = editor
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for button: String in LEFT + RIGHT:
		_art[button] = load(KeyArt.TOUCH_DIR + button + ".png")
	visibility_changed.connect(_forget_fingers)


func button_rect(button: String) -> Rect2:
	var area := get_viewport_rect().grow(-MARGIN)
	if OS.has_feature("mobile"):
		var safe := get_viewport().get_screen_transform().affine_inverse() * Rect2(DisplayServer.get_display_safe_area())
		if safe.has_area():
			area = area.intersection(safe.grow(-MARGIN))
	var on_right := button in RIGHT
	var row: int = (RIGHT if on_right else LEFT).find(button)
	return Rect2(area.end.x - SIZE if on_right else area.position.x, area.position.y + row * (SIZE + GAP), SIZE, SIZE)


func _process(_delta: float) -> void:
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_down(event.index, event.position)
		else:
			_up(event.index, event.position)
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		_move(event.index, event.position)


func _down(finger: int, pos: Vector2) -> void:
	for button: String in LEFT + RIGHT:
		if button_rect(button).has_point(pos):
			if button == "Erase":
				erasing = not erasing
			else:
				pressed.emit(button)
			return
	_fingers[finger] = pos
	if _fingers.size() == 1:
		_start = pos
		_waiting = true
		_editor.aim(pos)
	else:
		_end_stroke(pos)
		_waiting = false


func _move(finger: int, pos: Vector2) -> void:
	if _fingers.size() >= 2:
		_pinch(finger, pos)
		return
	_fingers[finger] = pos
	if _stroking:
		_editor.stroke(LevelEditor.Phase.MOVE, pos, erasing)
	elif _waiting:
		var draws := erasing or _editor.tool.paints() or _editor.tool.marks_area()
		if draws and pos.distance_to(_start) > SLACK:
			_stroking = true
			_editor.stroke(LevelEditor.Phase.DOWN, _start, erasing)
			_editor.stroke(LevelEditor.Phase.MOVE, pos, erasing)
		else:
			_editor.aim(pos)


func _up(finger: int, pos: Vector2) -> void:
	if not _fingers.erase(finger):
		return
	if _waiting and not _stroking:
		_editor.stroke(LevelEditor.Phase.DOWN, pos, erasing)
		_stroking = true
	_end_stroke(pos)
	_waiting = false


func _end_stroke(pos: Vector2) -> void:
	if _stroking:
		_editor.stroke(LevelEditor.Phase.UP, pos, erasing)
	_stroking = false


func _pinch(finger: int, pos: Vector2) -> void:
	var keys := _fingers.keys()
	var pair := [keys[0], keys[1]]
	if finger not in pair:
		return
	var other: Vector2 = _fingers[pair[1] if finger == pair[0] else pair[0]]
	var before: Vector2 = _fingers[finger]
	_fingers[finger] = pos
	_editor.pan((pos - before) * 0.5)
	_editor.zoom_at((pos + other) * 0.5, maxf(pos.distance_to(other), 1.0) / maxf(before.distance_to(other), 1.0))


func _forget_fingers() -> void:
	_fingers.clear()
	_waiting = false
	_stroking = false


func _is_useful(button: String) -> bool:
	match button:
		"Undo":
			return _editor.can_undo()
		"Redo":
			return _editor.can_redo()
		"Turn":
			return _editor.tool.can_turn()
		"Options":
			return not _editor.tool.options.is_empty()
	return true


func _draw() -> void:
	for button: String in LEFT + RIGHT:
		var rect := button_rect(button)
		draw_texture_rect(_art[button], rect, false, Color(1, 1, 1, ALPHA if _is_useful(button) else OFF_ALPHA))
		if button == "Erase" and erasing:
			draw_arc(rect.get_center(), SIZE * 0.5 + 3, 0, TAU, 48, UIScreen.FOCUS, 5.0, true)
