class_name TileShapes
extends RefCounted
## Contorno solido dos 15 formatos de tile (0x8218C048) e juncao das arestas da fase.
## Coordenadas dentro do tile, Y para cima, em sentido horario: a normal aponta para fora.

const CURVE_STEPS := 16
const _OUTLINES := {
	1: [[0, 1], [1, 1], [1, 0], [0, 0]],
	2: [[0, 1], [.5, 1], [.5, 0], [0, 0]],
	3: [[0, 1], [1, 0], [0, 0]],
	4: [[0, 1], [.5, 0], [0, 0]],
	5: [[0, 1], [.5, 1], [1, 0], [0, 0]],
	6: [[0, .5], [1, 0], [0, 0]],
	7: [[0, 1], [1, .5], [1, 0], [0, 0]],
	10: [[0, .5], [.5, 0], [0, 0]],
	11: [[0, 1], [.5, 1], [1, .5], [1, 0], [0, 0]],
	12: [[0, .5], [.5, .5], [.5, 0], [0, 0]],
	13: [[0, 1], [.5, 1], [.5, .5], [1, .5], [1, 0], [0, 0]],
	14: [[.5, 1], [1, 0], [0, 0]],
	15: [[.5, .5], [1, 0], [0, 0]],
}


class Edge:
	var start: Vector2
	var end: Vector2
	var dir: Vector2
	var length: float
	var normal: Vector2

	func _init(from: Vector2, to: Vector2) -> void:
		start = from
		end = to
		length = from.distance_to(to)
		dir = (to - from) / length
		normal = Vector2(-dir.y, dir.x)


static func outline(shape: int, rotation: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	if shape == 8 or shape == 9:
		for i in CURVE_STEPS + 1:
			var angle := PI * 0.5 * i / CURVE_STEPS
			points.append(Vector2(1.0 - cos(angle), 1.0 - sin(angle)) if shape == 8 \
					else Vector2(sin(angle), cos(angle)))
		points[0] = Vector2(0, 1)
		points[CURVE_STEPS] = Vector2(1, 0)
		points.append(Vector2.ZERO)
	else:
		for p: Array in _OUTLINES.get(shape, []):
			points.append(Vector2(p[0], p[1]))
	for i in points.size():
		var p := points[i]
		match rotation:
			1: points[i] = Vector2(p.y, 1.0 - p.x)
			2: points[i] = Vector2(1.0 - p.x, 1.0 - p.y)
			3: points[i] = Vector2(1.0 - p.y, p.x)
	return points


## Arestas de toda a fase: some a parede entre tiles vizinhos e emenda trechos alinhados.
static func build_edges(level: LevelData) -> Array[Edge]:
	var straight := {}  # Vector4(inicio, fim) -> true, em trechos de meio tile
	var curved: Array[Edge] = []
	for y in level.height:
		for x in level.width:
			var tile := level.tile_at(x, y)
			var shape := tile & 0xF
			var points := outline(shape, (tile >> 4) & 3)
			var origin := Vector2(x, y)
			for i in points.size():
				var a := points[i] + origin
				var b := points[(i + 1) % points.size()] + origin
				if (shape == 8 or shape == 9) and i < CURVE_STEPS:
					curved.append(Edge.new(a, b))
					continue
				var pieces := 1
				if a.x == b.x or a.y == b.y:
					pieces = roundi(a.distance_to(b) * 2.0)
				for k in pieces:
					var p := a.lerp(b, float(k) / pieces)
					var q := a.lerp(b, float(k + 1) / pieces)
					if not straight.erase(Vector4(q.x, q.y, p.x, p.y)):
						straight[Vector4(p.x, p.y, q.x, q.y)] = true
	var out := _merge(straight)
	out.append_array(curved)
	return out


static func _merge(pieces: Dictionary) -> Array[Edge]:
	var by_start := {}  # [inicio, direcao] -> trecho
	var by_end := {}
	for piece: Vector4 in pieces:
		var a := Vector2(piece.x, piece.y)
		var b := Vector2(piece.z, piece.w)
		var dir := ((b - a).normalized() * 1024.0).round()
		by_start[[a, dir]] = b
		by_end[[b, dir]] = a
	var out: Array[Edge] = []
	for key: Array in by_start:
		if by_end.has(key):
			continue  # nao e o comeco de uma sequencia
		var end: Vector2 = by_start[key]
		while by_start.has([end, key[1]]):
			end = by_start[[end, key[1]]]
		out.append(Edge.new(key[0], end))
	return out
