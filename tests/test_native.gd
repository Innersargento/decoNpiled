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
	_effects()
	print("nativo: %d falhas" % failures)
	quit(1 if failures > 0 else 0)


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
			ninja.kill(cause, ninja.pos + Vector2(0.3, -0.2), 6.0, ninja.velocity, ninja.pos)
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
