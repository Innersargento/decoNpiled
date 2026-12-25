extends SceneTree
## Mata o ninja de cada jeito em varias fases e confere o corpo: que modelo usa, se continua
## dentro da fase e se os pedacos acionam outras minas. Tambem mede o custo por passo e o de um
## corpo preso na cerca eletrica, que leva choque e bate na parede sem parar.

const EVERY := 6  # uma fase em cada seis
const STEPS := 150
const STUCK_LEVEL := "Chapters/RaceChapter109/Level1.nlev"
const STUCK_STEPS := 600
const MAX_EFFECTS := 60  # sem limite, passavam de 400
const TORN := {
	Ninja.Death.ELECTRIC: false, Ninja.Death.EXPLOSION: true, Ninja.Death.CHAIN_GUN: false,
	Ninja.Death.GAUSS: false, Ninja.Death.IMPACT: false, Ninja.Death.LASER: true,
}

var _failures := 0


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var data := GameData.new()
	data.open()
	var actors := SimView.new(data)
	root.add_child(actors)
	var levels := data.list(".nlev")
	var chained := 0
	var worst := 0
	var deaths := 0
	for i in range(0, levels.size(), EVERY):
		var sim := Simulation.new(LevelData.parse(data.read(levels[i])))
		actors.show_simulation(sim)
		var cause: int = TORN.keys()[deaths % TORN.size()]
		for k in 40:
			sim.step(1 if i % 2 == 0 else -1, k > 20)
			actors.after_step()
		if sim.ninja.status != Ninja.Status.ALIVE:
			continue
		deaths += 1
		sim.ninja.kill(cause, sim.ninja.pos + Vector2(0.2, -0.2), 4.0 if cause <= 2 else 0.0, Vector2(4, 3), sim.ninja.pos)
		var used := 0
		for k in STEPS:
			var started := Time.get_ticks_usec()
			sim.step(0, false)
			actors.after_step()
			worst = maxi(worst, Time.get_ticks_usec() - started)
			for event: Array in sim.events:
				used += 1 if event[0] == "explosion" else 0
			if k == 0:
				cause = sim.ninja.death  # uma mina da fase pode ter chegado antes
				_check(actors.is_torn() == TORN[cause], "%s: causa %d, partido %s" % [levels[i], cause, actors.is_torn()])
			for point in actors.body.points:
				if not point.pos.is_finite() or not Rect2(0, 0, sim.level.width, sim.level.height).has_point(point.pos):
					_check(false, "%s: ponto fora da fase em %s" % [levels[i], point.pos])
					break
		chained += used
	_check(chained > 0, "algum pedaco aciona outra mina")
	_stuck_body(data)
	print("morte: %d mortes, %d minas acionadas pelos pedacos, passo mais caro %.2f ms, %d falhas" % [
			deaths, chained, worst / 1000.0, _failures])
	quit(1 if _failures > 0 else 0)


func _stuck_body(data: GameData) -> void:
	seed(3)
	var view := LevelView.new(data)
	root.add_child(view)
	var sim := Simulation.new(LevelData.parse(data.read(STUCK_LEVEL)))
	view.show_simulation(sim)
	for k in 40:
		sim.step(1, k > 20)
		view.after_step()
	sim.ninja.kill(Ninja.Death.EXPLOSION, sim.ninja.pos + Vector2(0.2, -0.2), 4.0, Vector2(4, 3), sim.ninja.pos)
	var most := 0
	var hits := 0
	var started := Time.get_ticks_usec()
	for k in STUCK_STEPS:
		sim.step(0, false)
		view.after_step()
		most = maxi(most, view.effects._view._live.size())
		for hit in view.actors.body.hits:
			hits += int(hit.speed > GameEffects.HIT_SPEED)
	print("corpo preso: %d batidas fortes, ate %d efeitos, %.2f ms por passo" % [hits, most,
			(Time.get_ticks_usec() - started) / 1000.0 / STUCK_STEPS])
	_check(hits > 500, "o corpo devia estar preso")
	_check(most <= MAX_EFFECTS, "efeitos demais: %d" % most)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		print("FALHOU: ", what)
