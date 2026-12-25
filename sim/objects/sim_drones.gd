class_name SimDrones
## Drones: andam de tile em tile seguindo uma regra de curva (0x8219C5xx).


class Drone extends SimObject:
	## Ordem em que tenta sair, somada a direcao atual.
	const TURNS := [[1, 0, 3, 2], [3, 0, 1, 2], [0, 1, 3, 2], [0, 3, 1, 2]]
	var mode: int
	var dir: int
	var target: Vector2
	var speed := 2.85
	var alternate := false

	func setup(data: LevelData.LevelObject, world: SimWorld) -> void:
		mode = data.flags & 7
		dir = (data.flags >> 4) & 3
		alternate = mode == 5
		target = pos
		choose(world)

	func choose(world: SimWorld) -> void:
		var order: Array = TURNS[mode] if mode < 4 else TURNS[3 if alternate else 2]
		var cell := Vector2i(pos.floor())
		for turn: int in order:
			var next := (dir + turn) % 4
			if world.is_passable(cell, next):
				if next != dir:
					alternate = not alternate
				dir = next
				target = Vector2(cell) + Vector2.ONE * 0.5 + SimWorld.DIRS[dir]
				return
		target = pos

	## Anda ate o alvo; devolve true ao chegar.
	func move() -> bool:
		var step := speed * DT
		if pos.distance_squared_to(target) < step * step:
			pos = target
			return true
		pos += (target - pos).normalized() * step
		return false


class Zap extends Drone:
	enum { PATROL, CHASE }

	func tick(sim: Simulation) -> void:
		if state == CHASE:
			var reach := sim.world.ray(pos, SimWorld.DIRS[dir])
			if reach < pos.distance_to(target):
				target = pos + SimWorld.DIRS[dir] * maxf(reach - 0.5, 0.0)
		if not move():
			return
		if state == CHASE:
			state = PATROL
			speed = 2.85
			if mode == 0 or mode == 1:  # volta a acompanhar a parede
				dir = (dir + (3 if mode == 0 else 1)) % 4
		if type != LevelData.ObjectType.ZAP_DRONE_CHASER or not _chase(sim):
			choose(sim.world)

	func _chase(sim: Simulation) -> bool:
		var ninja := sim.ninja
		if ninja.status != Ninja.Status.ALIVE:
			return false
		var cell := pos.floor()
		var side := -1
		if ninja.pos.x + Ninja.RADIUS > cell.x and ninja.pos.x - Ninja.RADIUS < cell.x + 1.0:
			side = 0 if ninja.pos.y > pos.y else 2
		elif ninja.pos.y + Ninja.RADIUS > cell.y and ninja.pos.y - Ninja.RADIUS < cell.y + 1.0:
			side = 1 if ninja.pos.x > pos.x else 3
		if side < 0:
			return false
		var way := SimWorld.DIRS[side]
		var reach := minf(sim.world.ray(pos, way), SimWorld.MAX_RAY)
		if absf((ninja.pos - pos).dot(way)) > reach or reach < 1.0:
			return false
		dir = side
		target = pos + way * (reach - 0.5)
		speed = 5.7
		state = CHASE
		sim.events.append(["chase", pos])
		return true

	func collide(sim: Simulation, who: SimBody) -> void:
		if touches(who, pos, 0.375):
			sim.ninja.kill(Ninja.Death.ELECTRIC, pos, 8.0, Vector2.ZERO, who.pos)


class Shooter extends Drone:
	enum { PATROL, PREFIRE, FIRE, COOLDOWN }
	var aim: Vector2
	var prefire_ticks := 45
	var fire_ticks := 120
	var cooldown_ticks := 60
	var charge_event := "laser_charge"

	func tick(sim: Simulation) -> void:
		counter += 1
		match state:
			PATROL:
				if sees(sim):
					aim = sim.ninja.pos
					set_state(PREFIRE)
					sim.events.append([charge_event, pos])
				elif move():
					choose(sim.world)
			PREFIRE:
				if counter > prefire_ticks:
					start_fire(sim)
					set_state(FIRE)
			FIRE:
				fire(sim)
				if counter > fire_ticks:
					stop_fire(sim)
					set_state(COOLDOWN)
			COOLDOWN:
				if counter > cooldown_ticks:
					set_state(PATROL)

	func sees(sim: Simulation) -> bool:
		return sim.sees_ninja(pos)

	func start_fire(_sim: Simulation) -> void:
		pass

	func fire(_sim: Simulation) -> void:
		pass

	func stop_fire(_sim: Simulation) -> void:
		pass


class Laser extends Shooter:
	var length := 0.0

	func setup(data: LevelData.LevelObject, world: SimWorld) -> void:
		super(data, world)
		speed = 0.715

	func start_fire(sim: Simulation) -> void:
		sim.events.append(["laser", pos])

	func fire(sim: Simulation) -> void:
		length = sim.shoot(pos, (aim - pos).normalized(), Ninja.Death.LASER)


class ChainGun extends Shooter:
	var from_aim: Vector2
	var to_aim: Vector2
	var length := 0.0
	var shot_dir := Vector2.RIGHT
	var fired := false  # saiu um tiro neste passo

	func setup(data: LevelData.LevelObject, world: SimWorld) -> void:
		super(data, world)
		speed = 1.07
		prefire_ticks = 52
		fire_ticks = 54
		cooldown_ticks = 90
		charge_event = "gun_start"

	func tick(sim: Simulation) -> void:
		fired = false
		super(sim)

	func start_fire(sim: Simulation) -> void:
		from_aim = sim.ninja.pos
		to_aim = sim.ninja.pos + sim.ninja.velocity * 0.3

	func fire(sim: Simulation) -> void:
		if counter % 9 != 0:
			return
		aim = from_aim.lerp(to_aim, float(counter) / fire_ticks)
		shot_dir = (aim - pos).normalized()
		length = sim.shoot(pos, shot_dir, Ninja.Death.CHAIN_GUN)
		fired = true
		sim.events.append(["bullet", pos])

	func stop_fire(sim: Simulation) -> void:
		sim.events.append(["gun_stop", pos])


## Empurra para longe quem estiver perto e a vista; nao mata (0x821A0218).
class ForceField extends Shooter:
	const REACH := 5.0
	const PUSH := 10.0

	func setup(data: LevelData.LevelObject, world: SimWorld) -> void:
		super(data, world)
		speed = 0.715
		prefire_ticks = 15
		fire_ticks = 0
		cooldown_ticks = 60
		charge_event = "force_ready"

	func sees(sim: Simulation) -> bool:
		return pos.distance_squared_to(sim.ninja.pos) < REACH * REACH and super(sim)

	func start_fire(sim: Simulation) -> void:
		sim.events.append(["force", pos])

	func collide(sim: Simulation, who: SimBody) -> void:
		if state == FIRE and who is Ninja and who.pos != pos and sees(sim):
			sim.ninja.launch((who.pos - pos).normalized() * PUSH)
