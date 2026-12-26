class_name NinjaBody
extends RefCounted
## Ossos do ninja que obedecem a fisica (BoneConstraint, 0x821F6C68). Com ele vivo, so a ponta
## da faixa; morto, o corpo: inteiro, cortado ao meio ou despedacado, conforme a animacao.
## Cada osso fisico e uma vareta entre dois pontos; os pontos guardam a posicao anterior (Verlet).

const PHYSICAL := 1  # marcas no campo "camada" dos ossos (0x821F6C68)
const DETACHED := 2
const GRAVITY := 10.0
const DRAG := 0.3
const ITERATIONS := 4
const BOUNCE := 0.6
const BORDER := 1.0
## O impulso inicial cresce perto do centro da pancada (0x821FCDB0).
const NEAR := 0.2
const NEAR_BOOST := 2.0
const POINT_RADIUS := 0.1  # 0x8219A6D8
const BLAST_NEAR := 0.2  # 0x82199DC8


class Point extends SimBody:
	var alive := true
	var reports := true  # as batidas dele fazem som e efeito
	var links := 0

	func _init() -> void:
		radius = POINT_RADIUS

	func push(normal: Vector2, depth: float, new_velocity: Vector2) -> void:  # 0x8219A608
		pos += normal * depth
		launch(new_velocity)

	func launch(new_velocity: Vector2) -> void:
		velocity = new_velocity
		prev_pos = pos - velocity * Ninja.DT


class Link:
	var a: int
	var b: int
	var length: float
	var bone: int
	var parent: int  # -1: solto
	var detached := false


class Hit:
	var point: Point
	var pos: Vector2
	var normal: Vector2
	var speed: float


var points: Array[Point] = []
var hits: Array[Hit] = []  # deste passo
## Pose final de cada osso, na posicao da fase.
var poses: Array[Character.Pose] = []

var _parents: PackedInt32Array
var _links: Array[Link] = []
var _by_bone: Array[Link] = []  # osso -> vareta, ou null


func _init(parents: PackedInt32Array) -> void:
	_parents = parents
	_by_bone.resize(parents.size())


## `pose`: a da animacao; `base`: onde o ninja esta. `push`: deslocamento por passo que os
## ossos recebem ao ganhar fisica, com centro em `center`.
func step(world: SimWorld, base: Transform2D, pose: Array[Character.Pose], push: Vector2, center: Vector2) -> void:
	var last := poses  # quem ganha fisica agora parte de onde estava
	poses = []
	for bone in pose:
		poses.append(bone.moved(base))
	if last.is_empty():
		last = poses
	for i in poses.size():
		var link := _link_of(i)
		if poses[i].layer & PHYSICAL:
			if link == null:
				link = _add_link(i, last[i], push, center)
			if poses[i].layer & DETACHED:
				_detach(link)
		elif link != null:
			_release(link.a)
			_release(link.b)
	_simulate(world)
	for link in _links:
		var a := points[link.a].pos
		var along := points[link.b].pos - a
		poses[link.bone].transform = Transform2D(along.angle(), a)
		poses[link.bone].length = along.length()


## Empurra todos os pontos para longe de `center` (0x82199DC8).
func blast(center: Vector2, force: float) -> void:
	for point in points:
		var away := point.pos - center
		var speed := force / maxf(away.length_squared(), BLAST_NEAR)
		point.prev_pos -= away.normalized() * speed * Ninja.DT


## Os pontos vivos, para os objetos da fase tocarem.
func touchable() -> Array[SimBody]:
	var out: Array[SimBody] = []
	for point in points:
		if point.alive:
			point.velocity = (point.pos - point.prev_pos) / Ninja.DT
			out.append(point)
	return out


## Onde cada ponto estara daqui a `seconds`, na velocidade atual.
func focus_points(seconds: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for point in points:
		if point.alive:
			out.append(point.pos + (point.pos - point.prev_pos) * seconds / Ninja.DT)
	return out


func _simulate(world: SimWorld) -> void:
	hits.clear()
	for point in points:
		if point.alive:
			var speed := (point.pos - point.prev_pos) / Ninja.DT
			var accel := Vector2(0.0, -GRAVITY) - speed * DRAG
			var next := point.pos + (point.pos - point.prev_pos) + accel * Ninja.DT * Ninja.DT
			point.prev_pos = point.pos
			point.pos = next
	for i in ITERATIONS:
		for link in _links:
			_solve(link)
	var limit := Vector2(world.level.width, world.level.height) - Vector2.ONE * BORDER
	for point in points:
		if point.alive:
			_collide(point, world)
			point.pos = point.pos.clamp(Vector2.ONE * BORDER, limit)
			point.prev_pos = point.prev_pos.clamp(Vector2.ONE * BORDER, limit)


## 0x821FD390.
func _solve(link: Link) -> void:
	var pinned := link.parent >= 0 and _link_of(link.parent) == null
	var a := points[link.a]
	var b := points[link.b]
	var start := poses[link.bone].transform.origin if pinned else a.pos
	var along := b.pos - start
	var length := along.length()
	var dir := along / length if length > 0.01 else Vector2.RIGHT
	var fix := dir * (link.length - length) * 0.5
	if pinned:  # o comeco segue o osso animado
		a.pos = start
		b.pos += fix * 2.0
	else:
		a.pos -= fix
		b.pos += fix


## 0x822000F8: volta para antes da batida e reflete a velocidade.
func _collide(point: Point, world: SimWorld) -> void:
	var move := point.pos - point.prev_pos
	var normal := world.hit_normal(point.prev_pos, point.pos)
	if normal == Vector2.ZERO:
		return
	var into := move.dot(normal)
	point.pos = point.prev_pos
	if point.reports:
		var hit := Hit.new()
		hit.point = point
		hit.pos = point.pos
		hit.normal = normal
		hit.speed = -into / Ninja.DT
		hits.append(hit)
	point.prev_pos = point.pos - (move - normal * into * 2.0) * BOUNCE


## 0x821FCDB0.
func _add_link(bone: int, pose: Character.Pose, push: Vector2, center: Vector2) -> Link:
	var link := Link.new()
	link.bone = bone
	link.parent = _parents[bone]
	link.length = pose.length
	var parent := _link_of(link.parent)
	var at := pose.transform
	link.a = parent.b if parent != null else _add_moving_point(at.origin, push, center)
	link.b = _add_moving_point(at * Vector2(link.length, 0.0), push, center)
	points[link.a].links += 1
	points[link.b].links += 1
	_links.append(link)
	_by_bone[bone] = link
	return link


func _add_moving_point(pos: Vector2, push: Vector2, center: Vector2) -> int:
	var distance := pos.distance_squared_to(center)
	return _add_point(pos, push * (1.0 + (1.0 - distance) * NEAR_BOOST) if distance < NEAR else push)


func _add_point(pos: Vector2, push: Vector2) -> int:
	var index := points.find_custom(func(p: Point) -> bool: return not p.alive)
	if index < 0:
		index = points.size()
		points.append(null)
	points[index] = Point.new()
	points[index].pos = pos
	points[index].prev_pos = pos - push
	return index


## Separa o osso do pai, com um ponto so seu (0x821FD230 e 0x82200AE0).
func _detach(link: Link) -> void:
	if link.detached:
		return
	link.detached = true
	link.parent = -1
	var old := points[link.a]
	if old.links > 1:
		old.links -= 1
		link.a = _add_point(old.pos, old.prev_pos - old.pos)  # o original inverte a velocidade
		points[link.a].links = 1
		points[link.a].reports = false


func _release(index: int) -> void:
	points[index].links -= 1
	if points[index].links > 0:
		return
	points[index].alive = false
	points[index].links = 0
	var i := 0
	while i < _links.size():
		if _links[i].a == index or _links[i].b == index:
			_by_bone[_links[i].bone] = null
			_links[i] = _links[-1]
			_links.pop_back()
		else:
			i += 1


func _link_of(bone: int) -> Link:
	return _by_bone[bone] if bone >= 0 else null
