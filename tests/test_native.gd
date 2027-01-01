extends SceneTree
## Cobra que a biblioteca em C++ (native/) de o mesmo resultado que o GDScript.
## Uso: DECONPILED_NATIVE=<caminho do .gdextension> ... --script res://tests/test_native.gd

const STEPS := 600
const EFFECT_TOLERANCE := 0.0001

var failures := 0
var _data := GameData.new()


func _init() -> void:
	_data.open()
	if not Native.enabled:
		print("FALHA: biblioteca nao carregada; defina ", Native.VARIABLE)
		quit(1)
		return
	_games()
	_simulations()
	_effects()
	_hud()
	print("nativo: %d falhas" % failures)
	quit(1 if failures > 0 else 0)


## O estado inteiro da simulacao, passo a passo, em todas as partidas gravadas e em todas as fases
## jogadas ao acaso (que morrem de jeitos que as partidas nao mostram).
func _simulations() -> void:
	var replays := Array(_data.list(".dat")).filter(func(path: String) -> bool:
		return path.to_lower().contains("replays/"))
	var steps := 0
	var time := [0, 0]
	var runs: Array = replays + Array(_data.list(".nlev"))
	for path: String in runs:
		var tracks := []
		for native in 2:
			Native.enabled = native == 1
			seed(5)
			tracks.append(_states(path, time, native))
		var a: Array = tracks[0]
		var b: Array = tracks[1]
		var wrong := -1
		for k in mini(a.size(), b.size()):
			if a[k] != b[k]:
				wrong = k
				break
		steps += a.size()
		if wrong >= 0:
			_expect(false, "%s: passo %d\n  gd  %s\n  c++ %s" % [path, wrong, _differs(a[wrong], b[wrong]),
					_differs(b[wrong], a[wrong])])
		else:
			_expect(a.size() == b.size(), "%s: %d passos e %d" % [path, a.size(), b.size()])
		if failures > 5:
			break
	Native.enabled = true
	print("simulacao: %d partidas e fases, %d passos; GDScript %d ms, C++ %d ms" % [runs.size(), steps,
			time[0] / 1000, time[1] / 1000])


func _differs(a: Array, b: Array) -> Array:
	var out := []
	for i in mini(a.size(), b.size()):
		if a[i] != b[i]:
			out.append([i, a[i]])
	return out.slice(0, 4)


func _states(path: String, time: Array, native: int) -> Array:
	var player: Replay.Player = null
	var sim: Simulation
	if path.ends_with(".dat"):
		player = Replay.Player.new(Replay.parse(_data.read(path)))
		sim = player.sim
	else:
		sim = Simulation.new(LevelData.parse(_data.read(path)))
	var view := SimView.new(_data)
	root.add_child(view)
	view.show_simulation(sim)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(path)
	var axis := 0
	var jump := false
	var out := []
	var dead := 0
	while (player != null and not player.finished()) or (player == null and out.size() < 900 and dead < 90):
		var start := Time.get_ticks_usec()
		if player != null:
			player.advance()
		else:
			if rng.randf() < 0.04:
				axis = rng.randi_range(-1, 1)
			if rng.randf() < 0.08:
				jump = not jump
			if out.size() == 700:
				sim.explode_ninja()
			sim.step(axis, jump)
		time[native] += Time.get_ticks_usec() - start
		view.after_step()
		dead += 1 if sim.ninja.status != Ninja.Status.ALIVE else 0
		var n := sim.ninja
		var state := [n.pos, n.prev_pos, n.velocity, n.state, n.status, n.death, n.state_ticks, n.gold,
				n.win_pos, n.facing_left, n.in_air, n.heavy, n.touching_wall, n.wall_normal, n.floor_normal,
				n.jump_dir, n.angle, sim.gold_taken, sim.events.duplicate(true),
				[] if n.blow == null else [n.blow.cause, n.blow.at, n.blow.force, n.blow.velocity, n.blow.touched]]
		for object in sim.objects:
			for field in ["pos", "state", "counter", "active", "open", "used", "powered", "moving", "side", "dir",
					"target", "aim", "length", "shot_length", "shot_dir", "fired", "missile", "speed", "angle",
					"travel", "offset", "charge", "alternate"]:
				var value: Variant = object.get(field)
				if value != null:
					state.append(value)
			if object is SimItems.Door:
				state.append(object.edges.closed)
		for point in sim.dead_points:
			state.append(point.pos)
		out.append(state)
	view.free()
	return out


## O texto do HUD montado pelas duas fontes: mesmas letras nos mesmos lugares.
func _hud() -> void:
	var loc := Localization.new()
	loc.load_language(_data, "English")
	var font := loc.large_font
	font.set_device_art(KeyArt.text_art())
	var native := Native.create(&"NativeHud")
	native.set_font(font.native_table(), font.pages(), font.line_height, font.spacing)
	var texts := ["0.00", "90.00", "123.45", "duas\nlinhas", "", "palavra " + "x".repeat(60)]
	for id in [10, 31, 1502, 1503, 1504, 1512, 1513, 1514]:
		texts.append(loc.text(id))
	for text: String in texts:
		for wrap: float in [130.0, 440.0, 680.0, BitmapFont.NO_WRAP]:
			var line := font._line(text, wrap)
			var expected := PackedFloat32Array([line.size.x, line.size.y])
			for i in line.pages.size():
				var place := line.places[i]
				var uv := line.uvs[i]
				expected.append_array([font.pages().find(line.pages[i]), place.position.x, place.position.y,
						place.size.x, place.size.y, uv.position.x, uv.position.y, uv.size.x, uv.size.y,
						float(line.is_art[i])])
			_expect(native.layout(text, wrap) == expected, "HUD: texto '%s' com largura %f" % [text, wrap])
	print("HUD: %d textos conferidos" % texts.size())


## Partidas gravadas; perto do fim o ninja morre de cada jeito.
func _games() -> void:
	var causes := [Ninja.Death.EXPLOSION, Ninja.Death.LASER, Ninja.Death.IMPACT, Ninja.Death.GAUSS]
	var time := [0, 0]
	var compared := 0
	var i := 0
	while _data.has(MenuBackdrop.REPLAYS % i):
		var tracks := []
		for native in 2:
			Native.enabled = native == 1
			seed(i)
			var start := Time.get_ticks_usec()
			tracks.append(_track(i, causes[i % causes.size()]))
			time[native] += Time.get_ticks_usec() - start
		compared += tracks[0].size()
		var worst := 0.0
		for k in tracks[0].size():
			worst = maxf(worst, (tracks[0][k] as Vector2).distance_to(tracks[1][k]))
		_expect(tracks[0].size() == tracks[1].size() and worst == 0.0, "partida %d: diferenca %f" % [i, worst])
		i += 1
	print("%d partidas, %d posicoes; GDScript %d ms, C++ %d ms" % [i, compared, time[0] / 1000, time[1] / 1000])


func _track(index: int, cause: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var replay := Replay.parse(_data.read(MenuBackdrop.REPLAYS % index))
	var player := Replay.Player.new(replay)
	var view := SimView.new(_data)
	view.show_simulation(player.sim)
	for step in STEPS:
		var ninja := player.sim.ninja
		if step == STEPS - 200:
			player.sim.kill_ninja(cause, ninja.pos + Vector2(0.3, -0.2), 6.0, ninja.velocity, ninja.pos)
		player.advance()
		view.after_step()
		out.append(ninja.pos)
		if view.body is NativeNinjaBody:
			out.append_array(view.body.native.origins())
		else:
			for pose in view.body.poses:
				out.append(pose.transform.origin)
		for hit in view.body.hits:
			out.append(hit.pos)
			out.append(Vector2(hit.speed, 0.0))
		out.append_array(view.focus_points())
	view.free()
	return out


func _effects() -> void:
	var texture := ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))
	var library := Native.create(&"NativeEffects")
	var quads := 0
	var names := {}
	for path in _data.list(".visfx"):
		names[path.get_file().get_basename()] = _data.read(path)
	_expect(not names.is_empty(), "ha efeitos para comparar")
	for effect_name: String in names:
		EffectRandom.seed_value = 77
		library.set_seed(77)
		var from := Transform2D(0.3, Vector2(2, 3))
		var to := Transform2D(0.0, Vector2(6, 5))
		var ours := VisualEffect.new(EffectFile.new(names[effect_name], texture), from, to)
		var handle: int = library.play(library.add_file(names[effect_name], texture), from, to)
		var problem := ""
		for step in 160:
			from.origin.x += 0.05
			ours.move(from, to)
			library.move(handle, from, to)
			if step == 100:
				ours.stop()
				library.stop(handle)
			var alive := ours.tick()
			library.tick()
			ours.refresh()
			var theirs: Array = library.batches(handle)
			if alive != not theirs.is_empty():
				problem = "passo %d: um acabou e o outro nao" % step
			for blend in theirs.size():
				problem = _compare(ours.mesh.batches[blend], theirs[blend], step) if problem.is_empty() else problem
				quads += theirs[blend][0].size() / 4
			if not alive or not problem.is_empty():
				break
		library.clear()
		_expect(problem.is_empty(), "%s: %s" % [effect_name, problem])
	print("%d efeitos, %d quadrilateros" % [names.size(), quads])


func _compare(ours: EffectMesh.Batch, theirs: Array, step: int) -> String:
	if ours.points.size() != theirs[0].size() or ours.indices != theirs[3]:
		return "passo %d: %d pontos e %d" % [step, ours.points.size(), theirs[0].size()]
	for i in ours.points.size():
		if ours.points[i].distance_to(theirs[0][i]) > EFFECT_TOLERANCE or ours.uvs[i].distance_to(theirs[2][i]) > EFFECT_TOLERANCE:
			return "passo %d: ponto %d em %s e %s" % [step, i, ours.points[i], theirs[0][i]]
		var a := ours.colors[i]
		var b: Color = theirs[1][i]
		if maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), maxf(absf(a.b - b.b), absf(a.a - b.a))) > EFFECT_TOLERANCE:
			return "passo %d: cor %d %s e %s" % [step, i, a, b]
	return ""


func _expect(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FALHA: ", what)
