class_name CharacterArt
extends Node2D
## Personagem .nchar dentro de uma tela, no meio de uma area (0x822093F8).

var colors: Array[Color] = []

var _character: Character
var _animation: String
var _animated: bool
var _time := 0.0
var _poses: Array[Character.Pose]
var _base: Transform2D
var _canvas: SmoothCanvas
var _seen := Transform2D(0.0, Vector2.INF)


## `zoom`: tamanho de 1 unidade do personagem em relacao ao menor lado da area.
func _init(character: Character, animation: String, area: Vector2, zoom: float, animated: bool) -> void:
	_character = character
	_animation = animation
	_animated = animated
	var pixels := minf(area.x, area.y) * zoom
	_base = Transform2D(Vector2(pixels, 0), Vector2(0, -pixels), area * 0.5)  # Y para cima
	_poses = character.pose(animation)
	_canvas = SmoothCanvas.new(_paint)
	add_child(_canvas)


func _process(delta: float) -> void:
	if _animated:
		_time += delta
		_poses = _character.pose(_animation, _time)
	elif _seen == get_global_transform_with_canvas():
		return
	_seen = get_global_transform_with_canvas()
	_canvas.refresh(_character.bounds(_base, _poses))


func _paint(canvas: CanvasItem) -> void:
	_character.draw(canvas, _base, _poses, colors)
