class_name EffectEmitters
## Os seis tipos de emissor. Todos copiam a conta do original, na mesma ordem de sorteios.


static func create(data: EffectFile.Emitter) -> Base:
	match data.kind:
		"PART": return Particles.new(data)
		"BEAM": return Beam.new(data)
		"RING": return Ring.new(data)
		"LIGH": return Lightning.new(data)
		"TRAI": return Trail.new(data)
	return Billboard.new(data)


class Base:  # 0x822525D0
	var data: EffectFile.Emitter
	var time := 0.0
	var duration := 1.0
	var color := Color(0, 0, 0, 0)  # so vale depois do primeiro passo

	func _init(new_data: EffectFile.Emitter) -> void:
		data = new_data
		EffectRandom.unit()  # quadro inicial de recortes sorteados; nenhum arquivo usa
		duration = lerpf(data.life.x, data.life.y, EffectRandom.unit())

	func progress() -> float:
		return minf(time / duration, 1.0)

	func is_emitting() -> bool:
		return time < duration

	func tick(delta: float, _at: Transform3D, _other: Transform3D) -> bool:
		if not data.endless:
			time += delta
		color = EffectFile.sample_color(data.color, progress(), EffectFile.sample(data.alpha, progress()))
		return is_emitting()

	func draw(_mesh: EffectMesh, _at: Transform3D, _other: Transform3D) -> void:
		pass

	## Cor num ponto do comprimento, de 0 a 1.
	func _color_along(part: float) -> Color:
		return color * EffectFile.sample_color(data.curve.color, part, EffectFile.sample(data.curve.alpha, part))


class Billboard extends Base:  # 0x8224CE68
	func draw(mesh: EffectMesh, at: Transform3D, _other: Transform3D) -> void:
		var size := EffectFile.sample(data.curve.size, progress())
		var x := Vector3(size, 0.0, 0.0)
		var y := Vector3(0.0, size, 0.0)
		mesh.quad(data, progress(), at.origin - x - y, at.origin + x - y, at.origin + x + y,
				at.origin - x + y, color, color)


class Beam extends Base:  # 0x8224A190
	func draw(mesh: EffectMesh, at: Transform3D, other: Transform3D) -> void:
		var along := other.origin - at.origin
		var side := EffectMesh.side_of(at.origin, -along)
		var half := side * EffectFile.sample(data.curve.width, 0.0) * 0.5
		var a := at.origin + half
		var b := at.origin - half
		var tint := _color_along(0.0)
		for i in range(1, data.number.pieces + 1):
			var part: float = float(i) / data.number.pieces
			half = side * EffectFile.sample(data.curve.width, part) * 0.5
			var next_a := at.origin + along * part + half
			var next_b := at.origin + along * part - half
			var next_tint := _color_along(part)
			mesh.quad(data, progress(), next_a, next_b, b, a, next_tint, tint)
			a = next_a
			b = next_b
			tint = next_tint


class Ring extends Base:  # 0x82253DA0
	func draw(mesh: EffectMesh, at: Transform3D, _other: Transform3D) -> void:
		var radius := EffectFile.sample(data.curve.radius, progress())
		var width := EffectFile.sample(data.curve.width, progress())
		var inner := maxf(radius - width, 0.0)
		var outer := maxf(radius + width, 0.0)
		var last := at.basis.y
		for i in range(1, data.number.pieces + 1):
			var angle: float = TAU * i / data.number.pieces
			var next := at.basis.x * sin(angle) + at.basis.y * cos(angle)
			mesh.quad(data, progress(), at.origin + last * inner, at.origin + next * inner,
					at.origin + next * outer, at.origin + last * outer, color, color)
			last = next


class Lightning extends Base:  # 0x8224D9F8
	var _points := PackedVector3Array()

	func _init(new_data: EffectFile.Emitter) -> void:
		super(new_data)
		_points.resize(data.number.pieces)

	func draw(mesh: EffectMesh, at: Transform3D, other: Transform3D) -> void:
		_points[0] = at.origin
		_points[-1] = other.origin
		_bend(0, _points.size() - 1, data.number.jitter)
		var side := EffectMesh.side_of(_points[0], _points[0] - _points[1])
		var half := side * EffectFile.sample(data.curve.width, 0.0) * 0.5
		var a := _points[0] - half
		var b := _points[0] + half
		var tint := _color_along(0.0)
		for i in range(1, _points.size()):
			var part := float(i) / _points.size()
			side = EffectMesh.side_of(_points[i], _points[i - 1] - _points[i])
			half = side * EffectFile.sample(data.curve.width, part) * 0.5
			var next_tint := _color_along(part)
			mesh.quad(data, progress(), _points[i] - half, _points[i] + half, b, a, next_tint, tint)
			a = _points[i] - half
			b = _points[i] + half
			tint = next_tint

	## Desvia o meio de cada trecho, cada vez menos (0x8224D6F8).
	func _bend(from: int, to: int, amount: float) -> void:
		var middle := (from + to) >> 1
		while middle != from and middle != to:
			var x := EffectRandom.unit() - 0.5
			var y := EffectRandom.unit() - 0.5
			var z := EffectRandom.unit() - 0.5
			_points[middle] = (_points[from] + _points[to]) * 0.5 + Vector3(x, y, z) * amount
			amount *= 0.5
			_bend(from, middle, amount)
			from = middle
			middle = (from + to) >> 1


class Trail extends Base:  # 0x82254570, 0x82254710
	const MIN_STEP := 0.00001
	var _spots: Array[Array] = []  # [posicao, largura, cor], do mais novo ao mais antigo
	var _started := false

	func tick(delta: float, at: Transform3D, other: Transform3D) -> bool:
		super(delta, at, other)
		if not is_emitting():
			_spots.pop_back()
		elif _started:
			if _spots.size() >= data.number.pieces:
				_spots.pop_back()
			_spots.push_front([at.origin, EffectFile.sample(data.curve.size, progress()), color])
		_started = true
		return is_emitting() or not _spots.is_empty()

	func draw(mesh: EffectMesh, _at: Transform3D, _other: Transform3D) -> void:
		var count := _spots.size()
		if count <= 1:
			return
		var way: Vector3 = _spots[0][0] - _spots[1][0]
		var half := EffectMesh.side_of(_spots[0][0], way) * EffectFile.sample(data.curve.width, 0.0) * 0.5
		var a: Vector3 = _spots[0][0] - half
		var b: Vector3 = _spots[0][0] + half
		var tint := Color(0, 0, 0, 0)
		for i in range(1, count):
			var part := float(i) / count
			if not is_emitting():
				part = float(data.number.pieces - count + i) / data.number.pieces
			var spot: Vector3 = _spots[i][0]
			var step: Vector3 = _spots[i - 1][0] - spot
			if step.length_squared() > MIN_STEP:
				way = step
			half = EffectMesh.side_of(spot, way) * EffectFile.sample(data.curve.width, part) * _spots[i][1] * 0.5
			var next_tint: Color = _spots[i][2] * EffectFile.sample_color(data.curve.color, part,
					EffectFile.sample(data.curve.alpha, part))
			mesh.quad(data, progress(), spot - half, spot + half, b, a, next_tint, tint)
			a = spot - half
			b = spot + half
			tint = next_tint


class Particles extends Base:  # 0x82250050, 0x82250680
	class Particle:
		var pos: Vector3
		var velocity: Vector3
		var angle: float
		var spin: float
		var size: float
		var age := 0.0
		var life: float
		var color: Color

	var _live: Array[Particle] = []
	var _pending := 0.0  # fracao de particula que sobrou do passo anterior
	var _last_at: Transform3D

	func tick(delta: float, at: Transform3D, other: Transform3D) -> bool:
		_move(delta, at, other)
		if is_emitting():
			_emit(delta, at)
		super(delta, at, other)
		return is_emitting() or not _live.is_empty()

	func _move(delta: float, at: Transform3D, other: Transform3D) -> void:
		var pull: int = data.number.pull
		var drag: float = data.number.drag
		var force: Vector3 = data.number.force
		var i := 0
		while i < _live.size():
			var p := _live[i]
			p.age += delta
			if p.age > p.life:
				_live[i] = _live[-1]
				_live.pop_back()
				continue
			if pull == 1:
				force = _away(p.pos, other.origin)
			elif pull == 2:
				force = _away(p.pos, at.origin)
			p.velocity += (force - p.velocity * drag) * delta
			p.pos += p.velocity * delta
			p.angle += p.spin * delta
			i += 1

	func _away(pos: Vector3, center: Vector3) -> Vector3:
		var way := pos - center
		return (way.normalized() if way.length_squared() > 0.0 else Vector3.RIGHT) * data.number.pull_force

	func _emit(delta: float, at: Transform3D) -> void:
		var end := minf((time + delta) / duration, 1.0)
		var amount := EffectFile.area(data.curve.rate, time / duration, end) + _pending
		var count := int(amount)
		_pending = amount - count
		if time == 0.0:
			_last_at = at
		for i in count:
			_spawn(delta, at, float(i) / count)
		_last_at = at

	## `part`: em que altura do passo a particula nasce (0x8224FB48).
	## Ela copia a cor que o emissor tinha antes deste passo: as do primeiro saem invisiveis.
	func _spawn(delta: float, at: Transform3D, part: float) -> void:
		var start := _shape()
		var p := Particle.new()
		var way := (_last_at.basis * start[1]).lerp(at.basis * start[1], part).normalized()
		var speed := EffectFile.sample(data.curve.speed, minf((time + delta * part) / duration, 1.0))
		p.velocity = way * speed * (1.0 + EffectRandom.unit() * data.number.speed_spread * 0.01)
		p.angle = data.number.angle.x + EffectRandom.both() * data.number.angle.y
		p.spin = data.number.spin.x + EffectRandom.both() * data.number.spin.y
		p.pos = (_last_at * start[0]).lerp(at * start[0], part) + p.velocity * (1.0 - part) * delta
		p.life = lerpf(data.number.life.x, data.number.life.y, EffectRandom.unit())
		p.color = color
		EffectRandom.unit()  # recorte sorteado; nenhum arquivo usa
		p.size = 1.0 + EffectRandom.both() * data.number.size_spread
		_live.append(p)

	## Ponto de partida e direcao, em relacao ao emissor (0x8225D8A8).
	func _shape() -> Array[Vector3]:
		var n := data.number
		var pos := Vector3.ZERO
		var normal := Vector3.BACK
		match n.shape:
			0:
				return [pos, _in_cone(n.cone)]
			1:  # circulo
				var angle := EffectRandom.unit() * TAU
				var radius: float = n.radius if n.surface else n.radius * EffectRandom.unit()
				normal = Vector3(cos(angle), sin(angle), 0.0)
				pos = normal * maxf(radius, 0.0001)
			2, 4:  # retangulo e caixa
				pos = _random_point()
				if n.shape == 2:
					pos.z = 0.0
				if n.surface:
					pos /= pos.abs()[pos.abs().max_axis_index()]
				pos *= n.size if n.shape == 4 else Vector3(n.size.x, n.size.y, 0.0)
				normal = pos.normalized() if pos.length_squared() > 0.0 else Vector3.BACK
			3:  # esfera
				normal = _on_sphere() if n.surface else _in_sphere()
				pos = normal * n.radius
				normal = normal.normalized()
		match n.heading:
			0: return [pos, _in_cone(n.cone)]
			1: return [pos, -normal]
			2: return [pos, normal]
		return [pos, Vector3.BACK]

	func _in_cone(cone: float) -> Vector3:
		if cone == 1.0:
			return Vector3.BACK
		var z := lerpf(cone, 1.0, EffectRandom.unit())
		var angle := EffectRandom.unit() * TAU
		var flat := sqrt(maxf(1.0 - z * z, 0.0))
		return Vector3(cos(angle) * flat, sin(angle) * flat, z)

	func _random_point() -> Vector3:
		var z := EffectRandom.both()
		var y := EffectRandom.both()
		return Vector3(EffectRandom.both(), y, z)

	func _in_sphere() -> Vector3:
		while true:
			var point := _random_point()
			if point.length_squared() < 1.0 and point != Vector3.ZERO:
				return point
		return Vector3.ZERO

	func _on_sphere() -> Vector3:
		var angle := EffectRandom.unit() * TAU
		var z := EffectRandom.both()
		var flat := sqrt(1.0 - z * z)
		return Vector3(cos(angle) * flat, sin(angle) * flat, z)

	func draw(mesh: EffectMesh, _at: Transform3D, _other: Transform3D) -> void:
		if _live.is_empty():
			return
		var batch := mesh.batches[data.blend]
		var ramp := data.ramp
		var ends := ramp.ends
		var last := ends.size() - 1
		var streak: bool = data.number.streak
		var stretch: float = data.number.stretch * 0.01
		for p in _live:
			if p.color.a <= 0.0:
				continue
			var part := p.age / p.life
			var i := 0
			while i < last and ends[i] < part:
				i += 1
			var start := ends[i - 1] if i > 0 else 0.0
			var weight := (part - start) / (ends[i] - start)
			var tint := p.color * ramp.from_color[i].lerp(ramp.to_color[i], weight)
			var half := p.size * lerpf(ramp.from_size[i], ramp.to_size[i], weight) * 0.5
			if streak:  # comprida na direcao em que vai
				var speed := p.velocity.length()
				var y := p.velocity.normalized()
				if speed == 0.0:
					y = Vector3.UP.cross(EffectMesh.EYE - p.pos).normalized()
				var x := y.cross(EffectMesh.EYE - p.pos)
				x = (x.normalized() if x.length_squared() > 0.0 else Vector3.RIGHT) * half
				y *= half * (1.0 + stretch * speed)
				mesh.quad(data, part, p.pos - x + y, p.pos + x + y, p.pos + x - y, p.pos - x - y, tint, tint)
				continue
			var pos := Vector2(p.pos.x, p.pos.y)
			var right := Vector2.from_angle(p.angle) * half
			var up := Vector2(-right.y, right.x)
			batch.points.append(pos - right + up)
			batch.points.append(pos + right + up)
			batch.points.append(pos + right - up)
			batch.points.append(pos - right - up)
			batch.colors.append(tint)
			batch.colors.append(tint)
			batch.colors.append(tint)
			batch.colors.append(tint)
			batch.uvs.append_array(mesh.uvs_of(data, part))
