class_name Simulation
extends RefCounted
## Um passo de 1/60 s na ordem do original (0x82190C98): ninja, objetos, contatos com
## objetos na ordem da lista e, por fim, colisao com o cenario.

const SHOT_PUSH := {Ninja.Death.CHAIN_GUN: 6.0, Ninja.Death.GAUSS: 9.0, Ninja.Death.LASER: 3.0}

var level: LevelData
var world: SimWorld
var ninja: Ninja
var objects: Array[SimObject] = []
var gold_taken := 0  # neste passo
## Pontos do corpo do ninja morto; quem simula o corpo os entrega aqui.
var dead_points: Array[SimBody] = []
var _exploded := false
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
	ninja = Ninja.new(start + Vector2(0.0, 0.1))


## O jogador desistiu ou o tempo acabou.
func explode_ninja() -> void:
	if ninja.status != Ninja.Status.WON:
		ninja.kill(Ninja.Death.EXPLOSION, ninja.pos, 4.0, Vector2.ZERO, ninja.pos)
		_exploded = true


func step(axis: float, jump: bool) -> void:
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
	for object in objects:
		object.tick(self)
	if ninja.status == Ninja.Status.ALIVE:
		for object in objects:
			object.collide(self, ninja)
	elif ninja.status == Ninja.Status.DEAD:
		for object in objects:
			if object.touches_dead:
				for point in dead_points:
					object.collide(self, point)
	ninja.collide_world(world)
	for event in ninja.events:
		events.append([event, ninja.pos])
	ninja.events.clear()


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
