extends SceneTree
## Compara com o original: arestas e trajetorias gravadas rodando o codigo original num emulador.
## Uso: --script res://tests/compare_physics.gd -- <arestas.json> <trajetorias.json>


func _init() -> void:
	var data := GameData.new()
	if data.open() != OK:
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	for sample: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(args[0])):
		_compare_edges(LevelData.parse(data.read(sample.level)), sample)
	var within := 0
	var total := 0
	for run: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(args[1])):
		var first := _compare_track(LevelData.parse(data.read(run.level)), run)
		total += 1
		within += 1 if first < 0 else 0
	print("trajetorias iguais (erro < 0,01 tile) ate o fim: %d de %d" % [within, total])
	quit()


func _compare_edges(level: LevelData, sample: Dictionary) -> void:
	var ours := {}
	for e in TileShapes.build_edges(level):
		ours[_key(e.start, e.end, e.normal)] = true
	var missing := 0
	for e: Array in sample.edges:
		var start := Vector2(e[0], e[1])
		if not ours.erase(_key(start, start + Vector2(e[2], e[3]), Vector2(e[4], e[5]))):
			missing += 1
	print("%s: %d arestas, faltam %d, sobram %d" % [sample.level, sample.edges.size(), missing, ours.size()])


func _key(a: Vector2, b: Vector2, n: Vector2) -> String:
	return "%.2f %.2f %.2f %.2f %.1f %.1f" % [a.x + 1e-5, a.y + 1e-5, b.x + 1e-5, b.y + 1e-5, n.x + 1e-5, n.y + 1e-5]


func _compare_track(level: LevelData, run: Dictionary) -> int:
	var world := SimWorld.new(level)
	var ninja := Ninja.new(Vector2(run.start[0], run.start[1]))
	for i: int in run.track.size():
		ninja.set_input(int(run.input[i][0]), int(run.input[i][1]) == 1)
		ninja.tick()
		ninja.collide_world(world)
		if ninja._pending_blow != null:
			return -1  # o emulador nao aplica a morte; daqui em diante nao ha o que comparar
		var o: Array = run.track[i]
		var error := ninja.pos.distance_to(Vector2(o[0], o[1]))
		if OS.has_environment("DETALHE") and OS.get_environment("DETALHE") == "%s:%d" % [run.level, i]:
			print("entrada %s chao %s ar %s acel %s" % [run.input[i], ninja.floor_normal, ninja.in_air, ninja._accel])
		if error > 0.01:
			print("%s passo %d: erro %.4f; nosso %s v%s estado %d; original (%.4f, %.4f) v(%.4f, %.4f) estado %d; antes %s" % [
					run.level, i, error, ninja.pos, ninja.velocity, ninja.state, o[0], o[1], o[2], o[3],
					o[4], run.track[i - 1]])
			return i
	return -1
