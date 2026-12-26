class_name Character
extends RefCounted
## Personagem animado (.nchar): esqueleto, animacoes por quadros-chave e formas presas aos ossos.
## Formato lido de 0x821EDC38; montagem dos ossos de 0x821F1440. Ver docs/formato-nchar.md.

enum Mode { ONCE, LOOP, DRIVEN }

const MAGIC := 0x43484152  # "CHAR"
const COLOR_SLOTS: Array[int] = [0xFFFF0000, 0xFF00FF00, 0xFF0000FF]  # trocadas pelas do traje


class BoneKey:
	var time: float
	var length: float
	var angle: float
	var layer: int
	var alpha := 1.0
	var scale := Vector2.ONE


class Clip:
	var mode: Mode
	var speed: float
	var duration := 0.0
	var tracks: Array[Array] = []  # um vetor de BoneKey por osso


class Shape:
	var transform: Transform2D
	var bone: int
	var scale_x: bool
	var scale_y: bool
	var texture: Texture2D
	var points := PackedVector2Array()  # so nos poligonos: 3 por face
	var indices := PackedInt32Array()
	var area: Rect2  # dos pontos
	var painted := PackedColorArray()  # cores dos vertices no ultimo desenho
	var painted_with: Array = []  # o que elas usaram
	var colors: Array[int] = []  # uma por face


class Pose:
	var transform: Transform2D
	var length: float
	var alpha: float
	var scale: Vector2
	var layer: int  # marcas da fisica; ver NinjaBody

	## Copia levada para a posicao `base`.
	func moved(base: Transform2D) -> Pose:
		var out := Pose.new()
		out.transform = base * transform
		out.length = length
		out.alpha = alpha
		out.scale = scale
		out.layer = layer
		return out


var parents: PackedInt32Array
var animations: Dictionary = {}
var shapes: Array[Shape] = []  # na ordem de desenho
var _still: Dictionary = {}  # poses paradas ou no primeiro instante, reaproveitadas


static func parse(bytes: PackedByteArray, load_texture: Callable) -> Character:
	var s := StreamPeerBuffer.new()
	s.data_array = bytes
	s.big_endian = true
	if bytes.size() < 12 or s.get_u32() != MAGIC:
		push_error("Personagem invalido")
		return null
	var version := s.get_32()
	if version > 3:
		push_error("Personagem de versao %d" % version)
		return null
	var out := Character.new()
	for i in s.get_32():
		out.parents.append(s.get_32())
		_text(s)
		for child in s.get_32():
			s.get_32()
	for i in s.get_32():  # pose de repouso
		s.get_float()
		s.get_float()
	for i in s.get_32():
		var anim_name := _text(s)
		out.animations[anim_name] = _read_animation(s, version)
	for i in s.get_32():
		out.shapes.append(_read_shape(s, load_texture))
	out._sort_shapes()
	return out


## Duracao em segundos ja contando a velocidade; 0 se a animacao e parada.
func duration(anim_name: String) -> float:
	var anim: Clip = animations.get(anim_name)
	return anim.duration / anim.speed if anim != null and anim.speed > 0.0 else 0.0


## `value`: segundos desde o inicio ou, nas animacoes comandadas, o valor de 0 a 1.
func pose(anim_name: String, value := 0.0) -> Array[Pose]:
	var anim: Clip = animations.get(anim_name)
	if anim == null:
		anim_name = animations.keys()[0]
		anim = animations[anim_name]
	var time := value * anim.speed
	match anim.mode:
		Mode.ONCE:
			time = clampf(time, 0.0, anim.duration)
		Mode.LOOP:
			time = fposmod(time, anim.duration) if anim.duration > 0.0 else 0.0
		Mode.DRIVEN:
			time = clampf(time, 0.0, 1.0) * anim.duration
	return pose_at(anim_name, time)


## Pose num instante da propria animacao, sem velocidade nem repeticao.
func pose_at(anim_name: String, time: float) -> Array[Pose]:
	var anim: Clip = animations[anim_name]
	var still := anim.duration <= 0.0 or time == 0.0
	if still and _still.has(anim_name):
		return _still[anim_name]
	var out: Array[Pose] = []
	for i in parents.size():
		var p := _sample(anim.tracks[i], time)
		var turn := p.transform.get_rotation()
		if parents[i] < 0:
			p.transform = Transform2D.IDENTITY
			p.layer = 0  # a raiz nunca tem fisica
		else:
			var parent := out[parents[i]]
			p.transform = parent.transform * Transform2D(turn, Vector2(parent.length, 0.0))
		out.append(p)
	if still:
		_still[anim_name] = out
	return out


## Retangulo que cobre as formas na pose dada.
func bounds(base: Transform2D, poses: Array[Pose]) -> Rect2:
	var out := Rect2()
	for shape in shapes:
		var pose_now := poses[shape.bone]
		if pose_now.alpha <= 0.0 or (shape.points.is_empty() and shape.texture == null):
			continue
		var area := shape.area if shape.texture == null else Rect2(-0.5, -0.5, 1, 1)
		var size := Vector2(pose_now.scale.x if shape.scale_x else 1.0, pose_now.scale.y if shape.scale_y else 1.0)
		var rect := base * pose_now.transform * shape.transform * (Transform2D(0.0, size, 0.0, Vector2.ZERO) * area)
		out = out.merge(rect) if out.has_area() else rect
	return out


func draw(canvas: CanvasItem, base: Transform2D, poses: Array[Pose], colors: Array[Color] = [],
		tint := Color.WHITE) -> void:
	for shape in shapes:
		var p := poses[shape.bone]
		var alpha := p.alpha * tint.a
		if alpha <= 0.0:
			continue
		var size := Vector2(p.scale.x if shape.scale_x else 1.0, p.scale.y if shape.scale_y else 1.0)
		var matrix := base * p.transform * shape.transform * Transform2D(0.0, size, 0.0, Vector2.ZERO)
		canvas.draw_set_transform_matrix(matrix)
		if shape.texture != null:
			canvas.draw_texture_rect(shape.texture, Rect2(-0.5, -0.5, 1, 1), false, Color(tint, alpha))
		elif not shape.points.is_empty():
			var paint := [alpha, colors]
			if shape.painted_with != paint:
				shape.painted_with = [alpha, colors.duplicate()]
				shape.painted = _paint(shape, colors, alpha)
			RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), shape.indices, shape.points,
					shape.painted)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


static func _paint(shape: Shape, colors: Array[Color], alpha: float) -> PackedColorArray:
	var out := PackedColorArray()
	for face in shape.colors:
		var slot := COLOR_SLOTS.find(face)
		var color := colors[slot] if slot >= 0 and slot < colors.size() else _argb(face)
		color.a *= alpha
		for k in 3:
			out.append(color)
	return out


## Camada maior fica atras; dentro da camada, a primeira forma do arquivo fica na frente.
func _sort_shapes() -> void:
	var first: Clip = animations.values()[0]
	var order := range(shapes.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var layer_a: int = first.tracks[shapes[a].bone][0].layer
		var layer_b: int = first.tracks[shapes[b].bone][0].layer
		return layer_a > layer_b if layer_a != layer_b else a > b)
	var sorted: Array[Shape] = []
	for i: int in order:
		sorted.append(shapes[i])
	shapes = sorted


static func _sample(track: Array, time: float) -> Pose:
	var out := Pose.new()
	var a: BoneKey = track[0]
	var b := a
	for key: BoneKey in track:
		b = key
		if key.time >= time:
			break
		a = key
	var t := clampf((time - a.time) / (b.time - a.time), 0.0, 1.0) if b.time > a.time else 0.0
	out.transform = Transform2D(lerp_angle(a.angle, b.angle, t), Vector2.ZERO)
	out.length = lerpf(a.length, b.length, t)
	out.layer = a.layer
	out.alpha = lerpf(a.alpha, b.alpha, t)
	out.scale = a.scale.lerp(b.scale, t)
	return out


static func _read_animation(s: StreamPeerBuffer, version: int) -> Clip:
	var anim := Clip.new()
	anim.mode = s.get_32() as Mode
	anim.speed = s.get_float()
	for track in s.get_32():
		var keys := []
		for i in s.get_32():
			var key := BoneKey.new()
			key.time = s.get_float()
			key.length = s.get_float()
			key.angle = s.get_float()
			key.layer = s.get_32()
			if version >= 2:
				key.alpha = s.get_float()
				key.scale = Vector2(s.get_float(), s.get_float())
			anim.duration = maxf(anim.duration, key.time)
			keys.append(key)
		anim.tracks.append(keys)
	if version >= 3:
		var events := s.get_32()
		assert(events == 0, "evento de animacao ainda nao conhecido")
	return anim


static func _read_shape(s: StreamPeerBuffer, load_texture: Callable) -> Shape:
	var shape := Shape.new()
	var is_polygon := s.get_32() == 1
	var m := PackedFloat32Array()
	for i in 6:
		m.append(s.get_float())
	var size := Vector2(s.get_float(), s.get_float())
	shape.transform = Transform2D(Vector2(m[0], m[2]), Vector2(m[1], m[3]), Vector2(m[4], m[5]))
	shape.bone = s.get_32()
	s.get_16()
	shape.scale_x = s.get_u8() != 0
	shape.scale_y = s.get_u8() != 0
	_text(s)
	if not is_polygon:
		size.y = -size.y  # a textura tem o topo em cima
		shape.transform *= Transform2D(0.0, size, 0.0, Vector2.ZERO)
		shape.texture = load_texture.call(_text(s))
		return shape
	shape.transform *= Transform2D(0.0, size, 0.0, Vector2.ZERO)
	var points := PackedVector2Array()
	for i in s.get_32():
		points.append(Vector2(s.get_float(), s.get_float()))
	for i in s.get_32():
		for k in 3:
			shape.points.append(points[s.get_32()])
		shape.colors.append(s.get_u32())
	shape.indices = PackedInt32Array(range(shape.points.size()))
	shape.area = Rect2(points[0], Vector2.ZERO)
	for point in points:
		shape.area = shape.area.expand(point)
	return shape


static func _text(s: StreamPeerBuffer) -> String:
	return (s.get_data(s.get_u8())[1] as PackedByteArray).get_string_from_ascii()


static func _argb(value: int) -> Color:
	return Color8((value >> 16) & 255, (value >> 8) & 255, value & 255, (value >> 24) & 255)
