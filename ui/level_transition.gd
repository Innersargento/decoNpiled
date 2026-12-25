class_name LevelTransition
extends RefCounted
## A fase viaja entre a tela cheia e a miniatura na tela de episodios (0x8217F0F0).

enum Kind { ENTER, LEAVE }

const DURATION := 1.0
const FADE := 0.3  # a imagem surge antes de crescer, ou some depois de encolher
const MOVE := 0.7
const SCREEN_WIDTH := 1280.0
const TOP := 50.0  # a barra de tempo fica acima da fase

var kind: Kind
var time := 0.0
var _thumb: Rect2
var _whole: Rect2


func _init(new_kind: Kind, thumb: Rect2, level_size: Vector2) -> void:
	kind = new_kind
	_thumb = thumb
	var size := level_size * LevelCamera.whole_zoom(level_size)
	_whole = Rect2(Vector2((SCREEN_WIDTH - size.x) * 0.5,
			(LevelCamera.WHOLE_AREA.y - size.y) * 0.5 + TOP), size)


## Devolve true quando terminou.
func advance(delta: float) -> bool:
	time += delta
	return time > DURATION


func rect() -> Rect2:
	var part := clampf((time - FADE if kind == Kind.ENTER else time) / MOVE, 0.0, 1.0)
	var amount := part * part * part
	var from := _thumb if kind == Kind.ENTER else _whole
	var to := _whole if kind == Kind.ENTER else _thumb
	return Rect2(from.position.lerp(to.position, amount), from.size.lerp(to.size, amount))


func alpha() -> float:
	return clampf((time if kind == Kind.ENTER else DURATION - time) / FADE, 0.0, 1.0)
