class_name App
extends Node2D
## Raiz do jogo: guarda os servicos, a pilha de telas e a partida, e entrega os comandos a
## quem esta na frente. O que cada tela faz fica em ui/screens/.
## Argumentos apos "--": --screen=<tela>, --focus=<elemento>, --play=<grupo>:<episodio>:<fase>,
## --wait=<segundos>, --screenshot=<png>.

const REPEAT_DELAY := 0.4
const REPEAT_INTERVAL := 0.1
const CONFIRM_TIME := 20  # segundos
const NAV_ACTIONS := ["ui_left", "ui_right", "ui_up", "ui_down"]  # na ordem de UIScreen.Nav

var ctx: UIContext
var settings: Settings
var costumes: Costumes
var campaign: Campaign
var achievements: Achievements
var sounds: SoundPlayer
var game: Game
var performance: PerformanceOverlay
var editing: EditorSession  # so com o editor de fases aberto
var stack: Array[ScreenController] = []  # a ultima recebe os comandos
var episode_group := "episodes"
const TAP_SLACK := 24.0  # o dedo treme: ate aqui ainda e um toque
const SWIPE_STEP := 70.0  # arrasto que anda um item

var last_episode: Dictionary = {}  # grupo -> indice, para voltar ao mesmo lugar

## Simples o bastante para so redesenhar quando mudam.
const RESTING := ["MainMenu", "HelpAndOptions", "PauseDialog"]
## Telas com regra propria; as demais usam ScreenController.
var _controllers := {
	"PressButtonScreen": PressButtonScreen, "MainMenu": MainMenuScreen,
	"HelpAndOptions": HelpAndOptionsScreen, "HowToPlay": HowToPlayScreen, "Settings": SettingsScreen,
	"Credits": CreditsScreen, "SelectCategoryScreen": CategoryScreen,
	"SelectChapterScreen": EpisodeScreen, "PauseDialog": PauseScreen,
	"Controls": ControlsScreen, "StoryScreen": InfoScreen,
	"PopupHintScreen": HintPopupScreen, "GenericDialog": DialogScreen,
	"CampaignGameResults": ResultsScreen, "LevelEditorMenu": EditorMenuScreen,
	"LevelEditorMenuLevelSettings": LevelSettingsScreen, "LevelEditorSelectObject": ToolScreen,
	"LevelEditorObjectOptions": ToolOptionsScreen, "SelectChapterOptions": EpisodeOptionsScreen,
}
var _game_sounds: GameSounds
var _stage := Node2D.new()
var _backdrop: MenuBackdrop
var _background: UIScreen
var _hint: HintBar
var _snapshot: LevelSnapshot
var _repeat := 0.0
var _touch: TouchControls
var _toast: AchievementToast
var _pressed_on: ScreenController  # tela que recebeu o aperto; soltar so vale nela
var _pressed_at: Vector2
var _swipe_from: Vector2
var _swiping := false
var _sliding := false


func _ready() -> void:
	RenderingServer.set_default_clear_color(LevelView.COLOR_OUTSIDE)
	InputActions.register()
	var data := GameData.new()
	if data.open() == OK:
		_start(data)
		return
	set_process(false)
	set_process_unhandled_input(false)
	var importer := ImportScreen.new()
	add_child(importer)
	while data.open() != OK:
		await importer.imported
		data = GameData.new()
	importer.queue_free()
	set_process(true)
	set_process_unhandled_input(true)
	_start(data)


func _start(data: GameData) -> void:
	ctx = UIContext.new(data)
	settings = Settings.new()
	costumes = Costumes.parse(data.read("Costumes.txt").get_string_from_ascii())
	campaign = Campaign.new(data)
	achievements = Achievements.new()
	sounds = SoundPlayer.new(data)
	add_child(sounds)
	_game_sounds = GameSounds.new(sounds)
	performance = PerformanceOverlay.new()
	add_child(performance)
	apply_settings()
	KeyArt.detect()
	_backdrop = MenuBackdrop.new(ctx, sounds)
	_stage.add_child(_backdrop)
	_snapshot = LevelSnapshot.new(data)
	add_child(_snapshot)
	_touch = TouchControls.new(ctx.loc.large_font)
	_touch.pressed.connect(_on_touch_button)
	_touch.tapped.connect(_on_touch_tap)
	add_child(_touch)
	add_child(_stage)
	_toast = AchievementToast.new(ctx)
	_toast.shown.connect(sounds.play.bind(ScreenController.SOUND_SUCCESS))
	achievements.unlocked.connect(_toast.add)
	add_child(_toast)
	_backdrop.start()
	get_viewport().size_changed.connect(_fit)
	_fit()
	_start_from_args()
	_confirm_renderer()


func _process(delta: float) -> void:
	var current := top()
	if game != null:
		if current != null and not game.paused:
			sounds.mute_loops()
		game.paused = current != null
	if editing != null:
		editing.set_active(current == null)
	if _hint != null:
		_update_hint(current)
	_update_touch(current)
	if current == null or _touch.mode == TouchControls.Mode.EDIT:
		return
	_navigate(current, delta)
	current.process(delta)


## Os desenhos dos botoes seguem o que a pessoa usou por ultimo.
func _input(event: InputEvent) -> void:
	KeyArt.notice(event)
	Rumble.notice(event)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and top() != null and top().typed(event):
		return
	if event.is_echo():
		return
	if _touch.mode == TouchControls.Mode.EDIT:
		if event.is_action_pressed("ui_cancel"):
			_touch.finish_editing()
		return
	var current := top()
	if current == null and editing != null:
		editing.handle(event)
	elif current == null:
		_game_input(event)
	elif event is InputEventMouse:
		_pointer_input(current, event)
	elif event is InputEventKey or event is InputEventJoypadButton:
		if event.is_action_pressed("ui_accept"):
			accept(current)
		elif _is_button(event, JOY_BUTTON_START):
			current.key("START")
		elif event.is_action_pressed("ui_cancel"):
			cancel(current)
		elif event.is_action_pressed("ui_page_up") or _is_button(event, JOY_BUTTON_LEFT_SHOULDER):
			current.key("LT")
		elif event.is_action_pressed("ui_page_down") or _is_button(event, JOY_BUTTON_RIGHT_SHOULDER):
			current.key("RT")
		elif event.is_action_pressed("game_replay"):
			current.key("Y")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if editing != null:
			editing.stop_test()
		elif game != null and top() == null and game.phase == Game.Phase.PLAYING:
			open("PauseDialog")
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if ctx == null:  # ainda na tela de importar
			quit()
		elif _touch != null and _touch.mode == TouchControls.Mode.EDIT:
			_touch.finish_editing()
		elif top() != null:
			cancel(top())
		elif editing != null:
			editing.go_back()
		elif game != null:
			open("PauseDialog")


# --- Pilha de telas ---

func top() -> ScreenController:
	return null if stack.is_empty() else stack.back()


## `controller`: quem cuida da tela, se nao for o de sempre.
func open(screen_name: String, controller: ScreenController = null) -> ScreenController:
	var screen := ctx.open_screen(screen_name)
	if screen == null:
		return null
	if controller == null:
		controller = _controllers.get(screen_name, ScreenController).new()
	screen.rests = screen_name in RESTING
	controller.attach(self, screen)
	stack.append(controller)
	_add_to_stage(screen)
	return controller


func close(controller: ScreenController) -> void:
	controller.screen.close()
	stack.erase(controller)


func accept(controller: ScreenController) -> void:
	if controller.screen.state == UIScreen.State.OPEN:
		controller.accept()


func cancel(controller: ScreenController) -> void:
	if controller.screen.state == UIScreen.State.OPEN:
		controller.cancel()


func set_backdrop_muted(muted: bool) -> void:
	_backdrop.set_muted(muted)


## `body`: id do texto original ou texto pronto.
func ask(body: Variant, action: Callable) -> void:
	(open("GenericDialog") as DialogScreen).ask(body, action)


func tell(title: String, body_id: int) -> void:
	(open("GenericDialog") as DialogScreen).tell(title, body_id)


## Pede um texto; `done` recebe o que foi escrito.
func ask_text(title: String, body_id: int, text: String, done: Callable) -> void:
	(open("GenericDialog", TextEntryScreen.new()) as TextEntryScreen).ask(title, body_id, text, done)


func open_main_menu() -> void:
	_background = _add_to_stage(ctx.open_screen("MenuBackground"))
	_background.rests = true
	_hint = HintBar.new(ctx)
	_hint.screen.z_index = 1  # a barra fica acima dos dialogos
	_stage.add_child(_hint.screen)
	sounds.play_menu_music()
	open("MainMenu")
	achievements.check_progress(campaign)


## Aplica as opcoes salvas ao que ja esta funcionando.
func apply_settings() -> void:
	sounds.set_volumes(settings.values["SoundSlider"] * 0.01, settings.values["MusicSlider"] * 0.01)
	GameSounds.gore = settings.values["SelectionBoxGore"] == 1
	GameEffects.gore = GameSounds.gore
	performance.configure(settings.values)
	Rumble.enabled = settings.values["SelectionBoxVibration"] == 1
	if game != null:
		game.set_ninja_colors(costumes.colors(settings.values["NinjaSelect"]))


func open_achievements() -> void:
	open(AchievementsScreen.LAYOUT, AchievementsScreen.new())


func quit() -> void:
	get_tree().quit()


## O renderizador so muda ao abrir o jogo. O Android nao deixa o jogo se abrir de novo sozinho.
func ask_restart() -> void:
	if OS.has_feature("mobile"):
		ask("The renderer will change the next time you open the game. Close it now?", quit)
		return
	ask("The game needs to restart to change the renderer. Restart now?", func() -> void:
		if OS.has_feature(SmoothCanvas.HANDHELD):
			Renderer.ask_launcher_to_restart()
		else:
			OS.set_restart_on_exit(true, OS.get_cmdline_args())
		quit())


## No R36S o Vulkan pode abrir com a tela preta: sem um "sim" a tempo, o jogo fecha e o lancador
## o abre de novo em OpenGL.
func _confirm_renderer() -> void:
	if not Renderer.needs_confirmation():
		return
	if Renderer.running() != Renderer.VULKAN:
		quit()
		return
	ask("The game is now using Vulkan. Keep it? Without an answer, it goes back to OpenGL in %d seconds."
			% CONFIRM_TIME, Renderer.confirm)
	var give_up := func() -> void:
		if Renderer.needs_confirmation():
			quit()
	top().screen.closed.connect(give_up)
	get_tree().create_timer(CONFIRM_TIME).timeout.connect(give_up)


# --- Partida ---

func start_game(episode: Campaign.Episode, first_level := 0) -> void:
	last_episode[episode_group] = episode.index
	var from := top() as EpisodeScreen
	_close_all(from)
	_show_menu_scenery(false)
	game = Game.new(ctx, campaign, episode, first_level)
	connect_game(game)
	game.hint_shown.connect(_on_game_hint)
	game.finished.connect(_on_episode_finished)
	game.died.connect(achievements.count_death)
	game.level_left.connect(_on_level_left)
	sounds.play_game_music()
	add_child(game)
	move_child(game, 0)
	if from != null:
		_enter_level(from)


## O que toda partida tem, na campanha ou no teste do editor.
func connect_game(new_game: Game) -> void:
	new_game.set_ninja_colors(costumes.colors(settings.values["NinjaSelect"]))
	new_game.level_started.connect(sounds.play.bind(ScreenController.SOUND_POPUP))
	new_game.level_loaded.connect(_game_sounds.level_loaded)
	new_game.stepped.connect(_game_sounds.after_step)
	new_game.stepped.connect(func(sim: Simulation, _hits: PackedFloat32Array, _torn: bool) -> void:
		if not new_game.is_recorded():
			Rumble.after_step(sim))


## Depois de tirar uma partida: cala os sons continuos dela e a mostra no fundo dos menus.
func forget_game(old: Game) -> void:
	_backdrop.pin(old.recording)
	old.queue_free()
	_game_sounds.level_loaded()


# --- Editor ---

func open_editor() -> void:
	_close_all()
	_show_menu_scenery(false)
	editing = EditorSession.new(self)
	add_child(editing)
	move_child(editing, 0)
	editing.open_menu()


func close_editor() -> void:
	_close_all()
	editing.stop_test()
	editing.queue_free()
	editing = null
	_show_menu_scenery(true)
	open("MainMenu")


## A partida na tela, da campanha ou do teste do editor.
func playing() -> Game:
	return editing.test if editing != null else game


func close_all_screens() -> void:
	_close_all()


func hint_key_at(pos: Vector2) -> String:
	return _hint.key_at(_stage.get_global_transform().affine_inverse() * pos)


## A fase cresce da miniatura ate a tela cheia e a tela de episodios se fecha.
func _enter_level(screen: EpisodeScreen) -> void:
	game.covered = true
	_play_transition(screen, LevelTransition.Kind.ENTER, func() -> void:
		game.covered = false
		screen.screen.closed.connect(game.raise_overlay.bind(false))
		close(screen))


## A fase encolhe ate a miniatura e a seguinte cresce da dela.
func _on_level_left() -> void:
	episode_group = game.episode.group
	last_episode[episode_group] = game.episode.index
	var screen := open("SelectChapterScreen") as EpisodeScreen
	screen.open_in_game()
	game.raise_overlay(true)
	_play_transition(screen, LevelTransition.Kind.LEAVE, func() -> void:
		var old := game.episode
		game.load_next_level()
		if game.episode != old:
			last_episode[episode_group] = game.episode.index
			screen.show_episode(game.episode)
		_enter_level(screen))


func _play_transition(screen: EpisodeScreen, kind: LevelTransition.Kind, done: Callable) -> void:
	var picture := _snapshot.take(game.sim, game.actors(), get_viewport().get_screen_transform().get_scale().x)
	screen.play(kind, picture, game.sim.level, game.level_index, done)


func _on_episode_finished() -> void:
	achievements.finish_episode(campaign, game.episode, game.retries, game.gold)
	show_results(true)


func show_results(completed: bool) -> void:
	_close_all()
	(open("CampaignGameResults") as ResultsScreen).show_results(game.episode, completed, game.time_left,
			_after_results.bind(completed))


func _after_results(completed: bool) -> void:
	var next := campaign.next_episode(game.episode) if completed else null
	if next == null:
		end_game()
		return
	game.go_to_episode(next)


func end_game() -> void:
	_close_all()
	forget_game(game)
	game = null
	sounds.play_menu_music()
	_show_menu_scenery(true)
	open("MainMenu")


func _on_game_hint(id: int, at: Vector2) -> void:
	(open("PopupHintScreen") as HintPopupScreen).show_hint(id, _stage.to_local(at))


## Teclas durante a partida, quando nao ha tela por cima.
func _game_input(event: InputEvent) -> void:
	if game == null:
		return
	# no controle, B pula: so Start pausa
	var is_key := event is InputEventKey
	if (is_key and event.is_action_pressed("ui_cancel")) or _is_button(event, JOY_BUTTON_START):
		open("PauseDialog")
	elif event.is_action_pressed("camera_mode"):
		game.cycle_camera()
	elif event.is_action_pressed("game_retry"):
		_retry()
	elif event.is_action_pressed("game_replay"):
		game.watch_replay()
	elif _is_click(event) and event.device != InputEvent.DEVICE_ID_EMULATION:  # o toque vem de TouchControls
		_on_touch_tap(event.position)
	elif event.is_action_pressed("ui_accept") or (is_key and event.is_action_pressed("game_jump")):
		game.confirm()


func _update_touch(current: ScreenController) -> void:
	if _touch.mode == TouchControls.Mode.EDIT:
		return
	_touch.mode = TouchControls.Mode.OFF
	var on_screen := playing()
	if editing != null:
		editing.touch.visible = on_screen == null and current == null and KeyArt.device == KeyArt.Device.TOUCH
	if KeyArt.device == KeyArt.Device.TOUCH and on_screen != null and current == null:
		match on_screen.phase:
			Game.Phase.READY, Game.Phase.PLAYING:
				_touch.mode = TouchControls.Mode.PLAY
			Game.Phase.DEAD, Game.Phase.WON:
				_touch.mode = TouchControls.Mode.WAIT


func edit_touch_buttons() -> void:
	_touch.mode = TouchControls.Mode.EDIT


func _on_touch_button(button: String) -> void:
	match button:
		"Pause":
			if editing != null:
				editing.stop_test()
			else:
				open("PauseDialog")
		"Restart":
			_retry()
		"Camera":
			playing().cycle_camera()


func _on_touch_tap(pos: Vector2) -> void:
	match hint_key_at(pos):
		"X":
			_retry()
		"Y":
			game.watch_replay()
		_:
			playing().confirm()


## X: durante a fase, desiste dela; depois de vencer, pergunta antes de repetir (0x82129210).
func _retry() -> void:
	if playing().phase != Game.Phase.WON:
		playing().give_up()
	elif editing != null:
		playing().restart_level()
	else:
		ask(1057, game.restart_level)


## A barra aparece com qualquer tela, menos a dica do tutorial, e no fim da fase.
func _update_hint(current: ScreenController) -> void:
	var entry := {}
	if current != null:
		entry = {} if current is HintPopupScreen else current.hint()
	elif editing != null:
		entry = editing.hint()
	elif game != null:
		entry = game.hint()
	_hint.set_shown(not entry.is_empty())
	if not entry.is_empty():
		_hint.show(entry)


# --- Entrada dos menus ---

## Direcionais com repeticao, lidos por estado para funcionar igual com teclado e analogico.
func _navigate(current: ScreenController, delta: float) -> void:
	for i in NAV_ACTIONS.size():
		var held := false
		if Input.is_action_just_pressed(NAV_ACTIONS[i]):
			_repeat = REPEAT_DELAY
		elif Input.is_action_pressed(NAV_ACTIONS[i]):
			_repeat -= delta
			if _repeat > 0.0:
				return
			_repeat = REPEAT_INTERVAL
			held = true
		else:
			continue
		current.navigate(i as UIScreen.Nav, held)
		return


## Vale para o mouse e para o dedo, que o Godot tambem entrega como mouse. A escolha acontece ao
## soltar, no mesmo lugar; arrastar rola a tela.
func _pointer_input(current: ScreenController, event: InputEventMouse) -> void:
	var pos := _stage.get_global_transform().affine_inverse() * event.position
	if _is_click(event):
		_pressed_on = current
		_pressed_at = pos
		_swipe_from = pos
		_swiping = false
		_sliding = current.screen.grab_slider(pos)
		if not _sliding:
			current.hover(pos)
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT == 0:
			current.hover(pos)
		elif _pressed_on == current:
			_drag(current, pos)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var chosen := _pressed_on == current and not _swiping and not _sliding
		_pressed_on = null
		if chosen:
			_choose(current, pos)


func _drag(current: ScreenController, pos: Vector2) -> void:
	if _sliding:
		current.screen.drag_slider(pos)
		return
	_swiping = _swiping or pos.distance_to(_pressed_at) > TAP_SLACK
	var moved := pos - _swipe_from
	if absf(moved.y) >= SWIPE_STEP and absf(moved.y) >= absf(moved.x):
		_swipe_from = pos
		current.swipe(UIScreen.Nav.DOWN if moved.y < 0.0 else UIScreen.Nav.UP)
	elif absf(moved.x) >= SWIPE_STEP:
		_swipe_from = pos
		current.swipe(UIScreen.Nav.RIGHT if moved.x < 0.0 else UIScreen.Nav.LEFT)


func _choose(current: ScreenController, pos: Vector2) -> void:
	if current.click(pos) or current.screen.pointer(pos, true) or _hint == null:
		return
	match _hint.key_at(pos):  # a barra de ajuda tambem funciona como botoes
		"A":
			accept(current)
		"B":
			cancel(current)
		var key:
			current.key(key)


func _is_click(event: InputEvent) -> bool:
	return event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT


func _is_button(event: InputEvent, button: JoyButton) -> bool:
	return event is InputEventJoypadButton and event.pressed and event.button_index == button


# --- Montagem ---

func _close_all(except: ScreenController = null) -> void:
	for controller: ScreenController in stack.duplicate():
		if controller != except:
			close(controller)


func _show_menu_scenery(shown: bool) -> void:
	_background.visible = shown
	if shown:
		_backdrop.start()
	else:
		_backdrop.stop()


func _add_to_stage(screen: UIScreen) -> UIScreen:
	_stage.add_child(screen)
	screen.closed.connect(screen.queue_free)
	return screen


func _fit() -> void:
	_stage.position = ((get_viewport_rect().size - UIScreen.SIZE) * 0.5).floor()


func _start_from_args() -> void:
	var args := {}
	for arg in OS.get_cmdline_user_args():
		args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	var first: String = args.get("--screen", "PressButtonScreen")
	if args.has("--play"):
		var play: PackedStringArray = args["--play"].split(":")
		episode_group = play[0]
		open_main_menu()
		start_game(campaign.episodes(episode_group)[play[1].to_int()], play[2].to_int())
	elif first == "PressButtonScreen":
		open(first)
	else:
		open_main_menu()
		if first == "GenericDialog":
			ask(MainMenuScreen.EXIT_QUESTION, quit)
		elif first == "LevelEditor":
			open_editor()
		elif first != "MainMenu":
			open(first)
	if args.has("--focus") and top() != null:
		top().screen.set_focus(args["--focus"])
	if args.has("--screenshot"):
		await get_tree().create_timer(float(args.get("--wait", "1.5"))).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args["--screenshot"])
		quit()
