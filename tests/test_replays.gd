extends SceneTree
## Repete as partidas gravadas no jogo original. Quem jogava parava de apertar botoes logo
## depois de morrer ou vencer: se o ninja daqui acaba muito antes, a simulacao se desviou.
## Com --todos mostra cada uma. Tambem confere e mede o fundo do menu.

const REACTION := 90  # passos entre o fim da partida e o ultimo botao
const KNOWN := 10  # as que parecem se desviar; ver docs/replays.md

var _failures := 0


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var data := GameData.new()
	data.open()
	var actors := SimView.new(data)
	root.add_child(actors)
	var strayed := PackedStringArray()
	var count := 0
	for path in data.list(".dat"):
		if not path.to_lower().contains("replays/"):
			continue
		count += 1
		var replay := Replay.parse(data.read(path))
		var player := Replay.Player.new(replay)
		actors.show_simulation(player.sim)
		var ended := replay.length
		while not player.finished():
			player.advance()
			actors.after_step()
			if ended == replay.length and player.sim.ninja.status != Ninja.Status.ALIVE:
				ended = player.step
		var last: int = replay._steps[-1]
		if last - ended > REACTION:
			strayed.append(path.get_file())
		if "--todos" in OS.get_cmdline_user_args():
			print("%s %s causa %d no passo %d, ultimo botao %d, fim %d" % [path.get_file(),
					Ninja.Status.keys()[player.sim.ninja.status], player.sim.ninja.death, ended, last, replay.length])
	_check(count == 87, "87 partidas gravadas")
	_check(strayed.size() <= KNOWN, "desvios novos")
	_check_backdrop(data)
	print("replays: %d, desviados %d %s, %d falhas" % [count, strayed.size(), strayed, _failures])
	quit(1 if _failures > 0 else 0)


func _check_backdrop(data: GameData) -> void:
	var sounds := SoundPlayer.new(data)
	root.add_child(sounds)
	var backdrop := MenuBackdrop.new(UIContext.new(data), sounds)
	root.add_child(backdrop)
	backdrop.set_process(false)
	backdrop.start()
	var mine := Replay.record(backdrop._shown[0].level)
	for i in MenuBackdrop.MIN_RECORDING:
		mine.add_step(0.0, false)
	backdrop.pin(mine)
	var changes := 0
	var before := backdrop._shown.duplicate()
	var worst := 0
	var total := 0
	for i in 1830:
		var started := Time.get_ticks_usec()
		backdrop._process(1.0 / 60.0)
		worst = maxi(worst, Time.get_ticks_usec() - started)
		total += Time.get_ticks_usec() - started
		for k in 3:
			changes += 1 if backdrop._shown[k] != before[k] else 0
		before = backdrop._shown.duplicate()
	_check(changes == 3, "cada caixa troca uma vez por volta: %d" % changes)
	_check(backdrop._shown.count(mine) == 1, "a partida do jogador aparece numa caixa so")
	print("fundo do menu: %.2f ms por quadro, pior %.1f ms" % [total / 1830000.0, worst / 1000.0])


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		print("FALHOU: ", what)
