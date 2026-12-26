class_name EffectFile
extends RefCounted
## Efeito visual original (.visfx): duas arvores de pontos, a de origem e a de alvo, com
## emissores presos neles. Formato em docs/efeitos.md (0x82241B18, 0x8225C750, 0x82252A98).

const SIGNATURE_BYTES := 39

enum Blend { ALPHA, ADD }


class Point:
	var kind: String  # ROOT, STAT (parado em relacao ao pai) ou AIMA (virado para o alvo)
	var local := Transform3D.IDENTITY
	var children: Array[Point] = []
	var emitters: Array[Emitter] = []


class Emitter:
	var kind: String
	var life: Vector2
	var color: Array[PackedVector2Array]
	var alpha: PackedVector2Array
	var cell: int
	var blend: int
	var endless := false  # so termina quando mandam parar
	var number := {}  # medidas proprias de cada tipo
	var curve := {}  # idem, variando com o tempo ou ao longo do raio
	var ramp: Ramp  # PART: cor e tamanho ao longo da vida, prontos para usar
	var still_uvs := PackedVector2Array()  # do recorte parado; preenchido no primeiro uso


## Cor e tamanho de 0 a 1, partidos nos pontos de todas as curvas: uma busca em vez de cinco.
class Ramp:
	var ends := PackedFloat32Array()  # fim de cada trecho
	var from_color := PackedColorArray()
	var to_color := PackedColorArray()
	var from_size := PackedFloat32Array()
	var to_size := PackedFloat32Array()

	func _init(color: Array[PackedVector2Array], alpha: PackedVector2Array, size: PackedVector2Array) -> void:
		var knots := {1.0: true}
		for curve: PackedVector2Array in [color[0], color[1], color[2], alpha, size]:
			for point in curve:
				if point.x > 0.0 and point.x < 1.0:
					knots[point.x] = true
		var times := knots.keys()
		times.sort()
		var start := 0.0
		for end: float in times:
			# O comeco sai do meio e do fim: uma curva pode saltar bem no ponto.
			var middle := (start + end) * 0.5
			var last := EffectFile.sample_color(color, end, EffectFile.sample(alpha, end))
			var half := EffectFile.sample_color(color, middle, EffectFile.sample(alpha, middle))
			ends.append(end)
			to_color.append(last)
			from_color.append(half * 2.0 - last)
			to_size.append(EffectFile.sample(size, end))
			from_size.append(EffectFile.sample(size, middle) * 2.0 - to_size[-1])
			start = end


var texture: Texture2D
var source: Point
var target: Point
var cells: Array[PackedFloat32Array] = []  # centro, metade do tamanho, colunas, linhas, modo

var _in := StreamPeerBuffer.new()
var _version: int


func _init(bytes: PackedByteArray, new_texture: Texture2D = null) -> void:
	texture = new_texture
	_in.data_array = bytes
	_in.big_endian = true
	_in.seek(SIGNATURE_BYTES)
	_version = _in.get_32()
	source = _read_point()
	target = _read_point()
	for i in _in.get_32():
		cells.append(PackedFloat32Array([_in.get_float(), _in.get_float(), _in.get_float(), _in.get_float(),
				_in.get_32(), _in.get_32(), _in.get_32()]))


func _read_point() -> Point:
	var point := Point.new()
	point.kind = _in.get_string(4)
	if point.kind == "STAT":
		var axes: Array[Vector3] = []
		for i in 4:
			axes.append(Vector3(_in.get_float(), _in.get_float(), _in.get_float()))
			_in.get_float()
		point.local = Transform3D(axes[0], axes[1], axes[2], axes[3])
	elif point.kind == "AIMA":
		_in.get_32()  # eixo virado para o alvo; sempre 0
	for i in _in.get_32():
		point.children.append(_read_point())
	for i in _in.get_32():
		point.emitters.append(_read_emitter())
	return point


func _read_emitter() -> Emitter:
	var e := Emitter.new()
	e.kind = _in.get_string(4)
	match e.kind:
		"PART":
			e.number.shape = _in.get_32()
			e.number.heading = _in.get_32()
			e.number.surface = _in.get_8() != 0
			e.number.radius = _in.get_float()
			e.number.size = Vector3(_in.get_float(), _in.get_float(), _in.get_float())
			e.number.cone = _in.get_float()
			e.curve.rate = _read_curve()
			e.curve.speed = _read_curve()
			e.number.speed_spread = _in.get_float()
			_read_curve()  # sem uso no codigo lido; vale 0 em todos os arquivos
			e.number.drag = _in.get_float()
			e.number.life = Vector2(_in.get_float(), _in.get_float())
			e.curve.color = _read_color()
			e.curve.alpha = _read_curve()
			e.number.streak = _in.get_8() != 0
			e.number.stretch = _in.get_float()
			e.curve.size = _read_curve()
			e.number.size_spread = _in.get_float() if _version >= 3 else 0.0
			_in.get_float()  # quanto herda da velocidade do ponto; 0 em todos os arquivos
			e.number.angle = Vector2(_in.get_float(), _in.get_float())  # valor e variacao
			e.number.spin = Vector2(_in.get_float(), _in.get_float())
			e.number.pull = _in.get_32()
			e.number.force = Vector3(_in.get_float(), _in.get_float(), _in.get_float())
			e.number.pull_force = _in.get_float()
			e.ramp = Ramp.new(e.curve.color, e.curve.alpha, e.curve.size)
		"BILL":
			e.curve.size = _read_curve()
			_in.get_32()  # plano em que fica; 0 = de frente, em todos os arquivos
		"BEAM", "LIGH":
			e.number.pieces = _in.get_32()
			e.curve.width = _read_curve()
			e.curve.color = _read_color()
			e.curve.alpha = _read_curve()
			if e.kind == "LIGH":
				e.number.jitter = _in.get_float()
		"RING":
			e.curve.radius = _read_curve()
			e.curve.width = _read_curve()
			e.number.pieces = _in.get_32()
		"TRAI":
			e.curve.size = _read_curve()
			e.number.pieces = _in.get_32()
			e.curve.alpha = _read_curve()
			e.curve.color = _read_color()
			e.curve.width = _read_curve()
		_:
			push_error("Emissor desconhecido: " + e.kind)
	e.life = Vector2(_in.get_float(), _in.get_float())
	e.color = _read_color()
	e.alpha = _read_curve()
	e.cell = _in.get_32()
	e.blend = _in.get_32()
	if _version >= 2:
		e.endless = _in.get_8() != 0
	return e


func _read_curve() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in _in.get_32():
		out.append(Vector2(_in.get_float(), _in.get_float()))
	return out


## Tres curvas: vermelho, verde e azul.
func _read_color() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
	for i in _in.get_32():
		var at := _in.get_float()
		for channel in out:
			channel.append(Vector2(at, _in.get_float()))
	return out


## Valor da curva em `at`, em linha reta entre os pontos (0x8224A920).
static func sample(curve: PackedVector2Array, at: float) -> float:
	if curve.is_empty():
		return 0.0
	if at < curve[0].x:
		return curve[0].y
	for i in range(1, curve.size()):
		if curve[i].x >= at:
			return lerpf(curve[i - 1].y, curve[i].y, inverse_lerp(curve[i - 1].x, curve[i].x, at))
	return curve[-1].y


static func sample_color(curves: Array[PackedVector2Array], at: float, alpha: float) -> Color:
	return Color(sample(curves[0], at), sample(curves[1], at), sample(curves[2], at), alpha)


## Area sob a curva entre dois instantes (0x822494D8): quantas particulas nascem.
static func area(curve: PackedVector2Array, from: float, to: float) -> float:
	var total := 0.0
	for i in range(1, curve.size()):
		var a := maxf(from, curve[i - 1].x)
		var b := minf(to, curve[i].x)
		if b > a:
			total += (sample(curve, a) + sample(curve, b)) * 0.5 * (b - a)
	return total
