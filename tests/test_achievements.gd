extends SceneTree
## Regras das conquistas e o que as alimenta na partida: derrotas, mortes e ouro.

const SAVE := "user://test_achievements_progress.cfg"

var failures := 0
var got: Array[int] = []


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	Achievements.path = "user://test_achievements.cfg"
	_clean()
	var data := GameData.new()
	data.open()
	var campaign := Campaign.new(data, SAVE)
	var episodes := campaign.episodes("episodes")
	_counts(campaign, episodes)
	_unlocks(data, campaign, episodes)
	_match(UIContext.new(data), campaign, episodes)
	_clean()
	print("conquistas: %d falhas" % failures)
	quit(1 if failures > 0 else 0)


func _fresh() -> Achievements:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Achievements.path))
	got.clear()
	var all := Achievements.new()
	all.unlocked.connect(func(e: Achievements.Entry) -> void: got.append(e.id))
	return all


func _counts(campaign: Campaign, episodes: Array[Campaign.Episode]) -> void:
	var all := _fresh()
	all.check_progress(campaign)
	_check(got.is_empty() and all.points() == 0, "nada no comeco")
	for i in 50:
		campaign.complete(episodes[i], 10.0)
		all.finish_episode(campaign, episodes[i], 1, 0)
		var wanted: Array = [15, 30, 40, 50].filter(func(n: int) -> bool: return i + 1 >= n)
		_check(got.size() == wanted.size(), "%d episodios: %s" % [i + 1, got])
	_check(got == [1, 2, 3, 4] and all.points() == 70, "as quatro de episodios")
	all.finish_episode(campaign, episodes[0], 1, 0)
	_check(got.size() == 4, "nao sai duas vezes")
	_check(Achievements.new().has(4), "fica salva")


func _unlocks(data: GameData, campaign: Campaign, episodes: Array[Campaign.Episode]) -> void:
	var all := _fresh()
	var none := Campaign.new(data, "user://nao_existe.cfg")
	var gold := campaign.gold_in(episodes[0])
	_check(gold > 0, "ouros do episodio: %d" % gold)
	all.finish_episode(none, episodes[0], 1, gold - 1)
	_check(got.is_empty(), "com derrota e um ouro a menos")
	all.finish_episode(none, episodes[0], 0, 0)
	_check(got == [Achievements.PERFECTIONIST], "sem derrotas")
	all.finish_episode(none, episodes[0], 2, gold)
	_check(got == [Achievements.PERFECTIONIST, Achievements.TREASURE_HUNTER], "todo o ouro")
	all = _fresh()
	var tutorial := campaign.episodes("tutorial")[0]
	campaign.complete(tutorial, 5.0)
	all.finish_episode(campaign, tutorial, 0, campaign.gold_in(tutorial))
	_check(got.has(Achievements.DISCIPLE) and not got.has(Achievements.PERFECTIONIST)
			and not got.has(Achievements.TREASURE_HUNTER), "tutorial so da a Disciple")
	all = _fresh()
	for i in 999:
		all.count_death()
	_check(got.is_empty() and all.progress(Achievements.PRACTICE, campaign) == [999, 1000], "999 mortes")
	all.count_death()
	_check(got == [Achievements.PRACTICE], "1000 mortes")


func _match(ctx: UIContext, campaign: Campaign, episodes: Array[Campaign.Episode]) -> void:
	for entry in Achievements.new().entries:
		_check(ctx.texture(Achievements.ART % entry.id) != null, "desenho da %d" % entry.id)
	var game := Game.new(ctx, campaign, episodes[0])
	root.add_child(game)
	game.set_physics_process(false)
	var deaths := [0]
	game.died.connect(func() -> void: deaths[0] += 1)
	game.confirm()
	game.step(0, false)
	game.give_up()
	game.step(0, false)
	_check(game.phase == Game.Phase.DEAD and game.retries == 1 and deaths[0] == 0, "desistir: derrota, mas nao morte")
	game.restart_level()
	game.confirm()
	game.step(0, false)
	game.sim.ninja.kill(Ninja.Death.IMPACT, game.sim.ninja.pos, 0.0, Vector2.ZERO, game.sim.ninja.pos)
	game.step(0, false)
	_check(game.retries == 2 and deaths[0] == 1, "morte conta nas duas")
	game.restart_level()
	game.confirm()
	game.sim.ninja.gold = 3
	game.sim.ninja.win(game.sim.ninja.pos)
	game.step(0, false)
	_check(game.phase == Game.Phase.WON and game.gold == 3, "ouro da fase vencida")
	game.restart_level()
	_check(game.gold == 0, "repetir a fase vencida devolve o ouro")
	game.queue_free()


func _clean() -> void:
	for file in [SAVE, Achievements.path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FALHOU: ", what)
