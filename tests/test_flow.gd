extends SceneTree
## Aperta teclas de verdade: menu, tutorial, partida, dica, pausa e volta aos episodios.
## Precisa de janela (xvfb-run serve); com --headless as teclas nao chegam as acoes.
## Com --part=menus ou --part=fases roda so uma metade; as duas podem correr ao mesmo tempo.

var app: App
var failures := 0


func _init() -> void:
	_run()


func _run() -> void:
	TouchLayout.path = "user://test_touch.cfg"
	Achievements.path = "user://test_flow_achievements_%d.cfg" % OS.get_process_id()
	app = load("res://app/app.tscn").instantiate()
	root.add_child(app)
	await _wait(1.0)
	await _press(KEY_ENTER, 1.2)
	_check("MainMenu")
	_expect(app.sounds.music == "MainMenu", "musica do menu")
	var part := _argument("--part=")
	if part.is_empty() or part == "editor":
		await _editor()
	if part.is_empty() or part == "fases":
		await _end_of_level()
	if part.is_empty() or part == "menus":
		await _menus()
	if part.is_empty() or part == "toque":
		await _touch_flow()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Achievements.path))
	print("fluxo: %d falhas" % failures)
	quit(1 if failures > 0 else 0)


func _touch(finger: int, pos: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = root.get_final_transform() * pos
	event.pressed = down
	Input.parse_input_event(event)
	if finger == 0:  # no celular o Godot repete o primeiro dedo como mouse
		var mouse := InputEventMouseButton.new()
		mouse.device = InputEvent.DEVICE_ID_EMULATION
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		mouse.position = event.position
		Input.parse_input_event(mouse)


func _tap(pos: Vector2, pause: float) -> void:
	_touch(0, pos, true)
	await _wait(0.06)
	_touch(0, pos, false)
	await _wait(pause)


func _swipe(from: Vector2, to: Vector2) -> void:
	_touch(0, from, true)
	for i in 10:
		var event := InputEventMouseMotion.new()
		event.device = InputEvent.DEVICE_ID_EMULATION
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
		event.position = root.get_final_transform() * from.lerp(to, (i + 1) / 10.0)
		Input.parse_input_event(event)
		await process_frame
	_touch(0, to, false)
	await _wait(0.3)


func _center(element: String) -> Vector2:
	return (app.top().screen._hit[element] as Rect2).get_center()


## So com o dedo: menus, partida com dois dedos, pausa, morte e editor dos botoes.
func _touch_flow() -> void:
	await _tap(_center("SPBtn"), 1.0)
	_check("SelectCategoryScreen")
	_expect(KeyArt.device == KeyArt.Device.TOUCH, "desenhos de toque")
	var hint: HintBar = app._hint
	await _tap(hint.screen.element("Panel1").rect.position + hint.screen.element("BottomRightArt").rect.get_center(), 1.0)
	_check("MainMenu")
	await _tap(_center("SPBtn"), 1.0)
	await _press(KEY_ENTER, 1.2)
	_check("SelectChapterScreen")
	var episodes := app.top() as EpisodeScreen
	var row := episodes._list.selected
	await _swipe(Vector2(640, 500), Vector2(640, 400))
	_expect(app.top() == episodes and episodes._list.selected == row + 1, "arrastar troca de episodio")
	await _swipe(Vector2(640, 400), Vector2(640, 500))
	await _photo("toque_episodios")
	await _tap(episodes._list.level_rect(0, Vector2(2, 1), episodes.screen.element("ChaptersList").rect).get_center(), 2.4)
	_expect(app.game != null and app.stack.is_empty(), "fase aberta com o dedo")
	var game := app.game
	var touch := app._touch
	_expect(touch.mode == TouchControls.Mode.PLAY, "botoes na tela")
	await _photo("toque_comeco")
	await _tap(touch.button_rect("Right").get_center(), 0.1)
	_expect(game.phase == Game.Phase.READY, "direcional nao comeca a fase")
	await _tap(Vector2(640, 360), 0.2)
	_expect(game.phase == Game.Phase.PLAYING, "toque comeca a fase")
	var from := game.sim.ninja.pos
	_touch(0, touch.button_rect("Right").get_center(), true)
	await _wait(0.4)
	_touch(1, touch.button_rect("Jump").get_center(), true)
	await _wait(0.15)
	_expect(game.sim.ninja.pos.x > from.x + 0.3, "dedo na direita anda")
	_expect(game.sim.ninja.pos.y > from.y + 0.2, "segundo dedo pula")
	await _photo("toque_partida")
	_touch(1, touch.button_rect("Jump").get_center(), false)
	_touch(0, touch.button_rect("Right").get_center(), false)
	await _wait(0.1)
	_expect(not Input.is_action_pressed("game_right") and not Input.is_action_pressed("game_jump"), "soltou")
	if app.stack.is_empty():
		await _tap(touch.button_rect("Pause").get_center(), 0.8)
	_check("PauseDialog")
	_expect(touch.mode == TouchControls.Mode.OFF, "sem botoes na pausa")
	await _tap(_center("ResumeBtn"), 0.8)
	_expect(app.stack.is_empty(), "continuar com o dedo")
	await _tap(touch.button_rect("Restart").get_center(), 1.0)
	_expect(game.phase == Game.Phase.DEAD and touch.mode == TouchControls.Mode.WAIT, "desistir com o dedo")
	await _photo("toque_morte")
	await _tap(Vector2(640, 300), 0.4)
	_expect(game.phase == Game.Phase.READY, "um toque so repete a fase")
	var controls := app.open("Controls") as ControlsScreen
	await _wait(1.0)
	await _photo("toque_controles")
	controls.key("EDIT")
	await _wait(0.2)
	var before := touch.button_rect("Jump")
	_touch(0, before.get_center(), true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = root.get_final_transform() * (before.get_center() - Vector2(90, 40))
	Input.parse_input_event(drag)
	await _wait(0.1)
	_touch(0, drag.position, false)
	await _tap(touch._tool_rect("Plus").get_center(), 0.1)
	var after := touch.button_rect("Jump")
	_expect(after.get_center().distance_to(before.get_center() - Vector2(90, 40)) < 1.0 and after.size.x > before.size.x,
			"botao mudou de lugar e de tamanho")
	await _photo("toque_editor")
	await _tap(touch._tool_rect("Restart").get_center(), 0.1)
	_expect(touch.button_rect("Jump").is_equal_approx(before), "RESET volta ao padrao")
	await _tap(touch._tool_rect("Ok").get_center(), 0.3)
	_check("Controls")
	controls.cancel()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TouchLayout.path))


## Partidas gravadas, desenhos e botoes do How To Play, da dica e do Settings.
func _help() -> void:
	var help := app.open("HowToPlay") as HowToPlayScreen
	await _wait(1.0)
	_expect(help.screen.grid_selected == 0 and help.screen.cells.size() == 10, "ajuda abre no primeiro assunto")
	for tab in 3:
		for i in 10:
			help._show_entry(i)
			await process_frame
			_expect(help.screen.texts["InfoTxt"] != "", "texto do assunto %d/%d" % [tab, i])
		await _photo("ajuda%d" % tab)
		help.key("RT")
	_expect(help._tab == 0, "RT da a volta nas abas")
	help._show_entry(2)
	var pressed := {}
	var parts := {}
	for i in 1500:
		help.process(Ninja.DT * 3.0)
		pressed[help.screen.textures["MoveArt"]] = true
		pressed[help.screen.textures["JumpArt"]] = true
		parts[help._part] = true
	_expect(pressed.has(KeyArt.DIR + "ArrowsRight.png") and pressed.has(KeyArt.DIR + "Arrows.png"),
			"setas acompanham a gravacao")
	await _pad(JOY_BUTTON_RIGHT_STICK, 0.2)
	help.process(0.0)
	_expect(KeyArt.device == KeyArt.Device.PAD and str(help.screen.textures["MoveArt"]).begins_with("Textures/UI/LStick"),
			"com o controle voltam os botoes originais")
	var by_pad := app.ctx.loc.large_font.measure(help.screen.texts["InfoTxt"])
	await _press(KEY_F9, 0.2)
	help.process(0.0)
	_expect(KeyArt.device == KeyArt.Device.KEYBOARD and str(help.screen.textures["MoveArt"]).begins_with(KeyArt.DIR), "com o teclado, as teclas")
	_expect(app.ctx.loc.large_font.measure(help.screen.texts["InfoTxt"]).x >= by_pad.x, "tecla no meio do texto")
	print("ajuda: partes %s, botoes %s" % [parts.keys(), pressed.keys()])
	help.cancel()
	await _wait(1.0)
	_check("MainMenu")
	var controls := app.open("Controls") as ControlsScreen
	await _wait(1.0)
	_expect(controls._keys.visible and controls.screen.hidden_elements.has("StaticArt1"), "lista de teclas")
	await _photo("teclas")
	await _pad(JOY_BUTTON_RIGHT_STICK, 0.2)
	_expect(not controls._keys.visible and controls.screen.hidden_elements.is_empty(), "figura do controle")
	controls.cancel()
	await _wait(0.8)
	var settings := app.open("Settings") as SettingsScreen
	await _wait(0.8)
	var ninja := settings.screen.inserts["NinjaArt"] as CharacterArt
	var before := ninja.colors
	settings.screen.set_focus("NinjaSelect")
	settings.navigate(UIScreen.Nav.RIGHT, false)
	_expect(ninja.colors != before or settings.screen.disabled.has("NinjaSelect"), "traje muda o ninja")
	await _photo("ajustes")
	settings.navigate(UIScreen.Nav.LEFT, false)
	await _performance(settings)
	await _renderer(settings)
	await _wait(0.8)
	_check("MainMenu")
	for id in 15:
		var hint := app.open("PopupHintScreen") as HintPopupScreen
		hint.show_hint(id, Vector2(700, 400))
		await process_frame
		_expect(hint._replay.view.player != null, "partida da dica %d" % id)
		hint.close()
		await _wait(0.5)
	_check("MainMenu")


## Liga o overlay, escolhe as linhas, desfaz ao cancelar e guarda ao confirmar.
func _performance(settings: SettingsScreen) -> void:
	var saved := app.settings.values.duplicate()
	app.settings.values.merge({"PerfOverlay": 0, "PerfFps": 1, "PerfFrame": 1}, true)
	settings.screen.values = app.settings.values.duplicate()
	app.apply_settings()
	settings.screen.set_focus("SelectionBoxGore")
	settings.navigate(UIScreen.Nav.DOWN, false)
	_expect(settings.screen.focus_name() == Settings.RENDERER, "renderizador abaixo do sangue")
	settings.navigate(UIScreen.Nav.DOWN, false)
	_expect(settings.screen.focus_name() == SettingsScreen.PERFORMANCE, "botao Performance abaixo do renderizador")
	await _photo("ajustes_desempenho")
	settings.accept()
	await _wait(0.8)
	var screen := app.top() as PerformanceScreen
	_expect(screen != null and not app.performance.visible, "tela de desempenho, com o overlay desligado")
	screen.navigate(UIScreen.Nav.DOWN, false)
	_expect(screen.screen.focus_name() == "OkBtn", "desligado, as linhas nao se escolhem")
	screen.navigate(UIScreen.Nav.UP, false)
	screen.screen.set_focus("PerfOverlay")
	screen.navigate(UIScreen.Nav.RIGHT, false)
	await _wait(1.2)
	var overlay := app.performance
	_expect(overlay.visible and overlay.lines.any(_starts_with("FPS")), "a previa mostra as medidas")
	screen.navigate(UIScreen.Nav.DOWN, false)
	screen.navigate(UIScreen.Nav.RIGHT, false)
	await _wait(0.8)
	_expect(not overlay.lines.any(_starts_with("FPS")) and overlay.lines.any(_starts_with("Frame")), "linha desligada some")
	await _photo("desempenho")
	screen.cancel()
	await _wait(0.6)
	_check("GenericDialog")
	app.top().screen.set_focus("YesBtn")
	await _press(KEY_ENTER, 0.8)
	_expect(app.top() == settings and not overlay.visible and not overlay.stats.running(), "sair sem salvar desfaz")
	settings.accept()
	await _wait(0.8)
	screen = app.top() as PerformanceScreen
	screen.screen.set_focus("PerfOverlay")
	screen.navigate(UIScreen.Nav.RIGHT, false)
	screen.screen.set_focus("OkBtn")
	screen.accept()
	await _wait(0.8)
	_expect(Settings.new().values["PerfOverlay"] == 1 and overlay.visible, "a escolha fica salva")
	_expect(app.top() == settings and settings.screen.values == app.settings.values, "Settings conhece a escolha")
	app.settings.save(saved)
	app.apply_settings()
	settings.screen.values = saved.duplicate()


## Trocar o renderizador grava o arquivo que o Godot le ao abrir e pergunta se reinicia.
func _renderer(settings: SettingsScreen) -> void:
	var saved := app.settings.values.duplicate()
	var other := Renderer.VULKAN if Renderer.running() == Renderer.OPENGL else Renderer.OPENGL
	app.settings.values[Settings.RENDERER] = Renderer.running()
	settings.screen.values[Settings.RENDERER] = other
	settings.screen.set_focus("OkBtn")
	settings.accept()
	await _wait(0.8)
	_expect(app.top() is DialogScreen, "pergunta se reinicia")
	await _photo("renderizador")
	var file := ConfigFile.new()
	file.load(Renderer.PATH)
	_expect(file.get_value("rendering", "renderer/rendering_method", "") == Renderer.METHODS[other], "escolha gravada para o Godot")
	app.top().cancel()
	app.settings.save(saved)
	Renderer.save(saved[Settings.RENDERER])


func _starts_with(prefix: String) -> Callable:
	return func(line: Array) -> bool: return line[0].begins_with(prefix)


func _menus() -> void:
	await _help()
	app.top().screen.set_focus("AchievementsBtn")
	await _photo("menu")
	await _press(KEY_ENTER, 1.0)
	_expect(app.top() is AchievementsScreen, "lista de conquistas")
	await _photo("conquistas")
	await _press(KEY_ESCAPE, 1.0)
	_check("MainMenu")
	app.top().screen.set_focus("SPBtn")
	await _pad(JOY_BUTTON_A, 1.0)
	_check("SelectCategoryScreen")
	await _pad(JOY_BUTTON_B, 1.0)
	_check("MainMenu")
	await _pad(JOY_BUTTON_A, 1.0)
	_check("SelectCategoryScreen")
	await _photo("categorias")
	await _press(KEY_UP, 0.2)
	await _press(KEY_ENTER, 1.2)
	_check("SelectChapterScreen")
	await _photo("tutorial")
	await _press(KEY_ENTER, 0.2)
	_expect(app.game != null and app.stack.size() == 1, "a fase cresce da miniatura")
	await _press(KEY_ESCAPE, 0.1)
	_check("SelectChapterScreen")
	await _wait(0.55)
	await _photo("entrando")
	await _wait(1.4)
	_expect(app.game != null and app.stack.is_empty(), "partida aberta sem telas por cima")
	_expect(app._hint.screen.state == UIScreen.State.CLOSED, "sem barra de ajuda ao jogar")
	await _photo("comeco")
	var game: Game = app.game
	_expect(app.sounds.music == "InGame1", "musica da partida")
	await _press(KEY_SPACE, 0.5)
	_expect(game.phase == Game.Phase.PLAYING, "comecou")
	var x := game.sim.ninja.pos.x
	_key(KEY_RIGHT, true)
	await _wait(0.6)
	_key(KEY_RIGHT, false)
	print("ninja andou %.2f tiles; telas: %s" % [game.sim.ninja.pos.x - x, app.stack])
	_expect(game.sim.ninja.pos.x > x + 0.3, "seta direita move o ninja")
	if not app.stack.is_empty():
		_check("PopupHintScreen")
		await _wait(0.6)
		await _photo("dica")
		await _press(KEY_ENTER, 0.5)
		_expect(app.stack.is_empty(), "dica fechada")
	await _press(KEY_ESCAPE, 0.8)
	_check("PauseDialog")
	await _photo("pausa")
	app.top().screen.set_focus("AchievementsBtn")
	await _press(KEY_ENTER, 1.0)
	_check("Leaderboards")
	await _press(KEY_ESCAPE, 0.8)
	_check("PauseDialog")
	app.top().screen.set_focus("ResumeBtn")
	var time := game.time_left
	await _wait(0.4)
	_expect(game.time_left == time, "pausa para o relogio")
	await _press(KEY_ENTER, 0.6)
	_expect(app.stack.is_empty() and game.time_left < time, "retomou")
	await _press(KEY_ESCAPE, 0.8)
	await _press(KEY_UP, 0.2)
	await _press(KEY_ENTER, 0.8)
	_check("GenericDialog")
	await _press(KEY_UP, 0.2)
	await _press(KEY_LEFT, 0.2)
	print("foco no dialogo: ", app.top().screen.focus_name())
	await _photo("sair")
	app.top().screen.set_focus("YesBtn")
	await _press(KEY_ENTER, 1.2)
	_check("CampaignGameResults")
	_expect(app.game != null and app.game.paused, "resultados sobre a partida parada")
	await _photo("incompleto")
	await _press(KEY_ENTER, 1.2)
	_check("MainMenu")
	_expect(app.game == null, "partida encerrada")
	_expect(app.sounds.music == "MainMenu" and app._game_sounds._loops.is_empty(), "volta a musica do menu")
	_expect(app._backdrop.visible, "partidas gravadas atras do menu")


## Morte pelo R, repeticao, vitoria, repeticao confirmada, fim do episodio e o episodio seguinte.
func _end_of_level() -> void:
	var saved := app.campaign
	app.campaign = Campaign.new(app.ctx.data, "user://test_flow.cfg")
	var episodes := app.campaign.episodes("episodes")
	app.start_game(episodes[0], 3)
	await _wait(0.6)
	await _press(KEY_SPACE, 0.4)
	await _press(KEY_R, 1.0)
	_expect(app.game.phase == Game.Phase.DEAD, "R desiste da fase")
	_expect(app._hint.screen.state == UIScreen.State.OPEN, "barra sobe na morte")
	await _photo("ouch")
	await _replay()
	await _press(KEY_ENTER, 0.6)
	_expect(app.game.phase == Game.Phase.READY, "repetiu")
	await _press(KEY_SPACE, 0.3)
	await _win()
	await _photo("victory")
	await _press(KEY_R, 0.6)
	_check("GenericDialog")
	app.top().screen.set_focus("YesBtn")
	await _press(KEY_ENTER, 0.6)
	_expect(app.game.phase == Game.Phase.READY and app.game.level_index == 3, "repetiu depois de vencer")
	await _press(KEY_SPACE, 0.3)
	await _win()
	await _press(KEY_ENTER, 0.5)
	for i in 20:
		if app.top() == null:
			await _wait(0.1)
	_check("SelectChapterScreen")
	await _wait(0.85)
	await _photo("encolhendo")
	await _until_ready()
	_expect(app.game.level_index == 4, "fase seguinte")
	await _press(KEY_SPACE, 0.3)
	await _win()
	await _press(KEY_ENTER, 1.0)
	_check("CampaignGameResults")
	_expect(not app.achievements.has(Achievements.PERFECTIONIST), "desistiu uma vez: sem Perfectionist")
	_expect(app._toast.current() == null, "sem aviso")
	await _photo("completo")
	await _press(KEY_ENTER, 1.0)
	await _until_ready()
	await _photo("episodio01")
	_expect(app.game.episode == episodes[1] and app.game.level_index == 0, "segue para o episodio 01")
	_expect(app.game.phase == Game.Phase.READY and app.stack.is_empty(), "episodio 01 pronto")
	_expect(app.game.retries == 0 and app.game.gold == 0, "contagem recomeca no episodio seguinte")
	app.achievements.finish_episode(app.campaign, episodes[0], 0, 0)
	await _wait(0.8)
	_expect(app._toast.visible and app._toast.current().id == Achievements.PERFECTIONIST, "aviso da conquista")
	_expect(app._toast.position.y == AchievementToast.TOP, "no alto da tela")
	await _photo("conquista")
	await _wait(4.2)
	_expect(not app._toast.visible and app._toast.current() == null, "o aviso some sozinho")
	app.end_game()
	await _wait(0.6)
	app.campaign = saved
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_flow.cfg"))


## Y no fim da fase: a camera afasta e a tentativa corre de novo na propria fase.
func _replay() -> void:
	var game := app.game
	var last := game.sim.ninja.pos
	var length := game.recording.length
	await _press(KEY_Y, 0.2)
	_expect(game.watch == Game.Watch.LEAVING, "Y pede a repeticao")
	for i in 40:
		if game.is_recorded():
			break
		await _wait(0.1)
	_expect(game.watch == Game.Watch.PLAYING and game.sim.ninja.status == Ninja.Status.ALIVE, "repeticao comecou")
	await _photo("replay")
	for i in 100:
		if game.watch == Game.Watch.ENDED:
			break
		await _wait(0.1)
	_expect(game.watch == Game.Watch.ENDED and game.sim.ninja.status != Ninja.Status.ALIVE, "repeticao termina na morte")
	print("repeticao: %.1f s, distancia do fim %.4f" % [length * Ninja.DT, last.distance_to(game.sim.ninja.pos)])
	_expect(game.phase == Game.Phase.DEAD, "ainda da para tentar de novo")


## Mouse nas coordenadas da fase.
func _mouse_at(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var pos := root.get_final_transform() * app.editing.editor.view.to_screen(at)
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	Input.parse_input_event(motion)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = down
		event.position = pos
		Input.parse_input_event(event)
		await process_frame
	await process_frame


func _type(text: String) -> void:
	for letter in text:
		var event := InputEventKey.new()
		event.unicode = letter.unicode_at(0)
		event.pressed = true
		Input.parse_input_event(event)
		await process_frame


## Cria uma fase com mouse e teclado, testa, salva num episodio, joga, abre de novo e apaga.
func _editor() -> void:
	UserLevels.root = "user://test_flow_levels"
	var saved := app.campaign
	app.campaign = Campaign.new(app.ctx.data, "user://test_flow_editor.cfg")
	await _photo("menu_principal")
	app.top().screen.set_focus("UserContentBtn")
	await _press(KEY_ENTER, 1.2)
	_check("LevelEditorMenu")
	_expect(app.top().screen.focus_name() == "ButtonNewLevel", "sem fase, comeca em NEW LEVEL")
	await _photo("editor_menu")
	await _press(KEY_ENTER, 1.0)
	_check("LevelEditorMenuLevelSettings")
	app.top().screen.set_focus("TextBoxName")
	await _press(KEY_ENTER, 1.0)
	_check("GenericDialog")
	for i in 12:
		await _press(KEY_BACKSPACE, 0.0)
	await _type("Minha Fase")
	await _photo("editor_nome")
	await _press(KEY_ENTER, 1.0)
	_check("LevelEditorMenuLevelSettings")
	_expect(app.top().screen.values["TextBoxName"] == "Minha Fase", "nome digitado")
	await _photo("editor_ajustes")
	app.top().screen.set_focus("ButtonOk")
	await _press(KEY_ENTER, 1.0)
	_expect(app.stack.is_empty() and app.editing.editor.level != null, "fase nova aberta")
	var editor := app.editing.editor
	# chao com encher, do canto ate o outro lado
	await _press(KEY_TAB, 0.8)
	_check("LevelEditorSelectObject")
	await _photo("editor_objetos")
	app.top().screen.grid_selected = 1
	await _press(KEY_ENTER, 0.8)
	await _mouse_at(Vector2(1.5, 1.5))
	await _mouse_at(Vector2(31.5, 3.5))
	_expect(editor.level.tiles.count(1) == 31 * 3, "chao cheio (%d)" % editor.level.tiles.count(1))
	editor.select_tool(4)
	await _mouse_at(Vector2(4.5, 4.5))
	editor.select_tool(6)
	for i in 5:
		await _mouse_at(Vector2(8 + i, 4.5))
	_expect(editor.level.objects.size() == 6, "ninja e ouro (%d)" % editor.level.objects.size())
	await _press(KEY_Z, 0.1)
	_expect(editor.level.objects.size() == 5, "Z desfaz")
	await _press(KEY_X, 0.1)
	await _mouse_at(Vector2(12, 4.5), MOUSE_BUTTON_RIGHT)
	_expect(editor.level.objects.size() == 5, "botao direito tira")
	await _press(KEY_ESCAPE, 1.0)
	app.top().screen.set_focus("ButtonSaveLevel")
	await _press(KEY_ENTER, 1.0)
	_check("GenericDialog")
	await _photo("editor_sem_saida")
	await _press(KEY_ENTER, 0.8)
	await _press(KEY_ESCAPE, 0.8)
	editor.select_tool(5)
	await _mouse_at(Vector2(28.5, 4.5))
	await _mouse_at(Vector2(20.5, 4.5))
	_expect(editor.level.objects.size() == 6, "saida com interruptor")
	for entry: Array in [[24, 10.5], [29, 13.5], [30, 16.5], [36, 19.5], [31, 22.5]]:
		editor.select_tool(entry[0])
		await _mouse_at(Vector2(entry[1], 9.5))
		if editor.tool is EditorTools.SwitchTool and editor.tool.snap == EditorTools.Snap.HALF:
			await _mouse_at(Vector2(entry[1] + 2, 9.5))
	editor.select_tool(35)
	await _press(KEY_F, 0.8)
	_check("LevelEditorObjectOptions")
	await _photo("editor_opcoes")
	await _press(KEY_RIGHT, 0.2)
	await _press(KEY_ENTER, 0.8)
	_expect(editor.tool.option == 3, "opcao escolhida (%d)" % editor.tool.option)
	editor.select_tool(27)
	editor.aim(root.get_final_transform() * Vector2(500, 300))
	await _wait(0.3)
	await _photo("editor")
	# teste
	var objects := editor.level.objects.size()
	await _press(KEY_T, 0.4)
	_expect(app.editing.test != null, "T testa")
	_key(KEY_RIGHT, true)
	await _wait(1.0)
	_key(KEY_RIGHT, false)
	_expect(app.editing.test.sim.gold_taken > 0 or app.editing.test.time_left > 90.0, "ouro no teste")
	await _photo("editor_teste")
	await _press(KEY_R, 1.0)
	_expect(app.editing.test.phase == Game.Phase.DEAD, "R no teste")
	await _press(KEY_ENTER, 0.3)
	_expect(app.editing.test.phase == Game.Phase.PLAYING, "Enter repete o teste")
	await _press(KEY_ESCAPE, 0.4)
	_expect(app.editing.test == null and app.stack.is_empty() and editor.level.objects.size() == objects, "volta do teste")
	# salvar
	await _press(KEY_ESCAPE, 1.0)
	app.top().screen.set_focus("ButtonSaveLevel")
	await _press(KEY_ENTER, 1.2)
	_check("SelectChapterScreen")
	await _photo("editor_salvar")
	await _press(KEY_RIGHT, 0.2)
	await _press(KEY_ENTER, 1.0)
	_check("GenericDialog")
	_expect(app.top().screen.values["TextBox"] == "Episode 1", "nome sugerido")
	for i in 9:
		await _press(KEY_BACKSPACE, 0.0)
	await _type("Meu Ep")
	await _press(KEY_ENTER, 1.0)
	_expect(UserLevels.list().size() == 1 and not editor.dirty, "salvou")
	await _photo("editor_salvo")
	await _press(KEY_ENTER, 0.8)
	_expect(app.stack.is_empty(), "de volta a edicao")
	# abrir
	await _press(KEY_ESCAPE, 1.0)
	app.top().screen.set_focus("ButtonLoadLevel")
	await _press(KEY_ENTER, 1.6)
	_check("SelectChapterScreen")
	await _photo("editor_abrir")
	await _press(KEY_ENTER, 1.0)
	_expect(editor.level.name == "Minha Fase" and editor.level.objects.size() == objects, "abriu a fase salva")
	await _press(KEY_ENTER, 0.8)
	# toque
	await _tap(Vector2(640, 300), 0.2)
	await _wait(0.3)
	_expect(app.editing.touch.visible, "botoes do editor no toque")
	KeyArt.typing = true
	_key(KEY_ENTER, true)
	await _wait(0.05)
	KeyArt.typing = false
	_key(KEY_ENTER, false)
	await _wait(0.1)
	_expect(KeyArt.device == KeyArt.Device.TOUCH, "o teclado do celular nao troca os desenhos")
	editor.select_tool(6)
	var count := editor.level.objects.size()
	await _tap(Vector2(700, 250), 0.2)
	_expect(editor.level.objects.size() == count + 1, "toque coloca")
	await _photo("editor_toque")
	await _tap(app.editing.touch.button_rect("Undo").get_center(), 0.2)
	_expect(editor.level.objects.size() == count, "botao desfaz")
	var zoom := editor.view.camera.zoom
	_touch(0, Vector2(600, 300), true)
	_touch(1, Vector2(700, 300), true)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = root.get_final_transform() * Vector2(900, 300)
	Input.parse_input_event(drag)
	await _wait(0.1)
	_touch(1, Vector2(900, 300), false)
	_touch(0, Vector2(600, 300), false)
	await _wait(0.1)
	_expect(editor.view.camera.zoom > zoom * 1.5 and editor.level.objects.size() == count, "dois dedos aproximam sem colocar")
	# controle: aperto rapido deixa a grade aberta, segurar e soltar escolhe
	await _pad(JOY_BUTTON_RIGHT_STICK, 0.1)
	await _trigger(0.1)
	await _wait(0.6)
	_check("LevelEditorSelectObject")
	await _pad(JOY_BUTTON_B, 0.6)
	await _trigger(0.8)
	await _wait(0.6)
	_expect(app.stack.is_empty(), "soltar o gatilho escolhe")
	var from := editor.cursor
	await _pad(JOY_BUTTON_DPAD_RIGHT, 0.1)
	_expect(is_equal_approx(editor.cursor.x, EditorTools.snap_to(from, editor.tool.snap).x + 0.5), "direcional anda um encaixe")
	await _pad(JOY_BUTTON_A, 0.1)
	_expect(editor.level.objects.size() == count + 1, "A coloca")
	await _pad(JOY_BUTTON_X, 0.1)
	_expect(editor.level.objects.size() == count, "X desfaz")
	await _pad(JOY_BUTTON_Y, 0.4)
	_expect(app.editing.test != null, "Y testa")
	await _pad(JOY_BUTTON_Y, 0.4)
	_expect(app.editing.test == null, "Y volta")
	await _photo("editor_controle")
	# sair e jogar
	await _press(KEY_ESCAPE, 1.0)
	app.top().screen.set_focus("ButtonExitToMainMenu")
	await _press(KEY_ENTER, 1.0)
	_check("GenericDialog")
	app.top().screen.set_focus("YesBtn")
	await _press(KEY_ENTER, 1.4)
	_check("MainMenu")
	_expect(app.editing == null, "editor fechado")
	app.episode_group = Campaign.USER
	app.open("SelectChapterScreen")
	await _wait(1.6)
	await _photo("episodios_do_jogador")
	await _press(KEY_ENTER, 2.5)
	_expect(app.game != null and app.game.level_index == 1 and app.stack.is_empty(), "joga o episodio do jogador")
	await _press(KEY_SPACE, 0.3)
	await _win()
	await _press(KEY_ENTER, 1.2)
	_check("CampaignGameResults")
	await _photo("resultado")
	await _press(KEY_ENTER, 1.4)
	_check("MainMenu")
	# trocar o nome e apagar
	app.open("SelectChapterScreen")
	await _wait(1.0)
	await _press(KEY_Y, 1.0)
	_check("SelectChapterOptions")
	await _photo("episodio_opcoes")
	await _press(KEY_ENTER, 0.8)
	await _type("2")
	await _press(KEY_ENTER, 1.0)
	_expect(UserLevels.read_name(UserLevels.path_of(UserLevels.list()[0])) == "Meu Ep2", "nome trocado")
	await _press(KEY_Y, 1.0)
	app.top().screen.set_focus("ButtonDeleteChapter")
	await _press(KEY_ENTER, 0.8)
	app.top().screen.set_focus("YesBtn")
	await _press(KEY_ENTER, 1.0)
	_expect(UserLevels.list().is_empty(), "episodio apagado")
	await _photo("sem_episodios")
	await _press(KEY_ESCAPE, 1.0)
	_check("MainMenu")
	await _press(KEY_ESCAPE, 1.0)
	_check("GenericDialog")
	await _photo("sair_do_jogo")
	await _press(KEY_ESCAPE, 1.0)
	app.campaign = saved
	app.episode_group = "episodes"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_flow_editor.cfg"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(UserLevels.root))


## Espera a transicao entre fases terminar.
func _until_ready() -> void:
	for i in 60:
		if app.game.phase == Game.Phase.READY and app.stack.is_empty():
			break
		await _wait(0.1)
	await _wait(0.5)


## Poe o ninja no interruptor e na porta.
func _win() -> void:
	for object in app.game.sim.objects:
		if object is SimItems.ExitDoor:
			app.game.sim.ninja.pos = object.switch_pos
			await _wait(0.1)
			app.game.sim.ninja.pos = object.pos
			await _wait(0.8)
			break
	_expect(app.game.phase == Game.Phase.WON, "vitoria")


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _press(code: Key, pause: float) -> void:
	_key(code, true)
	await _wait(0.06)
	_key(code, false)
	await _wait(pause)


func _pad(button: JoyButton, pause: float) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		event.device = 1  # nao so o primeiro controle
		Input.parse_input_event(event)
		await _wait(0.06)
	await _wait(pause)


func _trigger(held: float) -> void:
	for value: float in [1.0, 0.0]:
		var event := InputEventJoypadMotion.new()
		event.axis = JOY_AXIS_TRIGGER_LEFT
		event.axis_value = value
		event.device = 1
		Input.parse_input_event(event)
		await _wait(held if value > 0.0 else 0.1)


func _check(screen: String) -> void:
	_expect(app.top() != null and app.top().screen.layout.name == screen, "tela " + screen)


func _expect(ok: bool, what: String) -> void:
	print(("ok: " if ok else "FALHOU: ") + what)
	failures += 0 if ok else 1


func _photo(photo_name: String) -> void:
	var folder := _argument("--photos=")
	if not folder.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder.path_join(photo_name + ".png"))


func _argument(prefix: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return ""
