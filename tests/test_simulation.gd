extends SceneTree
## Joga ao acaso as fases originais e confere que nada quebra nem atravessa paredes.
## Uso: --script res://tests/test_simulation.gd -- <parte> <de quantas partes>

const STEPS := 1200


func _init() -> void:
	var data := GameData.new()
	if data.open() != OK:
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var part := int(args[0]) if args.size() > 0 else 0
	var parts := int(args[1]) if args.size() > 1 else 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 + part
	var levels := data.list(".nlev")
	var failures := 0
	var played := 0
	var deaths := {}
	var gold := 0
	var slowest := 0.0
	var slowest_name := ""
	for i in range(part, levels.size(), parts):
		var sim := Simulation.new(LevelData.parse(data.read(levels[i])))
		var axis := 0
		var jump := false
		var started := Time.get_ticks_usec()
		var steps := 0
		while steps < STEPS and sim.ninja.status == Ninja.Status.ALIVE:
			if rng.randf() < 0.04:
				axis = rng.randi_range(-1, 1)
			if rng.randf() < 0.08:
				jump = not jump
			sim.step(axis, jump)
			steps += 1
			if not sim.ninja.pos.is_finite() or _inside_wall(sim):
				printerr("%s: ninja dentro da parede em %s, passo %d" % [levels[i], sim.ninja.pos, steps])
				failures += 1
				break
		var cost := (Time.get_ticks_usec() - started) / 1000.0 / maxi(steps, 1)
		if cost > slowest:
			slowest = cost
			slowest_name = "%s (%d objetos)" % [levels[i], sim.objects.size()]
		if sim.ninja.status == Ninja.Status.DEAD:
			deaths[sim.ninja.death] = deaths.get(sim.ninja.death, 0) + 1
		gold += sim.ninja.gold
		played += 1
	print("%d fases, %d falhas, ouro %d, mortes por causa %s, passo mais caro %.3f ms em %s" % [
			played, failures, gold, deaths, slowest, slowest_name])
	quit(1 if failures > 0 else 0)


func _inside_wall(sim: Simulation) -> bool:
	var p := sim.ninja.pos
	var tile := sim.level.tile_at(floori(p.x), floori(p.y))
	var points := TileShapes.outline(tile & 0xF, (tile >> 4) & 3)
	return not points.is_empty() and Geometry2D.is_point_in_polygon(p - p.floor(), points)
