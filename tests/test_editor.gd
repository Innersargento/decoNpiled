extends SceneTree
## Editor de fases sem tela: gravar e ler o formato original, ferramentas, limites, desfazer,
## mudanca de tamanho, episodios do jogador e os dois objetos que so aparecem nele.

const TEMP := "user://teste_editor"

var _checks := 0
var _failures := 0


func _init() -> void:
	var data := GameData.new()
	data.open()
	_files(data)
	_tools()
	_areas()
	_resize()
	_fence()
	_pulse()
	_recordings(data)
	_episodes(data)
	print("editor: %d conferencias, %d falhas" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FALHOU: ", what)


## Ler e gravar cada fase original tem de dar a mesma fase, e os mesmos bytes nas da versao 2.
func _files(data: GameData) -> void:
	var same_bytes := 0
	for group: String in ["tutorial", "episodes", "expert"]:
		var info: Array = Campaign.GROUPS[group]
		for i: int in info[2]:
			for n in Campaign.LEVELS:
				var path: String = (info[0] % (info[1] + i)) + "/Level%d.nlev" % n
				var bytes := data.read(path)
				var level := LevelData.parse(bytes)
				var again := LevelData.parse(level.write())
				_check(again != null and _same(level, again), "gravar " + path)
				same_bytes += int(level.write() == bytes)
	print("arquivos identicos byte a byte: %d" % same_bytes)


func _same(a: LevelData, b: LevelData) -> bool:
	if a.width != b.width or a.height != b.height or a.tiles != b.tiles or a.objects.size() != b.objects.size() \
			or a.name != b.name or a.name_id != b.name_id:
		return false
	for i in a.objects.size():
		var x := a.objects[i]
		var y := b.objects[i]
		if x.type != y.type or x.position != y.position or x.extra != y.extra or x.flags != y.flags:
			return false
	return true


func _tool(text_id: int, type := -1) -> EditorTools.Tool:
	for tool in EditorTools.create():
		if tool.text_id == text_id and (type < 0 or tool.get("shape") == type):
			return tool
	return null


func _tools() -> void:
	_check(EditorTools.create().size() == 40, "40 ferramentas")
	var level := LevelData.empty(33, 25)
	var history := LevelHistory.new()
	var gold := _tool(2307)
	gold.use(level, history, Vector2(5.2, 6.8))
	_check(level.objects.size() == 1 and level.objects[0].position == Vector2(5.0, 7.0), "ouro no meio encaixe")
	_check(gold.use(level, history, Vector2(5.1, 7.1)) == EditorTools.Result.NOTHING, "ouro repetido")
	gold.erase(level, history, Vector2(5.1, 6.9))
	_check(level.objects.is_empty(), "tirar ouro")
	history.undo(level)
	_check(level.objects.size() == 1, "desfazer tirar")
	history.undo(level)
	_check(level.objects.is_empty() and not history.can_undo(), "desfazer colocar")
	history.redo(level)
	_check(level.objects.size() == 1 and history.can_redo(), "refazer")

	var slope := _tool(2306, 3)
	slope.turn(-1)
	slope.use(level, history, Vector2(8.5, 8.5))
	_check(level.tile_at(8, 8) == (3 | 3 << 4) and not history.can_redo(), "tile girado")
	slope.use(level, history, Vector2(0.5, 0.5))
	_check(level.tile_at(8, 8) == (3 | 3 << 4) and level.objects.size() == 1, "borda protegida")

	var pad := _tool(2309)
	pad.turn(1)
	_check(pad.ghosts(Vector2(4, 4))[0].extra.is_equal_approx(Vector2.ONE.normalized()), "plataforma a 45 graus")

	var door := _tool(2325)
	door.use(level, history, Vector2(10.5, 10.5))
	_check(level.objects.size() == 1, "porta espera o interruptor")
	door.use(level, history, Vector2(13.0, 10.0))
	var placed := level.objects[-1]
	_check(placed.type == LevelData.ObjectType.TRAP_DOOR and placed.position == Vector2(10.5, 10.5) \
			and placed.extra == Vector2(13, 10) and placed.flags == 16, "porta e interruptor")
	_tool(2307).erase(level, history, Vector2(13, 10))
	_check(level.objects.size() == 1, "tirar pelo interruptor")

	var drone := _tool(2317)
	drone.use(level, history, Vector2(3.2, 3.2))
	_check(level.objects[-1].flags == (1 << 4 | 2), "drone de fabrica")
	for i in 40:
		drone.use(level, history, Vector2(2 + i % 20, 12 + floori(i / 20.0)))
	_check(level.objects.filter(func(o: LevelData.LevelObject) -> bool:
		return o.type == LevelData.ObjectType.ZAP_DRONE).size() == 25, "no maximo 25 inimigos")
	_check(_tool(2316).use(level, history, Vector2(20, 20)) == EditorTools.Result.FULL, "limite da familia")
	for i in 200:
		history.undo(level)
	_check(not history.can_undo(), "fim do desfazer")


func _areas() -> void:
	var level := LevelData.empty(33, 25)
	var history := LevelHistory.new()
	var fill := _tool(2301)
	fill.use(level, history, Vector2(9.5, 9.5))
	fill.use(level, history, Vector2(5.5, 6.5))
	_check(level.tiles.count(1) == 20 and level.tile_at(5, 6) == 1 and level.tile_at(9, 9) == 1, "encher 5x4")
	level.objects.append(LevelData.LevelObject.make(LevelData.ObjectType.ZAP_DRONE, Vector2(5.5, 6.5), Vector2(5.5, 6.5), 18))
	var move := _tool(2303)
	move.use(level, history, Vector2(5.5, 6.5))
	move.use(level, history, Vector2(9.5, 9.5))
	_check(move.frame(level, Vector2(20.5, 15.5)).size == Vector2i(5, 4), "moldura da copia")
	move.use(level, history, Vector2(20.5, 15.5))
	_check(level.tiles.count(1) == 20 and level.tile_at(18, 14) == 1 and level.tile_at(5, 6) == 0, "mover tiles")
	_check(level.objects.size() == 1 and level.objects[0].position == Vector2(18.5, 14.5) \
			and level.objects[0].extra == Vector2(18.5, 14.5), "mover objetos")
	history.undo(level)
	_check(level.tile_at(5, 6) == 1 and level.objects[0].position == Vector2(5.5, 6.5), "desfazer mover")
	var copy := _tool(2302)
	copy.use(level, history, Vector2(5.5, 6.5))
	copy.use(level, history, Vector2(9.5, 9.5))
	copy.use(level, history, Vector2(20.5, 15.5))
	copy.use(level, history, Vector2(40.0, 40.0))
	_check(level.tiles.count(1) == 60 and level.objects.size() == 3 and level.tile_at(31, 23) == 1, "colar duas vezes")
	var clear := _tool(2300)
	clear.use(level, history, Vector2(1, 1))
	clear.use(level, history, Vector2(31.9, 23.9))
	_check(level.tiles.count(0) == 33 * 25 and level.objects.is_empty(), "limpar tudo")


func _resize() -> void:
	var level := LevelData.empty(33, 25)
	level.tiles[2 * 33 + 2] = 5
	level.tiles[20 * 33 + 30] = 5
	level.objects.append(LevelData.LevelObject.make(LevelData.ObjectType.GOLD, Vector2(2, 2)))
	level.objects.append(LevelData.LevelObject.make(LevelData.ObjectType.GOLD, Vector2(30, 20)))
	var small := level.resized(20, 15)
	_check(small.tile_at(2, 2) == 5 and small.tiles.count(5) == 1 and small.objects.size() == 1, "diminuir")
	var large := level.resized(50, 30)
	_check(large.tile_at(30, 20) == 5 and large.objects.size() == 2, "aumentar")


func _stand(objects: Array[LevelData.LevelObject]) -> Simulation:
	var level := LevelData.empty(33, 25)
	for x in range(1, 32):
		level.tiles[33 + x] = 1
	level.objects.append(LevelData.LevelObject.make(LevelData.ObjectType.PLAYER_START, Vector2(10.5, 2.5)))
	level.objects.append_array(objects)
	return Simulation.new(level)


## Comeca desligada e liga 2 s depois.
func _fence() -> void:
	var sim := _stand([LevelData.LevelObject.make(LevelData.ObjectType.LASER_DOOR, Vector2(10.5, 2.5), Vector2(-1, 0))])
	sim.ninja.pos = Vector2(10.05, 2.35)
	var died := -1
	for i in 200:
		sim.step(0.0, false)
		if died < 0 and sim.ninja.status != Ninja.Status.ALIVE:
			died = i + 1
	_check(died >= 119 and died <= 121, "cerca mata ao ligar (passo %d)" % died)
	var late := LevelData.LevelObject.make(LevelData.ObjectType.LASER_DOOR, Vector2(20.5, 5.5), Vector2(1, 0), 105)
	var fence: SimItems.ElectricFence = _stand([late]).objects.filter(
			func(o: SimObject) -> bool: return o is SimItems.ElectricFence)[0]
	_check(fence.powered and fence.counter == 90, "fase de 105")


func _pulse() -> void:
	var sim := _stand([LevelData.LevelObject.make(LevelData.ObjectType.FORCE_FIELD_DRONE, Vector2(8.5, 2.5),
			Vector2(8.5, 2.5), 1 << 4 | 2)])
	var fastest := 0.0
	for i in 120:
		sim.step(0.0, false)
		fastest = maxf(fastest, absf(sim.ninja.velocity.x))
	_check(fastest > 5.0 and sim.ninja.status == Ninja.Status.ALIVE, "pulso empurra sem matar (%.1f)" % fastest)


## As partidas originais do How To Play com os dois objetos.
func _recordings(data: GameData) -> void:
	for entry: Array in [["objects_zapdoor", Ninja.Death.ELECTRIC, 0], ["enemies_pulse", Ninja.Death.EXPLOSION, 2]]:
		var player := Replay.Player.new(Replay.parse(data.read("Replays/help_%s_0.dat" % entry[0])))
		var pushes := 0
		while not player.finished():
			player.advance()
			for event: Array in player.sim.events:
				pushes += int(event[0] == "force")
		_check(player.sim.ninja.death == entry[1] and pushes == entry[2], "gravacao %s" % entry[0])


func _episodes(data: GameData) -> void:
	UserLevels.root = TEMP
	for folder in UserLevels.list():
		UserLevels.remove(UserLevels.path_of(folder))
	DirAccess.remove_absolute(TEMP + ".cfg")
	var campaign := Campaign.new(data, TEMP + ".cfg")
	var path := UserLevels.create("Teste")
	UserLevels.save_level(path, 1, LevelData.empty(33, 25))
	UserLevels.save_level(path, 3, LevelData.empty(20, 15))
	var list := campaign.episodes(Campaign.USER)
	_check(list.size() == 1 and list[0].name == "Teste" and campaign.is_unlocked(list[0]), "episodio criado")
	_check(campaign.next_level(list[0]) == 1 and campaign.next_level(list[0], 1) == 3 \
			and campaign.next_level(list[0], 3) == -1, "pular posicoes vazias")
	_check(campaign.load_level(list[0], 3).width == 20 and campaign.load_level(list[0], 0) == null, "ler fase")
	campaign.complete(list[0], 12.0)
	campaign.forget(list[0])
	_check(campaign.best_time(list[0]) < 0.0, "esquecer o tempo")
	_check(UserLevels.is_name_used("teste") and not UserLevels.is_name_used("teste", path), "nome repetido")
	UserLevels.rename(path, "Outro")
	_check(UserLevels.read_name(path) == "Outro", "trocar o nome")
	_check(UserLevels.remove(path) == OK and UserLevels.list().is_empty(), "apagar")
	DirAccess.remove_absolute(TEMP)
	DirAccess.remove_absolute(TEMP + ".cfg")
