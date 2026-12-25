class_name LevelPickerScreen
extends EpisodeScreen
## A mesma lista de episodios, para o editor abrir ou salvar uma fase: aqui se escolhe tambem
## qual das cinco. Ao salvar, a primeira linha e um episodio novo.

const NAME := "Episode %d"
const MAX_EPISODES := COLUMN_BUTTONS * Campaign.PER_COLUMN - 1

var _saving: bool
var _rows: Array[Campaign.Episode] = []


func _init(saving: bool) -> void:
	_saving = saving


func accept() -> void:
	if _list.rows.is_empty():
		return
	var episode := _list.current()
	var index := _list.chosen_level
	_play(SOUND_CLICK)
	if not _saving:
		if _list.load_level(episode, index) != null:
			app.editing.load_level(episode, index)
	elif episode.path.is_empty():
		app.ask_text(_text(1130), 1117, _free_name(), _create.bind(index))
	elif UserLevels.has_level(episode.path, index):
		app.ask(2051, app.editing.save_level.bind(episode, index))
	else:
		app.editing.save_level(episode, index)


func navigate(nav: UIScreen.Nav, held: bool) -> void:
	if nav == UIScreen.Nav.UP or nav == UIScreen.Nav.DOWN:
		_step_row(-1 if nav == UIScreen.Nav.UP else 1)
	elif not _list.rows.is_empty() and not held:
		_play(SOUND_CHANGE)
		_list.chosen_level = posmod(_list.chosen_level + (-1 if nav == UIScreen.Nav.LEFT else 1), Campaign.LEVELS)


func key(pressed: String) -> void:
	if pressed == "LT" or pressed == "RT":
		if screen.navigate(UIScreen.Nav.LEFT if pressed == "LT" else UIScreen.Nav.RIGHT):
			_show_column(_list.selected)
	else:
		super(pressed)


func click(pos: Vector2) -> bool:
	var row := _list.row_at(pos)
	if row == _list.selected and row >= 0:
		var index := _list.level_at(pos)
		if index >= 0:
			_list.chosen_level = index
			app.accept(self)
		return true
	return super(pos)


func hint() -> Dictionary:
	if _list.rows.is_empty():
		return {4: ["B", 22]}
	var entry := {5: ["LSLeft", "Level"], 6: ["LSUp", 10056], 3: ["A", 21], 4: ["B", 22]}
	if _rows.size() > Campaign.PER_COLUMN:
		entry[2] = ["RT", 10057]
	var episode := _list.current()
	if not episode.path.is_empty():
		entry[1] = ["EDIT", 1102]
	var level := _list.load_level(episode, _list.chosen_level) if not episode.path.is_empty() else null
	if level != null:
		entry[0] = ["", "%d - %s" % [_list.chosen_level, level.name]]
	return entry


func refresh() -> void:
	_read()
	super()


func _setup() -> void:
	app.episode_group = Campaign.USER
	_read()
	super()
	screen.texts["TitleTxt"] = _text(2003 if _saving else 2002)
	_list.chosen_level = app.editing.place[1]
	for i in _rows.size():
		if _rows[i].path == app.editing.place[0]:
			_select(i)
			_list.jump()


## No fim de uma coluna, as setas seguem para a outra.
func _step_row(step: int) -> void:
	var index := _first_row() + _list.selected + step
	if index < 0 or index >= _rows.size():
		return
	_play(SOUND_CHANGE)
	if index >= _first_row() and index < _first_row() + Campaign.PER_COLUMN:
		_list.select(index - _first_row())
	else:
		_select(index)


func _read() -> void:
	_rows = app.campaign.episodes(Campaign.USER)
	if _saving and _rows.size() < MAX_EPISODES:
		var fresh := Campaign.Episode.new()
		fresh.group = Campaign.USER
		fresh.name = _text(1130)
		_rows.push_front(fresh)


func _episodes() -> Array[Campaign.Episode]:
	return _rows


## Ja vem um nome, para dar para salvar sem teclado nenhum.
func _free_name() -> String:
	var number := 1
	while UserLevels.is_name_used(NAME % number):
		number += 1
	return NAME % number


## Devolve false para o nome ser digitado outra vez.
func _create(title: String, index: int) -> bool:
	if UserLevels.is_name_used(title):
		app.tell("", 1115)
		return false
	var episode := Campaign.Episode.new()
	episode.group = Campaign.USER
	episode.path = UserLevels.create(title)
	episode.name = title
	if episode.path.is_empty():
		app.tell("", 2102)
	else:
		app.editing.save_level.call_deferred(episode, index)
	return true
