extends SceneTree
## Compara os efeitos com os quadrilateros emitidos pelo codigo original num emulador
## (../RecoNpiled/tools/oraculo/gen_effects.py). Uso: --script res://tests/compare_effects.gd -- <efeitos.json>

const TOLERANCE := 0.002


func _init() -> void:
	var data := GameData.new()
	data.open()
	var failures := 0
	for run: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0])):
		EffectRandom.seed_value = int(run.seed)
		var file := EffectFile.new(data.read("VisualEffects/InGame/%s.visfx" % run.name))
		var effect := VisualEffect.new(file, Transform2D.IDENTITY, Transform2D.IDENTITY)
		var worst := 0.0
		var worst_color := 0.0
		var problem := ""
		var quads := 0
		for i: int in run.steps.size():
			var s: Dictionary = run.steps[i]
			effect.move(_at(s.from), _at(s.to))
			if i == int(run.stop):
				effect.stop()
			effect.tick()
			effect.refresh()
			for blend in 2:
				var batch := effect.mesh.batches[blend]
				var expected: Array = s.quads[blend]
				if batch.points.size() != expected.size() * 4:
					problem = "passo %d mistura %d: %d em vez de %d" % [i, blend, batch.points.size() / 4, expected.size()]
					break
				quads += expected.size()
				for k in batch.points.size():
					var v: Array = expected[k / 4][k % 4]
					if problem == "" and batch.points[k].distance_to(Vector2(v[0], v[1])) > TOLERANCE:
						problem = "passo %d mistura %d quad %d canto %d: %s em vez de %s" % [i, blend, k / 4, k % 4, batch.points[k], v]
					worst = maxf(worst, maxf(batch.points[k].distance_to(Vector2(v[0], v[1])),
							batch.uvs[k].distance_to(Vector2(v[2], v[3]))))
					var c := batch.colors[k]
					for channel in 4:
						worst_color = maxf(worst_color, absf(floorf(c[channel] * 255.0 + 0.001) - v[4 + channel]))
			if problem != "":
				break
		var ok := problem == "" and worst < TOLERANCE and worst_color <= 1.0
		failures += 0 if ok else 1
		print("%s %s: %d quads, posicao %.5f, cor %d/255 %s" % ["ok" if ok else "FALHOU", run.name, quads, worst, worst_color, problem])
	print("efeitos: %d falhas" % failures)
	quit(1 if failures > 0 else 0)


func _at(v: Array) -> Transform2D:
	return Transform2D(v[2], Vector2(v[0], v[1]))
