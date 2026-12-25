class_name AchievementToast
extends Node2D
## Aviso no alto da tela quando sai uma conquista. No original quem avisava era o proprio Xbox 360;
## este usa as cores e as letras do jogo. Se sairem varias, mostra uma de cada vez.

signal shown

const SIZE := Vector2(560, 92)
const TOP := 14.0
const MOVE_TIME := 0.3
const HOLD_TIME := 4.0
const ART := Rect2(18, 14, 64, 64)
const TITLE := "Achievement unlocked - %dG"

var _ctx: UIContext
var _waiting: Array[Achievements.Entry] = []
var _time := 0.0


func _init(ctx: UIContext) -> void:
	_ctx = ctx
	z_index = 100
	visible = false


func add(entry: Achievements.Entry) -> void:
	_waiting.append(entry)
	if _waiting.size() == 1:
		_begin()


func current() -> Achievements.Entry:
	return null if _waiting.is_empty() else _waiting[0]


func _begin() -> void:
	_time = 0.0
	visible = true
	_place()
	queue_redraw()
	shown.emit()


func _process(delta: float) -> void:
	if _waiting.is_empty():
		return
	_time += delta
	if _time >= MOVE_TIME * 2.0 + HOLD_TIME:
		_waiting.pop_front()
		if _waiting.is_empty():
			visible = false
			return
		_begin()
	_place()


## Desce do alto e volta por onde veio.
func _place() -> void:
	var inside := minf(minf(_time, MOVE_TIME * 2.0 + HOLD_TIME - _time) / MOVE_TIME, 1.0)
	position = Vector2((get_viewport_rect().size.x - SIZE.x) * 0.5,
			lerpf(-SIZE.y, TOP, 1.0 - (1.0 - inside) ** 2)).floor()


func _draw() -> void:
	var entry := current()
	if entry == null:
		return
	draw_rect(Rect2(Vector2.ZERO, SIZE), UIScreen.DARK)
	draw_rect(Rect2(5, 5, SIZE.x - 10, SIZE.y - 10), UIScreen.BODY)
	draw_rect(Rect2(5, 5, 6, SIZE.y - 10), UIScreen.FOCUS)
	var art := _ctx.texture(Achievements.ART % entry.id)
	if art != null:
		draw_texture_rect(art, ART, false)
	var font := _ctx.loc.large_font
	font.draw(self, TITLE % entry.points, Rect2(100, 14, SIZE.x - 110, 30), UIScreen.FOCUS)
	font.draw(self, entry.name, Rect2(100, 46, SIZE.x - 110, 30), Color.WHITE)
