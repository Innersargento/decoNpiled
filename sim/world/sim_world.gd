class_name SimWorld
extends RefCounted
## Colisao com o cenario: tiles e portas. Versao das funcoes 0x821AD508, 0x821ACF80 e 0x8218C4D0.

const NO_HIT := INF
const MAX_RAY := 60.0
## Lados: 0 cima, 1 direita, 2 baixo, 3 esquerda.
const DIRS: Array[Vector2] = [Vector2.UP * -1.0, Vector2.RIGHT, Vector2.DOWN * -1.0, Vector2.LEFT]


class Contact:
	var normal: Vector2
	var depth: float


class DoorEdges:
	var cell: Vector2i
	var side: int
	var closed := true:
		set(value):
			closed = value
			if native != null:
				native.set_closed(index, value)
	var native: RefCounted
	var index := 0  # na biblioteca em C++
	var edges: Array[TileShapes.Edge] = []


var level: LevelData
var edges: Array[TileShapes.Edge]
var doors: Array[DoorEdges] = []
var native := Native.create(&"NativeWorld")  # as mesmas contas em C++, ou null
var _cells: Array[Array] = []  # celula -> arestas que passam por ela


func _init(new_level: LevelData) -> void:
	level = new_level
	edges = TileShapes.build_edges(level)
	if native != null:
		var points := PackedVector2Array()
		for edge in edges:
			points.append(edge.start)
			points.append(edge.end)
		native.setup(level.width, level.height, points)
		return
	_cells.resize(level.width * level.height)
	for i in _cells.size():
		_cells[i] = []
	for edge in edges:
		var low := edge.start.min(edge.end) - Vector2.ONE * 0.001
		var high := edge.start.max(edge.end) + Vector2.ONE * 0.001
		for y in range(maxi(floori(low.y), 0), mini(floori(high.y), level.height - 1) + 1):
			for x in range(maxi(floori(low.x), 0), mini(floori(high.x), level.width - 1) + 1):
				_cells[y * level.width + x].append(edge)


func add_door(cell: Vector2i, side: int) -> DoorEdges:
	var door := DoorEdges.new()
	door.cell = cell
	door.side = side
	var center := Vector2(cell) + Vector2.ONE * 0.5 + DIRS[side] * 0.5
	var half := DIRS[side].orthogonal() * 0.5
	door.edges = [TileShapes.Edge.new(center - half, center + half),
			TileShapes.Edge.new(center + half, center - half)]
	if native != null:
		door.index = native.add_door(PackedVector2Array([center - half, center + half, center + half, center - half]))
		door.native = native
	doors.append(door)
	return door


## Contato mais fundo do circulo com o cenario, ou null.
func deepest_contact(pos: Vector2, radius: float, velocity: Vector2) -> Contact:
	if native != null:
		if not native.deepest_contact(pos, radius, velocity):
			return null
		var contact := Contact.new()
		contact.normal = native.contact_normal()
		contact.depth = native.contact_depth()
		return contact
	var best: Contact = null
	var x0 := clampi(floori(pos.x - radius), 0, level.width - 1)
	var x1 := clampi(floori(pos.x + radius), 0, level.width - 1)
	var y0 := clampi(floori(pos.y - radius), 0, level.height - 1)
	var y1 := clampi(floori(pos.y + radius), 0, level.height - 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			for edge: TileShapes.Edge in _cells[y * level.width + x]:
				best = _deeper(best, edge, pos, radius, velocity)
	for door in doors:
		if door.closed:
			for edge in door.edges:
				best = _deeper(best, edge, pos, radius, velocity)
	return best


## Normal da primeira parede entre os dois pontos; zero se o caminho estiver livre.
func hit_normal(from: Vector2, to: Vector2) -> Vector2:
	if native != null:
		return native.hit_normal(from, to)
	var length := from.distance_to(to)
	if length <= 0.0:
		return Vector2.ZERO
	var dir := (to - from) / length
	var best := NO_HIT
	var normal := Vector2.ZERO
	var near: Array[TileShapes.Edge] = []
	var low := from.min(to).floor().max(Vector2.ZERO)
	var high := from.max(to).floor().min(Vector2(level.width - 1, level.height - 1))
	for y in range(int(low.y), int(high.y) + 1):
		for x in range(int(low.x), int(high.x) + 1):
			near.append_array(_cells[y * level.width + x])
	for door in doors:
		if door.closed:
			near.append_array(door.edges)
	for edge in near:
		var distance := _ray_edge(edge, from, dir, length, false)
		if distance < best:
			best = distance
			normal = edge.normal
	return normal


## Distancia ate a parede a partir de `from`; NO_HIT se nada bloquear.
func ray(from: Vector2, dir: Vector2, max_length := MAX_RAY, two_sided := false) -> float:
	if native != null:
		return native.ray(from, dir, max_length, two_sided)
	var best := NO_HIT
	for door in doors:
		if door.closed:
			for edge in door.edges:
				best = minf(best, _ray_edge(edge, from, dir, max_length, two_sided))
	# Percorre so as celulas atravessadas pelo raio.
	var cell := Vector2i(from.floor())
	var step := Vector2i(1 if dir.x > 0.0 else -1, 1 if dir.y > 0.0 else -1)
	var next := Vector2(INF, INF)
	var delta := Vector2(INF, INF)
	if absf(dir.x) > 1e-7:
		next.x = (cell.x + (1 if step.x > 0 else 0) - from.x) / dir.x
		delta.x = absf(1.0 / dir.x)
	if absf(dir.y) > 1e-7:
		next.y = (cell.y + (1 if step.y > 0 else 0) - from.y) / dir.y
		delta.y = absf(1.0 / dir.y)
	var travelled := 0.0
	while travelled <= max_length and travelled <= best:
		if cell.x < 0 or cell.y < 0 or cell.x >= level.width or cell.y >= level.height:
			break
		for edge: TileShapes.Edge in _cells[cell.y * level.width + cell.x]:
			best = minf(best, _ray_edge(edge, from, dir, max_length, two_sided))
		if next.x < next.y:
			travelled = next.x
			next.x += delta.x
			cell.x += step.x
		else:
			travelled = next.y
			next.y += delta.y
			cell.y += step.y
	return best


## Verdadeiro se nenhuma parede ou porta corta o segmento.
func is_clear(from: Vector2, to: Vector2) -> bool:
	var length := from.distance_to(to)
	return length < 1e-6 or ray(from, (to - from) / length, length, true) == NO_HIT


## Drones e guardas: da para sair da celula por este lado? (0x8218C778)
func is_passable(cell: Vector2i, side: int) -> bool:
	var next := cell + Vector2i(DIRS[side])
	if level.tile_at(next.x, next.y) & 0xF != 0:
		return false
	for door in doors:
		if door.closed and ((door.cell == cell and door.side == side) \
				or (door.cell == next and door.side == (side + 2) % 4)):
			return false
	return true


func _deeper(best: Contact, edge: TileShapes.Edge, pos: Vector2, radius: float,
		velocity: Vector2) -> Contact:
	var normal := edge.normal
	var offset := pos - edge.start
	var side := normal.dot(offset)
	if side <= 0.0 or side >= radius or velocity.dot(normal) >= 0.0:
		return best
	# Mesma ordem de contas do original: o sinal do ruido de arredondamento decide a folga na parede.
	var span := edge.end - edge.start
	var push := pos - (edge.start + span * clampf(span.dot(offset) / span.dot(span), 0.0, 1.0))
	var distance := push.length()
	if distance >= radius or (best != null and radius - distance <= best.depth):
		return best
	push = push / distance if distance > 0.0 else normal
	if velocity.dot(push) >= 0.0:
		return best
	var contact := Contact.new()
	contact.normal = push
	contact.depth = radius - distance
	return contact


func _ray_edge(edge: TileShapes.Edge, from: Vector2, dir: Vector2, max_length: float,
		two_sided: bool) -> float:
	var approach := edge.normal.dot(dir)
	var side := edge.normal.dot(from - edge.start)
	if approach >= 0.0 or side < 0.0:
		if not two_sided or approach <= 0.0 or side > 0.0:
			return NO_HIT
	var distance := -side / approach
	if distance > max_length:
		return NO_HIT
	var along := edge.dir.dot(from + dir * distance - edge.start)
	return distance if along >= 0.0 and along <= edge.length else NO_HIT
