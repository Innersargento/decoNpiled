class_name EpisodeScreen
extends ScreenController
## Escolha de episodio (SelectChapterScreen): uma coluna de 5 por vez.

const COLUMN_BUTTON := "ButtonEpisodeColumn"
const COLUMN_BUTTONS := 21
const UNUSED := ["LoadingTxt", "WaitingIcon1", "DeviceTxt", "ButtonDistract"]
const ZOOM_ART := "ZoomArt"  # imagem da fase durante a transicao

var _list: EpisodeList
var _transition: LevelTransition
var _on_arrived: Callable
var _playing_level := 0
var _from_menu := true


## Aberta no meio da partida: ja no lugar, sem barra de ajuda.
func open_in_game() -> void:
	_from_menu = false
	_list.jump()


func show_episode(episode: Campaign.Episode) -> void:
	_select(episode.index)


## Leva a imagem da fase da miniatura a tela cheia, ou o contrario, e depois chama `done`.
func play(kind: LevelTransition.Kind, picture: Texture2D, level: LevelData, index: int, done: Callable) -> void:
	var size := Vector2(level.width, level.height)
	var list_rect := screen.element("ChaptersList").rect
	_transition = LevelTransition.new(kind, _list.level_rect(index, size, list_rect), size)
	_playing_level = index
	_on_arrived = done
	screen.textures[ZOOM_ART] = picture


func process(delta: float) -> void:
	if _transition == null or not _list.settled():
		return
	var arrived := _transition.advance(delta)
	var alpha := _transition.alpha()
	screen.element(ZOOM_ART).rect = _transition.rect()
	screen.tints[ZOOM_ART] = Color(1, 1, 1, alpha)
	screen.hidden_elements.erase(ZOOM_ART)
	_list.covered_level = _playing_level if alpha >= 1.0 else -1
	if arrived:
		_transition = null
		_on_arrived.call()


func cancel() -> void:
	if _transition == null:
		super()


func accept() -> void:
	if _transition != null:
		return
	if _list.rows.is_empty():
		return
	var episode := _list.current()
	_play(SOUND_CLICK)
	if app.campaign.next_level(episode) < 0:  # episodio do jogador ainda sem fases
		return
	if app.campaign.is_unlocked(episode):
		_play(SOUND_FORWARD)
		app.start_game(episode, app.campaign.next_level(episode))


## Y: trocar o nome ou apagar um episodio do jogador.
func key(pressed: String) -> void:
	if pressed == "Y" and _transition == null and not _list.rows.is_empty() and _list.current().is_user() \
			and not _list.current().path.is_empty():
		_play(SOUND_CLICK)
		(app.open("SelectChapterOptions") as EpisodeOptionsScreen).edit(_list.current(), refresh)


## Le de novo a lista do grupo, que mudou.
func refresh() -> void:
	_place_tabs()
	_select(clampi(_first_row() + _list.selected, 0, maxi(_episodes().size() - 1, 0)))


func navigate(nav: UIScreen.Nav, _held: bool) -> void:
	if _transition != null:
		return
	if nav == UIScreen.Nav.UP or nav == UIScreen.Nav.DOWN:
		_play(SOUND_CHANGE)
		var step := -1 if nav == UIScreen.Nav.UP else 1
		_list.select(clampi(_list.selected + step, 0, maxi(_list.rows.size() - 1, 0)))
	elif screen.navigate(nav):
		_show_column(_list.selected)


## Montada por codigo no original (0x8217EB88).
func hint() -> Dictionary:
	if _transition != null:
		return {0: ["", ""]} if _from_menu else {}  # do menu, a barra fica vazia ate a fase abrir
	if _list.rows.is_empty():
		return {4: ["B", 22]}
	var entry := {5: ["LSLeft", 10057], 6: ["LSUp", 10056], 3: ["A", 21], 4: ["B", 22]}
	if app.episode_group == Campaign.USER:
		entry[1] = ["EDIT", 1102]
	return entry


## O destaque das abas e a coluna aberta: so muda com o toque completo.
func hover(_pos: Vector2) -> void:
	pass


func swipe(nav: UIScreen.Nav) -> void:
	navigate(nav, false)


func click(pos: Vector2) -> bool:
	var row := _list.row_at(pos)
	if row < 0 or _transition != null:
		return _transition != null
	if row == _list.selected:
		app.accept(self)
	else:
		_play(SOUND_CHANGE)
		_list.select(row)
	return true


func _setup() -> void:
	for element: String in UNUSED:
		screen.hidden_elements[element] = true
	screen.texts["TitleTxt"] = _text(Campaign.GROUPS[app.episode_group][3])
	_list = EpisodeList.new(app.ctx, app.campaign)
	screen.list = _list
	screen.hidden_elements[ZOOM_ART] = true
	_place_tabs()
	_select(app.last_episode.get(app.episode_group, 0))


## Uma aba por coluna, com o numero do primeiro episodio dela (0x8217FF98).
func _place_tabs() -> void:
	var last := maxi(floori(float(_episodes().size() - 1) / Campaign.PER_COLUMN), 0)
	screen.element("PanelEpisode").rect.position = Vector2(
			(1.0 - float(last) / COLUMN_BUTTONS) * 558.0 + 82.0, 106.0)
	for i in COLUMN_BUTTONS:
		screen.element(COLUMN_BUTTON + str(i)).number = i * Campaign.PER_COLUMN
		if i > last:
			screen.hidden_elements[COLUMN_BUTTON + str(i)] = true
	if _episodes().is_empty():
		screen.hidden_elements.erase("EmptyTxt")
	else:
		screen.hidden_elements["EmptyTxt"] = true


func _select(index: int) -> void:
	screen.set_focus(COLUMN_BUTTON + str(floori(float(index) / Campaign.PER_COLUMN)))
	_show_column(index % Campaign.PER_COLUMN)


func _on_activated(_button: String) -> void:
	_show_column(0)


func _show_column(row: int) -> void:
	var first := _first_row()
	_list.show_rows(_episodes().slice(first, first + Campaign.PER_COLUMN), row)


func _first_row() -> int:
	return screen.focus_name().trim_prefix(COLUMN_BUTTON).to_int() * Campaign.PER_COLUMN


func _episodes() -> Array[Campaign.Episode]:
	return app.campaign.episodes(app.episode_group)
