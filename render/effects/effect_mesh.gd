class_name EffectMesh
extends RefCounted
## Quadrilateros de um efeito, separados pelo modo de mistura (0x8223C8A8).

## A camera dos efeitos fica sempre no centro do mundo, longe da fase (0x821D3D78).
const EYE := Vector3(0.0, 0.0, -100.0)


class Batch:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()


var batches: Array[Batch] = [Batch.new(), Batch.new()]
var _cells: Array[PackedFloat32Array]
static var _quad_indices := PackedInt32Array()


func _init(cells: Array[PackedFloat32Array]) -> void:
	_cells = cells


func clear() -> void:
	batches = [Batch.new(), Batch.new()]


## Cantos na ordem dos cantos do recorte da textura. `at`: instante, para recortes animados.
func quad(emitter: EffectFile.Emitter, at: float, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		color_ab: Color, color_cd: Color) -> void:
	var batch := batches[emitter.blend]
	batch.points.append(Vector2(a.x, a.y))
	batch.points.append(Vector2(b.x, b.y))
	batch.points.append(Vector2(c.x, c.y))
	batch.points.append(Vector2(d.x, d.y))
	batch.colors.append(color_ab)
	batch.colors.append(color_ab)
	batch.colors.append(color_cd)
	batch.colors.append(color_cd)
	batch.uvs.append_array(uvs_of(emitter, at))


## Chamar depois do ultimo quad. Os indices sao sempre os mesmos, entao ficam prontos.
func finish() -> void:
	for batch in batches:
		var count := batch.points.size() / 4
		while _quad_indices.size() < count * 6:
			var first := _quad_indices.size() / 6 * 4
			_quad_indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
		batch.indices = _quad_indices.slice(0, count * 6)


func uvs_of(emitter: EffectFile.Emitter, at: float) -> PackedVector2Array:
	var cell := _cells[emitter.cell]
	if cell[6] == 1.0:
		return _uvs(cell, at)
	if emitter.still_uvs.is_empty():
		emitter.still_uvs = _uvs(cell, at)
	return emitter.still_uvs


## 0x8225DA18 e 0x8225DBA0. Os recortes parados saem de cabeca para baixo; os animados, nao.
func _uvs(cell: PackedFloat32Array, at: float) -> PackedVector2Array:
	var center := Vector2(cell[0], cell[1])
	var half := Vector2(cell[2], cell[3])
	if cell[6] == 1.0:
		var columns := int(cell[4])
		var frame := mini(int(columns * cell[5] * at), int(columns * cell[5]) - 1)
		var piece := Vector2(half.x / columns, half.y / cell[5])
		var from := center - half + Vector2(frame % columns, frame / columns) * piece * 2.0
		var to := from + piece * 2.0
		return [from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)]
	return [center + Vector2(-half.x, half.y), center + half, center + Vector2(half.x, -half.y), center - half]


## Direcao na tela perpendicular a uma linha (cx, cy, cz) vista da camera.
static func side_of(point: Vector3, along: Vector3) -> Vector3:
	var side := (EYE - point).cross(along)
	return side.normalized() if side.length_squared() > 0.0 else Vector3.RIGHT
