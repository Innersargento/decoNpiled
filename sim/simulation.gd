class_name Simulation
extends RefCounted
## Um passo de 1/60 s na ordem do original (0x82190C98): ninja, objetos, contatos com
## objetos na ordem da lista e, por fim, colisao com o cenario.

const SHOT_PUSH := {Ninja.Death.CHAIN_GUN: 6.0, Ninja.Death.GAUSS: 9.0, Ninja.Death.LASER: 3.0}

var level: LevelData
var world: SimWorld
var ninja: Ninja
var objects: Array[SimObject] = []
var steady: Array[SimObject] = []  # os que podem ter som ou efeito continuo
var shooters: Array[SimObject] = []  # os que tem efeito ao atirar
## Fixos e pequenos: so importam para quem esta perto. E sem tick(), menos o ouro ja apanhado.
const FIXED := [LevelData.ObjectType.GOLD, LevelData.ObjectType.MINE, LevelData.ObjectType.ONE_WAY_PLATFORM]
const FIXED_REACH := 1.0  # tiles; o maior alcance deles e 0,92
const DEAD_MARGIN := 3.0  # folga para os empurroes que o corpo leva durante o passo

var _ticking: Array[SimObject] = []
var _deadly: Array[SimObject] = []  # os que tocam o corpo
var _near: Dictionary = {}  # celula do ninja -> objetos que podem toca-lo, na ordem da lista
var gold_taken := 0  # neste passo
## Pontos do corpo do ninja morto; quem simula o corpo os entrega aqui.
var dead_points: Array[SimBody] = []
var _exploded := false
var _native: RefCounted  # NativeSim: o passo em C++, e estes objetos so o espelham
var events: Array = []  # [nome, posicao], para efeitos e sons


func _init(new_level: LevelData) -> void:
	level = new_level
	world = SimWorld.new(level)
	var start := Vector2(level.width, level.height) * 0.5
	for data in level.objects:
		if data.type == LevelData.ObjectType.PLAYER_START:
			start = data.position
			continue
		var object := SimObject.create(data, world)
		if object != null:
			objects.append(object)
			if object.type not in FIXED:
				_ticking.append(object)
			if object.touches_dead:
				_deadly.append(object)
			if object is SimEnemies.HomingTurret or object is SimDrones.Laser or object is SimItems.ElectricFence \
					or object is SimEnemies.RotatingTurret:
				steady.append(object)
			if object is SimDrones.Laser or object is SimDrones.ChainGun or object is SimEnemies.GaussTurret:
				shooters.append(object)
	ninja = Ninja.new(start + Vector2(0.0, 0.1))
	if world.native != null:
		_native = Native.create(&"NativeSim")
		_native.setup(self, Ninja.Blow.new())


## O jogador desistiu ou o tempo acabou.
func explode_ninja() -> void:
	if _native != null:
		_native.explode()
		return
	if ninja.status != Ninja.Status.WON:
		ninja.kill(Ninja.Death.EXPLOSION, ninja.pos, 4.0, Vector2.ZERO, ninja.pos)
		_exploded = true


## NativeSim, ou null.
func native() -> RefCounted:
	return _native


## Para os testes: ninja.kill() vindo de fora da simulacao. Com a biblioteca em C++, o ninja daqui e
## so o espelho, e escrever nele nao muda nada.
func kill_ninja(cause: int, at: Vector2, force: float, velocity: Vector2, touched: Vector2) -> void:
	if _native != null:
		_native.kill_ninja(cause, at, force, velocity, touched)
	else:
		ninja.kill(cause, at, force, velocity, touched)


func step(axis: float, jump: bool) -> void:
	if _native != null:
		_native.step(axis, jump)
		return
	events.clear()
	if _exploded:
		events.append(["explosion", ninja.pos])  # 0x82197E98
		_exploded = false
	gold_taken = 0
	var was_alive := ninja.status == Ninja.Status.ALIVE
	ninja.set_input(axis, jump)
	ninja.tick()
	if was_alive and ninja.status == Ninja.Status.DEAD:
		events.append(["death", ninja.pos])
	for object in _ticking:
		object.tick(self)
	if ninja.status == Ninja.Status.ALIVE:
		for object in _objects_near(Vector2i(ninja.pos.floor())):
			object.collide(self, ninja)
	elif ninja.status == Ninja.Status.DEAD and not dead_points.is_empty():
		var area := Rect2(dead_points[0].pos, Vector2.ZERO)
		for point in dead_points:
			area = area.expand(point.pos)
		area = area.grow(DEAD_MARGIN)
		for object in _deadly:
			if object.type not in FIXED or area.has_point(object.pos):
				for point in dead_points:
					object.collide(self, point)
	ninja.collide_world(world)
	for event in ninja.events:
		events.append([event, ninja.pos])
	ninja.events.clear()


func _objects_near(cell: Vector2i) -> Array[SimObject]:
	if not _near.has(cell):
		# Uma celula a mais de folga: os objetos anteriores da lista podem empurrar o ninja.
		var area := Rect2(cell, Vector2.ONE).grow(FIXED_REACH + 1.0)
		var found: Array[SimObject] = []
		for object in objects:
			if object.type not in FIXED or area.has_point(object.pos):
				found.append(object)
		_near[cell] = found
	return _near[cell]


## O ouro apanhado conta os passos da animacao.
func start_ticking(object: SimObject) -> void:
	_ticking.append(object)


## O ninja vivo esta a vista deste ponto?
func sees_ninja(from: Vector2) -> bool:
	return ninja.status == Ninja.Status.ALIVE and world.is_clear(from, ninja.pos)


## Tiro instantaneo: mata se o ninja estiver no caminho antes da parede. Devolve o alcance.
## Quem morre voa com a velocidade SHOT_PUSH na direcao do tiro.
func shoot(from: Vector2, dir: Vector2, cause: int) -> float:
	var reach := minf(world.ray(from, dir), SimWorld.MAX_RAY)
	if ninja.status == Ninja.Status.ALIVE:
		var offset := ninja.pos - from
		var along := offset.dot(dir)
		var aside := absf(offset.cross(dir))
		if along > 0.0 and aside < Ninja.RADIUS \
				and along - sqrt(Ninja.RADIUS * Ninja.RADIUS - aside * aside) <= reach:
			var at := from + dir * (along - sqrt(Ninja.RADIUS * Ninja.RADIUS - aside * aside))
			ninja.kill(cause, at, 0.0, dir * SHOT_PUSH[cause], ninja.pos)
	return reach
