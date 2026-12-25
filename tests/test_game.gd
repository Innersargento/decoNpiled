extends SceneTree
## Percorre o fluxo de uma partida: comecar, morrer, repetir, vencer, terminar o episodio e salvar.
## Com --screenshot=<pasta> (fora do modo headless) grava imagens de momentos da partida.

const SAVE := "user://test_progress.cfg"

var failures := 0


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var folder := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			folder = arg.trim_prefix("--screenshot=")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	var data := GameData.new()
	data.open()
	var ctx := UIContext.new(data)
	var campaign := Campaign.new(data, SAVE)
	var episodes := campaign.episodes("episodes")
	_check(episodes.size() == 50 and episodes[7].name == "07", "50 episodios com nome")
	_check(campaign.is_unlocked(episodes[0]) and campaign.is_unlocked(episodes[45]), "primeiro da coluna aberto")
	_check(not campaign.is_unlocked(episodes[1]), "segundo fechado")
	_check(is_equal_approx(episodes[0].time, 90.0), "tempo do episodio")

	var game := Game.new(ctx, campaign, episodes[0])
	root.add_child(game)
	game.set_physics_process(false)  # aqui quem anda com a partida e o teste
	await process_frame
	_check(game.phase == Game.Phase.READY, "comeca parado")
	game.confirm()
	for i in 60:
		game.step(0, false)
	_check(absf(game.time_left - 89.0) < 0.001, "um segundo de relogio em 60 passos")
	_check(game.sim.ninja.state == Ninja.State.STAND, "ninja de pe no chao")
	var floor_y := game.sim.ninja.pos.y
	var top := floor_y
	for i in 90:
		game.step(0, i < 50)
		top = maxf(top, game.sim.ninja.pos.y)
	_check(top - floor_y > 3.0 and top - floor_y < 6.0, "altura do pulo: %.2f tiles" % (top - floor_y))
	for i in 70:
		game.step(1, i % 40 > 20)
	await _photo(folder, "correndo")

	var before := game.time_left
	game.sim.ninja.kill(Ninja.Death.EXPLOSION, game.sim.ninja.pos, 4.0, Vector2.ZERO, game.sim.ninja.pos)
	game.step(0, false)
	_check(game.phase == Game.Phase.DEAD, "morte")
	_check(game.hint()[0][1] == 10101 and game.hint()[3][0] == "A", "barra de ouch")
	_check(not game.confirm(), "so repete meio segundo depois da morte")
	for i in 31:
		game.step(0, false)
	_check(game.time_left >= before - 0.05, "relogio parado depois da morte")
	await _photo(folder, "morte")
	game.confirm()
	_check(game.phase == Game.Phase.READY and game.time_left == 90.0, "tentar de novo devolve o tempo")

	game.confirm()
	for i in 200:
		game.step([-1.0, 1.0 / 3.0, 1.0][(i / 25) % 3], i % 40 > 25)
	game.give_up()
	game.step(0, false)
	_check(game.phase == Game.Phase.DEAD, "desistir mata o ninja")
	for i in 31:
		game.step(0, false)
	_check_recording(game)
	game.confirm()

	for level in 5:
		_check(game.level_index == level, "fase %d" % level)
		game.confirm()
		for object in game.sim.objects:
			if object is SimItems.ExitDoor:
				game.sim.ninja.pos = object.switch_pos
				game.step(0, false)
				_check(object.open, "saida abre no interruptor")
				game.sim.ninja.pos = object.pos
				game.step(0, false)
				break
		_check(game.phase == Game.Phase.WON, "vitoria na fase %d" % level)
		_check(game.hint()[0][1] == "Victory! Episode 0, Level %d complete." % level, "barra de vitoria")
		if level == 4:
			break
		game.confirm()
		_check(game.phase == Game.Phase.LEAVING, "camera afasta antes da proxima fase")
		game.level_left.connect(game.load_next_level, CONNECT_ONE_SHOT)
		var wait := 0
		while game.phase == Game.Phase.LEAVING and wait < 180:
			game.step(0, false)
			wait += 1
		_check(wait < 60, "troca de fase em %d passos" % wait)
	_check(campaign.best_time(episodes[0]) > 80.0, "melhor tempo guardado")
	_check(Campaign.new(data, SAVE).is_unlocked(episodes[1]), "proximo episodio liberado e salvo")

	game.restart_level()
	_check(game.phase == Game.Phase.READY and game.level_index == 4, "repetir a ultima fase")
	_check(campaign.next_episode(episodes[0]) == episodes[1], "episodio seguinte")
	_check(campaign.next_episode(episodes[1]) == null, "seguinte fechado nao abre")
	_check(campaign.next_episode(episodes[49]) == null, "depois do ultimo nao ha outro")
	game.level_left.connect(game.load_next_level, CONNECT_ONE_SHOT)
	game.go_to_episode(episodes[1])
	for i in 180:
		if game.phase == Game.Phase.LEAVING:
			game.step(0, false)
	_check(game.episode == episodes[1] and game.level_index == 0 and game.time_left == 90.0, "segue no episodio 01")
	game.queue_free()
	game = Game.new(ctx, campaign, episodes[1])
	root.add_child(game)
	game.set_physics_process(false)
	game.confirm()
	game.time_left = 0.01
	game.step(0, false)
	game.step(0, false)
	_check(game.phase == Game.Phase.DEAD, "tempo esgotado mata")
	await _photo(folder, "tempo")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("partida: %d falhas" % failures)
	quit(1 if failures > 0 else 0)


## Rodar a gravacao tem de repetir a partida que acabou.
func _check_recording(game: Game) -> void:
	var player := Replay.Player.new(game.recording)
	while not player.finished():
		player.advance()
	var again := player.sim.ninja
	_check(again.pos == game.sim.ninja.pos and again.status == Ninja.Status.DEAD, "a gravacao repete a partida")


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FALHOU: " + what)
	else:
		print("ok: " + what)


func _photo(folder: String, photo_name: String) -> void:
	if folder.is_empty():
		return
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(photo_name + ".png"))
