class_name EditorSession
extends Node2D
## O editor aberto dentro do App: a fase em edicao, os menus dela, o teste e os arquivos.

var editor: LevelEditor
var touch: EditorTouch
var test: TestGame  # null enquanto se edita
var place := ["", 0]  # episodio e posicao da ultima fase aberta ou salva

var _app: App


func _init(app: App) -> void:
	_app = app
	editor = LevelEditor.new(app.ctx)
	editor.view.objects.ninja_colors = app.costumes.colors(app.settings.values["NinjaSelect"])
	editor.wants.connect(_on_wanted)
	editor.warned.connect(func(title: int, body: int) -> void: app.tell(app.ctx.loc.text(title), body))
	editor.sounded.connect(app.sounds.play)
	add_child(editor)
	touch = EditorTouch.new(app.ctx.loc.large_font, editor)
	touch.visible = false
	touch.pressed.connect(_on_touch_button)
	add_child(touch)


func set_active(active: bool) -> void:
	editor.set_active(active and test == null)
	if test != null:
		test.paused = not active


func hint() -> Dictionary:
	return editor.hint() if test == null else {}


func open_menu() -> void:
	stop_test()
	_app.sounds.play(ScreenController.SOUND_FORWARD)
	_app.open("LevelEditorMenu")


## Botao de voltar do celular.
func go_back() -> void:
	if test != null:
		stop_test()
	else:
		open_menu()


func handle(event: InputEvent) -> void:
	var is_pointer := event is InputEventMouse
	if is_pointer and event.device == InputEvent.DEVICE_ID_EMULATION:  # quem cuida do dedo e o EditorTouch
		return
	if event.is_pressed() and _is_start(event):
		open_menu()
	elif test != null:
		_test_input(event)
	elif event.is_pressed() and event is InputEventKey and event.is_action_pressed("ui_cancel"):
		open_menu()
	elif not (is_pointer and event.is_pressed() and _hint_clicked(event)):
		editor.handle(event)


func _is_start(event: InputEvent) -> bool:
	return event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START


## No teste, B, Y e Back voltam para a edicao (0x82147638).
func _test_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			test.confirm()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("editor_test") \
			or event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK:
		stop_test()
	elif event.is_action_pressed("camera_mode"):
		test.cycle_camera()
	elif event.is_action_pressed("game_retry"):
		test.give_up()
	elif event.is_action_pressed("ui_accept") or event is InputEventKey and event.is_action_pressed("game_jump"):
		test.confirm()


func _hint_clicked(event: InputEventMouse) -> bool:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return false
	match _app.hint_key_at(event.position):
		"UNDO":
			editor.undo()
		"TEST":
			start_test()
		"OBJECTS":
			_on_wanted("objects")
		"OPTIONS":
			editor.ask_options()
		"ROTATE":
			editor.turn(1)
		"":
			return false
	return true


func _on_touch_button(button: String) -> void:
	match button:
		"Pause":
			open_menu()
		"Play":
			start_test()
		"Objects":
			_on_wanted("objects")
		"Options":
			editor.ask_options()
		"Undo":
			editor.undo()
		"Redo":
			editor.redo()
		"Turn":
			editor.turn(1)
		"Camera":
			editor.cycle_camera()


func _on_wanted(what: String) -> void:
	match what:
		"test":
			start_test()
		"objects":
			_app.open("LevelEditorSelectObject")
		"options":
			_app.open("LevelEditorObjectOptions")


# --- Teste ---

func start_test() -> void:
	if test != null or editor.level == null:
		return
	_app.sounds.play(ScreenController.SOUND_POPUP)
	editor.tool.reset()
	test = TestGame.new(_app.ctx, editor.level, editor.camera_spot())
	_app.connect_game(test)
	add_child(test)
	editor.visible = false


func stop_test() -> void:
	if test == null:
		return
	_app.sounds.play(ScreenController.SOUND_BACK)
	editor.show_from(test.camera_spot())
	editor.visible = true
	_app.forget_game(test)
	test = null


# --- Fase: nova, abrir, salvar e sair ---

func ask_new() -> void:
	_discard_first(func() -> void: (_app.open("LevelEditorMenuLevelSettings") as LevelSettingsScreen).create())


func ask_load() -> void:
	_discard_first(func() -> void: _app.open("SelectChapterScreen", LevelPickerScreen.new(false)))


func ask_save() -> void:
	var problem := editor.problem()
	if problem != 0:
		_app.tell(_app.ctx.loc.text(2200), problem)
	else:
		_app.open("SelectChapterScreen", LevelPickerScreen.new(true))


func ask_exit() -> void:
	_discard_first(_app.close_editor)


func open_level(level: LevelData, is_dirty := false) -> void:
	_app.close_all_screens()
	editor.open_level(level, is_dirty)


func load_level(episode: Campaign.Episode, index: int) -> void:
	var level := UserLevels.load_level(episode.path, index)
	if level == null:
		_app.tell("", 2111)
		return
	place = [episode.path, index]
	open_level(level)
	_app.tell("", 2110)


func save_level(episode: Campaign.Episode, index: int) -> void:
	if UserLevels.save_level(episode.path, index, editor.level) != OK:
		_app.tell("", 2102)
		return
	_app.campaign.forget(episode)
	place = [episode.path, index]
	editor.dirty = false
	_app.close_all_screens()
	_app.tell("", 2100)


func _discard_first(action: Callable) -> void:
	if editor.dirty:
		_app.ask(2050, action)
	else:
		action.call()
