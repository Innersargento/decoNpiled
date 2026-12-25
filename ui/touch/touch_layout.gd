class_name TouchLayout
extends RefCounted
## Onde fica e de que tamanho e cada botao de toque. A posicao e contada do canto mais proximo,
## para servir em telas de qualquer formato.

const MIN_SIZE := 56.0
const MAX_SIZE := 280.0
## botao -> [canto, distancia ate o canto, tamanho]
const DEFAULTS := {
	"Left": [Vector2(0, 1), Vector2(110, -120), 160.0], "Right": [Vector2(0, 1), Vector2(290, -120), 160.0],
	"Jump": [Vector2(1, 1), Vector2(-130, -130), 190.0], "Pause": [Vector2(1, 0), Vector2(-56, 56), 76.0],
	"Restart": [Vector2(1, 0), Vector2(-56, 146), 76.0], "Camera": [Vector2(1, 0), Vector2(-56, 236), 76.0],
}

static var path := "user://touch.cfg"  # os testes usam outro

var _spots: Dictionary = {}


func _init() -> void:
	reset()
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	for button: String in DEFAULTS:
		var saved: Variant = file.get_value("touch", button, null)
		if saved is Array and saved.size() == 3:
			_spots[button] = saved


func reset() -> void:
	_spots = DEFAULTS.duplicate(true)


func save() -> void:
	var file := ConfigFile.new()
	for button: String in _spots:
		file.set_value("touch", button, _spots[button])
	var err := file.save(path)
	if err != OK:
		push_error("Botoes de toque nao salvos: %s" % error_string(err))


func rect(button: String, area: Rect2) -> Rect2:
	var spot: Array = _spots[button]
	var half := Vector2.ONE * float(spot[2]) * 0.5
	var center: Vector2 = area.position + spot[0] * area.size + spot[1]
	return Rect2(center.clamp(area.position + half, area.end - half) - half, half * 2.0)


func move(button: String, center: Vector2, area: Rect2) -> void:
	var half := Vector2.ONE * float(_spots[button][2]) * 0.5
	center = center.clamp(area.position + half, area.end - half)
	var corner := ((center - area.position) / area.size).round()
	_spots[button][0] = corner
	_spots[button][1] = center - area.position - corner * area.size


func resize(button: String, change: float) -> void:
	_spots[button][2] = clampf(_spots[button][2] + change, MIN_SIZE, MAX_SIZE)
