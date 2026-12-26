class_name GameEffects
extends RefCounted
## Decide que efeito cada acontecimento da partida dispara. So observa a simulacao.

## Objetos que soltam faiscas de tempos em tempos: [centro em relacao ao objeto, raio].
const SPARKS := {
	LevelData.ObjectType.FLOOR_GUARD: [Vector2(0.0, -0.2), 0.3],  # 0x8219FC08
	LevelData.ObjectType.ZAP_DRONE: [Vector2.ZERO, 0.375],  # 0x821ACA48
	LevelData.ObjectType.ZAP_DRONE_CHASER: [Vector2.ZERO, 0.375],  # 0x821AC620
}
const SPARK_TICKS := 150
const GOLD_TICKS := 400  # 0x821A1AA8
## Velocidade em que a batida do corpo solta poeira ou sangue: inteiro e partido (0x8219A280).
const HIT_SPEED := 3.0
const TORN_HIT_SPEED := 4.0
const WALL_PROBE := 0.1
## Limites nossos: o original solta um efeito a cada batida e a cada choque, e um corpo preso entre
## objetos leva os dois sem parar.
const HIT_REST := 8  # passos entre dois efeitos do mesmo ponto do corpo, ou entre dois choques
const MAX_HIT_EFFECTS := 30

static var gore := true

var _view: EffectsView
var _step := 0
var _last_blow := -HIT_REST
var _last_hit: Dictionary = {}  # ponto do corpo -> passo do ultimo efeito
var _timers: Dictionary = {}  # objeto -> passos ate a proxima faisca


func _init(view: EffectsView) -> void:
	_view = view


func start(sim: Simulation) -> void:
	_view.clear()
	_timers.clear()
	_last_hit.clear()
	_last_blow = _step - HIT_REST
	for object in sim.objects:
		if object.type == LevelData.ObjectType.GOLD:
			_timers[object] = randi() % GOLD_TICKS
		elif SPARKS.has(object.type):
			_timers[object] = randi() % SPARK_TICKS


## Chamar depois de cada passo.
func after_step(sim: Simulation, body: NinjaBody, torn: bool) -> void:
	_step += 1
	if sim.ninja.blow != null and _step - _last_blow >= HIT_REST:
		_last_blow = _step
		_struck(sim)
	for event: Array in sim.events:
		match event[0]:
			"jump":
				_view.play("NinjaJump", _facing(event[1], sim.ninja.jump_dir))
			"land":
				_view.play("NinjaLand", _facing(event[1], sim.ninja.floor_normal))
			"explosion", "missile_explosion":
				_view.play("Explosion" if gore else "ExplosionNoBlood", Transform2D(0.0, event[1]))
			"force":  # 0x821A0448
				_view.play("ForceFieldDroneFire", Transform2D(0.0, event[1]))
			"exit_open":
				_view.play("ExitDoorOpen", Transform2D(0.0, event[1]))
	_objects(sim)
	if sim.ninja.status == Ninja.Status.DEAD:
		_body_hits(body, torn)
	_view.set_loops(_wanted_loops(sim))
	_view.tick()


## 0x821976B8. As outras mortes nao tem efeito proprio: quem aparece e a mina ou o tiro.
func _struck(sim: Simulation) -> void:
	var blow := sim.ninja.blow
	if blow.cause == Ninja.Death.LASER:
		_view.play("NinjaDieLaser" if gore else "NinjaDieLaserNoBlood", Transform2D(0.0, sim.ninja.pos))
	elif blow.cause == Ninja.Death.ELECTRIC:
		_view.play("ElectricZap", Transform2D(0.0, blow.at),
				Transform2D(0.0, blow.at + (blow.touched - blow.at) * 2.0))


func _objects(sim: Simulation) -> void:
	for object: SimObject in _timers:
		_spark(object)
	for object in sim.shooters:
		if object is SimDrones.Laser:
			if object.state == SimDrones.Shooter.PREFIRE and object.counter == 0:  # 0x821A4038
				_view.play("LaserDronePrefire", _facing(object.pos, object.aim - object.pos),
						Transform2D(0.0, object.aim))
		elif object is SimDrones.ChainGun:
			if object.fired:  # 0x8219B860
				_shot("ChainGunShoot", object.pos, object.shot_dir, object.length)
		elif object is SimEnemies.GaussTurret:
			if object.state == SimEnemies.GaussTurret.COOLDOWN and object.counter == 0:  # 0x821A11D8
				_shot("TurretShoot", object.pos, (object.aim - object.pos).normalized(), object.shot_length)


func _shot(effect_name: String, from: Vector2, dir: Vector2, length: float) -> void:
	_view.play(effect_name, Transform2D(0.0, from), _facing(from + dir * length, dir))


func _spark(object: SimObject) -> void:
	_timers[object] -= 1
	if _timers[object] > 0:
		return
	if object.type == LevelData.ObjectType.GOLD:
		_timers[object] = GOLD_TICKS
		if object.active:
			_view.play("GoldSparcle", Transform2D(0.0, object.pos))
		return
	_timers[object] = SPARK_TICKS
	var center: Vector2 = object.pos + SPARKS[object.type][0]
	var offset: Vector2 = Vector2(randf() - 0.5, randf() - 0.5).normalized() * SPARKS[object.type][1]
	_view.play("DroneElectricEffect", Transform2D(0.0, center - offset), Transform2D(0.0, center + offset))


func _body_hits(body: NinjaBody, torn: bool) -> void:
	var strong := body.hits.filter(func(hit: NinjaBody.Hit) -> bool:
		return hit.speed > (TORN_HIT_SPEED if torn and gore else HIT_SPEED) \
				and _step - _last_hit.get(hit.point, -HIT_REST) >= HIT_REST)
	if strong.is_empty():
		return
	var effect := "RagdollHit" if gore else "RagdollHitNoBlood"
	for hit: NinjaBody.Hit in strong.slice(0, maxi(MAX_HIT_EFFECTS - _view.count(effect), 0)):
		_last_hit[hit.point] = _step
		_view.play(effect, _facing(hit.pos, hit.normal))


func _wanted_loops(sim: Simulation) -> Dictionary:
	var out := {}
	var ninja := sim.ninja
	if ninja.status == Ninja.Status.ALIVE:  # 0x82196CE8
		if ninja.state == Ninja.State.SKID:
			out["skid"] = ["NinjaSlide", _facing(ninja.pos, ninja.floor_normal), Transform2D.IDENTITY]
		elif ninja.state == Ninja.State.WALL:
			out["wall"] = ["NinjaWallSlide", _facing(ninja.pos, ninja.wall_normal), Transform2D.IDENTITY]
	for object in sim.steady:
		if object is SimEnemies.HomingTurret and object.state == SimEnemies.HomingTurret.FLYING:  # 0x821A2B10
			out[object] = ["HomingMissileTrailLoop", _facing(object.missile, object.dir), Transform2D.IDENTITY]
		elif object is SimDrones.Laser and object.state == SimDrones.Shooter.FIRE:  # 0x821A4140
			var dir: Vector2 = (object.aim - object.pos).normalized()
			out[object] = ["LaserDroneFireLoop", _facing(object.pos, dir),
					Transform2D(0.0, object.pos + dir * object.length)]
		elif object is SimItems.ElectricFence:  # 0x821A39B8
			if object.powered:
				var ends: PackedVector2Array = object.ends()
				out[object] = ["DoorLightning", Transform2D(0.0, ends[0]), Transform2D(object.side.angle(), ends[1])]
		elif object is SimEnemies.RotatingTurret:  # 0x821AA358
			var dir: Vector2 = object.direction()
			var hit: Vector2 = object.pos + dir * object.length
			var wall := sim.world.deepest_contact(hit, WALL_PROBE, dir)
			out[object] = ["RotatingTurretFireLoop", _facing(object.pos, dir),
					_facing(hit, wall.normal if wall != null else -dir)]
	return out


## Posicao com o eixo Y virado para `dir`, como os efeitos foram feitos (0x82204740).
static func _facing(pos: Vector2, dir: Vector2) -> Transform2D:
	return Transform2D(dir.angle() - PI * 0.5, pos)
