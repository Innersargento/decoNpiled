class_name CategoryScreen
extends ScreenController
## Tutorial, N+, desafio ou os do jogador (0x82177890).

const GROUPS: Array[String] = ["tutorial", "episodes", "expert", "user"]
const FIRST := 1  # abre em N+, como o original

var _list: CategoryList


func _setup() -> void:
	var names := PackedStringArray()
	for group in GROUPS:
		names.append(_text(Campaign.GROUPS[group][3]))
	_list = CategoryList.new(app.ctx, names, FIRST)
	screen.list = _list


func navigate(nav: UIScreen.Nav, _held: bool) -> void:
	var step := int(nav == UIScreen.Nav.DOWN) - int(nav == UIScreen.Nav.UP)
	var next := clampi(_list.selected + step, 0, GROUPS.size() - 1)
	if next != _list.selected:
		_list.selected = next
		screen.queue_redraw()
		_play(SOUND_MOVE)


func click(pos: Vector2) -> bool:
	var row := _list.row_at(pos)
	if row < 0:
		return false
	_list.selected = row
	app.accept(self)
	return true


func accept() -> void:
	_play(SOUND_FORWARD)
	app.episode_group = GROUPS[_list.selected]
	app.open("SelectChapterScreen")
