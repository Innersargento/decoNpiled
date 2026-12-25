extends SceneTree
## Compara a camera com percursos gravados do codigo original num emulador
## (../RecoNpiled/tools/oraculo/gen_camera.py). Uso: --script res://tests/compare_camera.gd -- <camera.json>


func _init() -> void:
	var failures := 0
	for run: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0])):
		var camera := LevelCamera.new()
		LevelCamera.preferred = int(run.mode) as LevelCamera.Mode
		camera.reset(Vector2(run.size[0], run.size[1]))
		var worst := 0.0
		for i: int in run.steps.size():
			var s: Array = run.steps[i]
			if i == int(run.leave):
				camera.leave()
			camera.update(1.0 / 60.0, Vector2(s[0], s[1]), Vector2(s[2], s[3]), Vector2(s[4], s[5]))
			worst = maxf(worst, maxf(camera.center.distance_to(Vector2(s[6], s[7])), absf(camera.zoom - s[8])))
		print("%s modo %d: maior diferenca %.5f" % [run.size, run.mode, worst])
		failures += 1 if worst > 0.002 else 0
	print("camera: %d falhas" % failures)
	quit(1 if failures > 0 else 0)
