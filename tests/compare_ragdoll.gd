extends SceneTree
## Compara os ossos com fisica do ninja (faixa e corpo) com o original.
## Uso: --script res://tests/compare_ragdoll.gd -- <corpo.json>, gerado por gen_ragdoll.py no oraculo.

const ALIVE_TOLERANCE := 0.02  # a faixa chicoteia e amplifica o arredondamento, depois volta
const DEAD_TOLERANCE := 0.02
const FIRST_STEPS := 12  # depois disso, batidas repetidas amplificam o arredondamento

var _ninja: Character
var _failures := 0


func _init() -> void:
	var data := GameData.new()
	data.open()
	_ninja = Character.parse(data.read("Characters/Ninja.nchar"), func(_path: String) -> Texture2D: return null)
	var until_end := 0
	var runs: Array = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	for run: Dictionary in runs:
		until_end += 1 if _compare(LevelData.parse(data.read(run.level)), run) else 0
	print("iguais ate o fim: %d de %d" % [until_end, runs.size()])
	print("corpo: %d falhas" % _failures)
	quit(1 if _failures > 0 else 0)


## Devolve se o corpo ficou igual ate o ultimo passo.
func _compare(level: LevelData, run: Dictionary) -> bool:
	var world := SimWorld.new(level)
	var body := NinjaBody.new(_ninja.parents)
	var names := _ninja.animations.keys()
	var live := int(run.live)
	for i: int in run.steps.size():
		if i < live:
			var x: Array = run.alive[i]
			var pos := Vector2(x[0], x[1])
			var base := SimView.ninja_base(pos, x[4], x[5] != 0.0)
			body.step(world, base, _ninja.pose_at(names[int(x[6])], x[7]), Vector2(x[2], x[3]) * Ninja.DT, pos)
		else:
			if i == live:
				_sync(body, run.steps[i - 1].points)
			_die(body, world, run, i - live)
		var error := _error(body, run.steps[i])
		if error > (ALIVE_TOLERANCE if i < live else DEAD_TOLERANCE):
			var since := i - live
			if since < FIRST_STEPS:
				_failures += 1
				print("FALHOU ", run.level, " causa ", run.cause, " passo ", since, " erro ", snappedf(error, 0.0001),
						" pontos ", body.points.size(), "/", run.steps[i].points.size())
			else:
				print("diverge ", run.level, " no passo ", since, " da morte")
			return false
	return true


## A morte e conferida a parte: comeca com a faixa exatamente onde a do original estava.
func _sync(body: NinjaBody, points: Array) -> void:
	for i in points.size():
		body.points[i].pos = Vector2(points[i][1], points[i][2])
		body.points[i].prev_pos = Vector2(points[i][3], points[i][4])


func _die(body: NinjaBody, world: SimWorld, run: Dictionary, since: int) -> void:
	var pose := _ninja.pose_at(_ninja.animations.keys()[int(run.model)], 0.0)
	var base := SimView.ninja_base(Vector2(run.pos[0], run.pos[1]), 0.0, false)
	var center := Vector2(run.at[0], run.at[1])
	var last: Array = run.alive[-1]
	if since == 0 and run.force > 0.0:  # explosao: nasce com a velocidade do ninja e depois leva o empurrao
		body.step(world, base, pose, Vector2(last[2], last[3]) * Ninja.DT, Vector2(last[0], last[1]))
		body.blast(center, run.force)
	if since == 40 and run.second != null:
		body.step(world, base, pose, Vector2.ZERO, center)
		body.blast(Vector2(run.second[0], run.second[1]), 4.0)
	body.step(world, base, pose, Vector2(run.velocity[0], run.velocity[1]) * Ninja.DT, center)


func _error(body: NinjaBody, expected: Dictionary) -> float:
	if body.points.size() != expected.points.size():
		return INF
	var worst := 0.0
	for i in body.points.size():
		var p: Array = expected.points[i]
		if p[0] != 0.0:
			worst = maxf(worst, body.points[i].pos.distance_to(Vector2(p[1], p[2])))
	for i in body.poses.size():
		var p: Array = expected.bones[i]
		worst = maxf(worst, body.poses[i].transform.origin.distance_to(Vector2(p[0], p[1])))
	return worst
