class_name EditorTools
## As 40 ferramentas do editor, na ordem do menu original (0x82142FB8). `at` e sempre o cursor,
## em tiles e com Y para cima.

## Onde a ferramenta encaixa (0x82230E70): em qualquer lugar, no meio de cada tile ou tambem
## nas bordas dele.
enum Snap { FREE, HALF, TILE }
enum Turn { NONE, EIGHTH, QUARTER }
## O que aconteceu ao usar a ferramenta, para o som e o aviso.
enum Result { NOTHING, DONE, FULL }

const MARGIN := 0.1
const SAME_PLACE := 0.25
## Maximo de objetos de cada familia na fase (0x821C1E18).
const FAMILIES := [
	[250, [LevelData.ObjectType.GOLD]], [200, [LevelData.ObjectType.MINE]],
	[100, [LevelData.ObjectType.LAUNCH_PAD, LevelData.ObjectType.BOUNCE_BLOCK, LevelData.ObjectType.ONE_WAY_PLATFORM]],
	[25, [LevelData.ObjectType.FLOOR_GUARD, LevelData.ObjectType.GAUSS_TURRET, LevelData.ObjectType.ZAP_DRONE,
		LevelData.ObjectType.ZAP_DRONE_CHASER, LevelData.ObjectType.LASER_DRONE, LevelData.ObjectType.CHAIN_GUN_DRONE,
		LevelData.ObjectType.HOMING_TURRET, LevelData.ObjectType.ROTATING_TURRET, LevelData.ObjectType.FORCE_FIELD_DRONE]],
	[20, [LevelData.ObjectType.THWUMP]], [1, [LevelData.ObjectType.PLAYER_START]],
	[10, [LevelData.ObjectType.EXIT_DOOR]],
	[40, [LevelData.ObjectType.NORMAL_DOOR, LevelData.ObjectType.LOCKED_DOOR, LevelData.ObjectType.TRAP_DOOR]],
]
const FENCE_LIMIT := 30


static func snap_to(at: Vector2, snap: Snap) -> Vector2:
	match snap:
		Snap.TILE:
			return at.floor() + Vector2.ONE * 0.5
		Snap.HALF:
			return ((at + Vector2.ONE * 0.25) * 2.0).floor() * 0.5
	return at


static func fits(level: LevelData, type: int) -> bool:
	var limit := FENCE_LIMIT
	var family: Array = [type]
	for entry: Array in FAMILIES:
		if type in entry[1]:
			limit = entry[0]
			family = entry[1]
	var count := 0
	for object in level.objects:
		count += int(object.type in family)
	return count < limit


## Objetos com alguma parte dentro da area (0x821C1800).
static func objects_in(level: LevelData, area: Rect2) -> Array[LevelData.LevelObject]:
	var out: Array[LevelData.LevelObject] = []
	for object in level.objects:
		if _touches(area, object.position) or object.has_switch() and _touches(area, object.extra):
			out.append(object)
	return out


static func _touches(area: Rect2, point: Vector2) -> bool:
	return point.x >= area.position.x and point.y >= area.position.y and point.x <= area.end.x and point.y <= area.end.y


## `create`: as ferramentas, na ordem da grade do menu.
static func create() -> Array[Tool]:
	var out: Array[Tool] = [AreaTool.new(2300, false), AreaTool.new(2301, true), PasteTool.new(2302, false),
			PasteTool.new(2303, true)]
	out.append(ObjectTool.new(LevelData.ObjectType.PLAYER_START, 2304, Snap.HALF))
	out.append(SwitchTool.new(LevelData.ObjectType.EXIT_DOOR, 2305, false))
	out.append(ObjectTool.new(LevelData.ObjectType.GOLD, 2307, Snap.HALF, Turn.NONE, true))
	out.append(ObjectTool.new(LevelData.ObjectType.MINE, 2308, Snap.HALF, Turn.NONE, true))
	for shape in range(1, 16):
		out.append(TileTool.new(shape))
	out.append(ObjectTool.new(LevelData.ObjectType.LAUNCH_PAD, 2309, Snap.HALF, Turn.EIGHTH))
	out.append(ObjectTool.new(LevelData.ObjectType.BOUNCE_BLOCK, 2310, Snap.HALF))
	out.append(ObjectTool.new(LevelData.ObjectType.ONE_WAY_PLATFORM, 2311, Snap.HALF, Turn.QUARTER))
	out.append(ObjectTool.new(LevelData.ObjectType.THWUMP, 2312, Snap.TILE, Turn.QUARTER))
	out.append(ObjectTool.new(LevelData.ObjectType.FLOOR_GUARD, 2313, Snap.TILE))
	out.append(ObjectTool.new(LevelData.ObjectType.GAUSS_TURRET, 2314, Snap.HALF))
	out.append(ObjectTool.new(LevelData.ObjectType.HOMING_TURRET, 2315, Snap.HALF))
	out.append(ObjectTool.new(LevelData.ObjectType.ROTATING_TURRET, 2316, Snap.HALF, Turn.EIGHTH))
	out.append(DroneTool.new(LevelData.ObjectType.ZAP_DRONE, 2317))
	out.append(DroneTool.new(LevelData.ObjectType.ZAP_DRONE_CHASER, 2318))
	out.append(DroneTool.new(LevelData.ObjectType.LASER_DRONE, 2319))
	out.append(DroneTool.new(LevelData.ObjectType.CHAIN_GUN_DRONE, 2320))
	out.append(DroneTool.new(LevelData.ObjectType.FORCE_FIELD_DRONE, 2321))
	out.append(ObjectTool.new(LevelData.ObjectType.NORMAL_DOOR, 2322, Snap.TILE, Turn.QUARTER))
	out.append(ObjectTool.new(LevelData.ObjectType.LASER_DOOR, 2323, Snap.TILE, Turn.QUARTER))
	out.append(SwitchTool.new(LevelData.ObjectType.LOCKED_DOOR, 2324, true))
	out.append(SwitchTool.new(LevelData.ObjectType.TRAP_DOOR, 2325, true))
	return out


class Tool:
	var text_id: int
	var snap := Snap.TILE
	var options: Array = []  # [desenho, texto (id ou pronto), valor]
	var option := 0

	## Aperto do botao de colocar.
	func use(_level: LevelData, _history: LevelHistory, _at: Vector2) -> Result:
		return Result.NOTHING

	## O cursor andou, ou o tempo passou, com o botao de colocar apertado.
	func drag(_level: LevelData, _history: LevelHistory, _at: Vector2) -> Result:
		return Result.NOTHING

	## Botao de tirar.
	func erase(level: LevelData, history: LevelHistory, at: Vector2) -> Result:
		var spot := EditorTools.snap_to(at, snap)
		var change := LevelHistory.Change.new(level)
		change.removed = EditorTools.objects_in(level, Rect2(spot, Vector2.ZERO).grow(MARGIN))
		return Result.DONE if history.apply(level, change) else Result.NOTHING

	## Como `drag`, com o botao de tirar.
	func drag_erase(_level: LevelData, _history: LevelHistory, _at: Vector2) -> Result:
		return Result.NOTHING

	## Continua agindo enquanto o botao estiver apertado?
	func paints() -> bool:
		return false

	## Marca uma area, de um canto a outro?
	func marks_area() -> bool:
		return false

	func can_turn() -> bool:
		return false

	## `way`: 1 gira no sentido do relogio, -1 no outro.
	func turn(_way: int) -> void:
		pass

	## Larga o que estava pela metade.
	func reset() -> void:
		pass

	## Texto do botao de colocar, na barra de ajuda.
	func action_id() -> int:
		return 10037

	func can_erase() -> bool:
		return true

	## O que apareceria se o botao fosse apertado agora.
	func ghosts(_at: Vector2) -> Array[LevelData.LevelObject]:
		return []

	## A fase como ficaria com a ferramenta de area, ou null.
	func preview(_level: LevelData, _at: Vector2) -> LevelData:
		return null

	## Area marcada, em tiles; vazia se nao houver.
	func frame(_level: LevelData, _at: Vector2) -> Rect2i:
		return Rect2i()

	func _put(level: LevelData, history: LevelHistory, object: LevelData.LevelObject) -> Result:
		if not EditorTools.fits(level, object.type):
			return Result.FULL
		var change := LevelHistory.Change.new(level)
		change.added = [object]
		history.apply(level, change)
		return Result.DONE


class TileTool extends Tool:
	var shape: int
	var angle := 0

	func _init(new_shape: int) -> void:
		shape = new_shape
		text_id = 2306

	func tile() -> int:
		return shape | angle << 4

	func use(level: LevelData, history: LevelHistory, at: Vector2) -> Result:
		return _paint(level, history, at, tile())

	func drag(level: LevelData, history: LevelHistory, at: Vector2) -> Result:
		return _paint(level, history, at, tile())

	func erase(level: LevelData, history: LevelHistory, at: Vector2) -> Result:
		return _paint(level, history, at, 0)

	func drag_erase(level: LevelData, history: LevelHistory, at: Vector2) -> Result:
		return _paint(level, history, at, 0)

	func paints() -> bool:
		return true

	func can_turn() -> bool:
		return true

	func turn(way: int) -> void:
		angle = posmod(angle + way, 4)

	func _paint(level: LevelData, history: LevelHistory, at: Vector2, tile_value: int) -> Result:
		var change := LevelHistory.Change.new(level)
		change.set_tile(int(at.x), int(at.y), tile_value)
		return Result.DONE if history.apply(level, change) else Result.NOTHING


class ObjectTool extends Tool:
	var type: int
	var steps := 0  # oitavos de volta, no sentido do relogio a partir de cima
	var _turn: Turn
	var _paints: bool  # continua colocando enquanto o botao estiver apertado

	func _init(new_type: int, new_text: int, new_snap: Snap, new_turn := Turn.NONE, paints := false) -> void:
		type = new_type
		text_id = new_text
		snap = new_snap
		_turn = new_turn
		_paints = paints
		if type == LevelData.ObjectType.LASER_DOOR:
			for phase in range(0, 120, 15):
				options.append(["ToolOption_Phase%d" % phase, 2500, phase])
		elif type == LevelData.ObjectType.ROTATING_TURRET:
			options = [["ToolOption_Clockwise", 2501, 0], ["ToolOption_CounterClockwise", 2502, 1]]

	func use(level: LevelData, history: LevelHistory, at: Vector2) -> Result:
		var object := _object(at)
		for other in level.objects:  # 0x821C1488
			if other.type == type and other.position.distance_to(object.position) < SAME_PLACE:
				return Result.NOTHING
		return _put(level, history, object)

	func drag(level: LevelData, history: LevelHistory, at: Vector2) -> Result:
		return use(level, history, at) if _paints else Result.NOTHING

	func paints() -> bool:
		return _paints

	func can_turn() -> bool:
		return _turn != Turn.NONE

	func turn(way: int) -> void:
		steps = posmod(steps + way * _turn, 8)

	func ghosts(at: Vector2) -> Array[LevelData.LevelObject]:
		return [_object(at)]

	func _object(at: Vector2) -> LevelData.LevelObject:
		return LevelData.LevelObject.make(type, EditorTools.snap_to(at, snap),
				Vector2.from_angle(PI * 0.5 - steps * PI * 0.25), options[option][2] if not options.is_empty() else 0)


class DroneTool extends Tool:
	const NAMES := ["DroneSurfaceFollowCW", "DroneSurfaceFollowCCW", "WanderCW", "WanderCCW", "WanderCW_Alternating",
		"WanderCCW_Alternating"]
	var type: int
	var direction := 1

	func _init(new_type: int, new_text: int) -> void:
		type = new_type
		text_id = new_text
		for i in NAMES.size():
			options.append(["ToolOption_" + NAMES[i], 2503 + i, i])
		option = 2

	func use(level: LevelData, history: LevelHistory, at: Vector2) -> Result:
		return _put(level, history, ghosts(at)[0])

	func can_turn() -> bool:
		return true

	func turn(way: int) -> void:
		direction = posmod(direction + way, 4)

	func ghosts(at: Vector2) -> Array[LevelData.LevelObject]:
		var spot := EditorTools.snap_to(at, snap)
		return [LevelData.LevelObject.make(type, spot, spot, direction << 4 | option)]


## Objeto e depois o interruptor dele.
class SwitchTool extends Tool:
	var type: int
	var side := 1
	var _turns: bool
	var _placed := Vector2.INF  # onde o objeto ficou, enquanto se escolhe o interruptor

	func _init(new_type: int, new_text: int, turns: bool) -> void:
		type = new_type
		text_id = new_text
		_turns = turns

	func use(level: LevelData, history: LevelHistory, at: Vector2) -> Result:
		if not _placed.is_finite():
			_placed = EditorTools.snap_to(at, snap)
			snap = Snap.HALF
			return Result.DONE
		var object := ghosts(at)[0]
		reset()
		return _put(level, history, object)

	func erase(level: LevelData, history: LevelHistory, at: Vector2) -> Result:
		if _placed.is_finite():
			reset()
			return Result.NOTHING
		return super(level, history, at)

	func can_turn() -> bool:
		return _turns and not _placed.is_finite()

	func turn(way: int) -> void:
		side = posmod(side + way, 4)

	func reset() -> void:
		_placed = Vector2.INF
		snap = Snap.TILE

	func ghosts(at: Vector2) -> Array[LevelData.LevelObject]:
		var spot := EditorTools.snap_to(at, snap)
		return [LevelData.LevelObject.make(type, _placed if _placed.is_finite() else spot, spot,
				side << 4)]


## Limpa ou enche a area entre dois cantos.
class AreaTool extends Tool:
	var _fills: bool
	var _corner := Vector2.INF

	func _init(new_text: int, fills: bool) -> void:
		text_id = new_text
		_fills = fills

	func use(level: LevelData, history: LevelHistory, at: Vector2) -> Result:
		if not _corner.is_finite():
			_corner = at
			return Result.DONE
		history.apply(level, _change(level, at))
		reset()
		return Result.DONE

	func erase(_level: LevelData, _history: LevelHistory, _at: Vector2) -> Result:
		reset()
		return Result.NOTHING

	func marks_area() -> bool:
		return true

	func reset() -> void:
		_corner = Vector2.INF

	func can_erase() -> bool:
		return _corner.is_finite()

	func action_id() -> int:
		return 10047 if _corner.is_finite() else 10046

	func frame(level: LevelData, at: Vector2) -> Rect2i:
		return _area(level, _corner, at) if _corner.is_finite() else Rect2i()

	func preview(level: LevelData, at: Vector2) -> LevelData:
		if not _corner.is_finite():
			return null
		var out := level.copy()
		_change(out, at).run(out)
		return out

	func _change(level: LevelData, at: Vector2) -> LevelHistory.Change:
		var change := LevelHistory.Change.new(level)
		_wipe(level, change, _area(level, _corner, at), 1 if _fills else 0)
		return change

	## Tiles entre os dois cantos, sem a borda da fase.
	static func _area(level: LevelData, from: Vector2, to: Vector2) -> Rect2i:
		var low := Vector2i(from.min(to).floor()).max(Vector2i.ONE)
		var high := (Vector2i(from.max(to).floor()) + Vector2i.ONE).min(Vector2i(level.width - 1, level.height - 1))
		return Rect2i(low, (high - low).max(Vector2i.ONE))

	static func _wipe(level: LevelData, change: LevelHistory.Change, area: Rect2i, tile: int) -> void:
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				change.set_tile(x, y, tile)
		for object in EditorTools.objects_in(level, Rect2(area).grow(MARGIN)):
			if object not in change.removed:
				change.removed.append(object)


## Copia ou leva uma area para outro lugar. Copiar pode ser repetido.
class PasteTool extends AreaTool:
	var _moves: bool
	var _source := Rect2i()
	var _tiles: PackedByteArray
	var _objects: Array[LevelData.LevelObject] = []

	func _init(new_text: int, moves: bool) -> void:
		super(new_text, false)
		_moves = moves

	func use(level: LevelData, history: LevelHistory, at: Vector2) -> Result:
		if not _corner.is_finite():
			_corner = at
		elif not _source.has_area():
			_take(level, _area(level, _corner, at))
		else:
			history.apply(level, _change(level, at))
			if _moves:
				reset()
		return Result.DONE

	func marks_area() -> bool:
		return not _source.has_area()

	func reset() -> void:
		super()
		_source = Rect2i()

	func action_id() -> int:
		if _source.has_area():
			return 10049 if _moves else 10048
		return super()

	func frame(level: LevelData, at: Vector2) -> Rect2i:
		return Rect2i(_target(level, at), _source.size) if _source.has_area() else super(level, at)

	func preview(level: LevelData, at: Vector2) -> LevelData:
		return super(level, at) if _source.has_area() else null

	func _take(level: LevelData, area: Rect2i) -> void:
		_source = area
		_tiles.clear()
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				_tiles.append(level.tile_at(x, y))
		_objects.clear()
		for object in EditorTools.objects_in(level, Rect2(area).grow(MARGIN)):
			_objects.append(object.copy())

	func _change(level: LevelData, at: Vector2) -> LevelHistory.Change:
		var change := LevelHistory.Change.new(level)
		var target := _target(level, at)
		if _moves:
			_wipe(level, change, _source, 0)
		_wipe(level, change, Rect2i(target, _source.size), 0)
		for i in _tiles.size():
			var spot := target + Vector2i(i % _source.size.x, floori(float(i) / _source.size.x))
			change.set_tile(spot.x, spot.y, _tiles[i])
		for object in _objects:
			var moved := _shifted(object, Vector2(target - _source.position))
			if _is_inside(level, moved) and EditorTools.fits(_without(level, change), moved.type):
				change.added.append(moved)
		return change

	func _shifted(object: LevelData.LevelObject, by: Vector2) -> LevelData.LevelObject:
		var out := object.copy()
		out.position += by
		if out.has_switch() or object.extra == object.position:  # nos drones, `extra` repete o lugar
			out.extra += by
		return out

	static func _is_inside(level: LevelData, object: LevelData.LevelObject) -> bool:
		var area := Rect2(1, 1, level.width - 2, level.height - 2)
		return EditorTools._touches(area, object.position) \
				and (not object.has_switch() or EditorTools._touches(area, object.extra))

	## A fase com o que a mudanca ja tirou e pos.
	static func _without(level: LevelData, change: LevelHistory.Change) -> LevelData:
		var out := LevelData.empty(level.width, level.height)
		for object in level.objects:
			if object not in change.removed:
				out.objects.append(object)
		out.objects.append_array(change.added)
		return out

	## Canto de baixo a esquerda da copia, com o cursor no meio dela (0x822353B0).
	func _target(level: LevelData, at: Vector2) -> Vector2i:
		var corner := Vector2i((at + Vector2(Vector2i.ONE - _source.size) * 0.5).floor())
		return corner.min(Vector2i(level.width - 1, level.height - 1) - _source.size).max(Vector2i.ONE)
