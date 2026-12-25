class_name LevelCamera
extends RefCounted
## Camera da partida, igual a original (0x82110F60 a 0x82111878). Aproximacao em pixels por
## tile, numa tela de 1280x720. Conferida com o codigo original em tests/compare_camera.gd.

## WHOLE, FOLLOW e CLOSE sao a escolha do jogador; LEAVE afasta ao sair da fase.
enum Mode { WHOLE, FOLLOW, CLOSE, LEAVE }

const LOOK_AHEAD := 0.25  # segundos a frente do movimento (0x8274E378)
const MAX_ZOOM := {Mode.FOLLOW: 40.0, Mode.CLOSE: 70.0}
const PAN := {Mode.FOLLOW: 7.0, Mode.CLOSE: 4.0}  # alcance do analogico direito, em tiles
const WHOLE_AREA := Vector2(1180, 570)  # a fase inteira cabe aqui, abaixo da barra de tempo
const WHOLE_RAISE := 25.0
const FOLLOW_AREA := Vector2(880, 470)
const HALF_SCREEN := Vector2(412.5, 212.5)  # quanto da tela fica sempre dentro da fase
const SPEED := 3.0
const LEAVE_SPEED := 10.0
const MAX_STEP := 0.1

static var preferred := Mode.FOLLOW  # vale para todas as fases (0x8274E418)

var center := Vector2.ZERO
var zoom := 1.0
var target := Vector2.ZERO
var target_zoom := 1.0
var mode := Mode.FOLLOW
var speed := SPEED
var size := Vector2.ONE  # da fase, em tiles


## Mostra a fase inteira, sem transicao.
func reset(level_size: Vector2) -> void:
	size = level_size
	mode = preferred
	speed = SPEED
	target_zoom = whole_zoom(size)
	target = _whole_center()
	zoom = target_zoom
	center = target


## Afasta ate a fase inteira. Terminou quando settled() for verdade.
func leave() -> void:
	mode = Mode.LEAVE
	speed = LEAVE_SPEED


func cycle_mode() -> void:
	if mode == Mode.LEAVE:
		return
	mode = ((mode + 1) % 3) as Mode
	preferred = mode


func settled() -> bool:
	return center.distance_squared_to(target) <= 0.01 and absf(zoom - target_zoom) <= 0.1


## `low` e `high` limitam o que precisa aparecer. `stick`: analogico direito, Y para cima.
func update(delta: float, low: Vector2, high: Vector2, stick := Vector2.ZERO) -> void:
	if low.x > high.x or low.y > high.y:
		return
	var pan := Vector2.ZERO
	if stick.length_squared() > 0.09:
		pan = stick * PAN.get(mode, 0.0)
	match mode:
		Mode.WHOLE:
			target_zoom = whole_zoom(size)
			_aim(_whole_center(), pan)
		Mode.LEAVE:
			target_zoom = whole_zoom(size)
			target = _whole_center()
		_:
			var fit := FOLLOW_AREA / (high - low).max(Vector2.ONE)
			target_zoom = minf(minf(fit.x, fit.y), MAX_ZOOM[mode])
			_aim((low + high) * 0.5, pan)
	var amount := speed * clampf(delta, 0.0, MAX_STEP)
	zoom += (target_zoom - zoom) * amount
	center += (target - center) * amount
	if settled():
		speed = SPEED


static func whole_zoom(level_size: Vector2) -> float:
	return minf(WHOLE_AREA.x / level_size.x, WHOLE_AREA.y / level_size.y)


func _whole_center() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.5 - WHOLE_RAISE / whole_zoom(size))


## Mantem a tela dentro da fase, antes e depois do analogico (0x82111230).
func _aim(point: Vector2, pan: Vector2) -> void:
	var margin := (HALF_SCREEN / target_zoom).min(size * 0.5)
	target = (point.clamp(margin, size - margin) + pan).clamp(margin, size - margin)
