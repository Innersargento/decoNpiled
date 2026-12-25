class_name SimEnemies
## Guardas, thwumps e torres.


class FloorGuard extends SimObject:
	const SPEED := 8.57
	## Por formato e rotacao: o tile tem topo plano e solido? (0x8274E740)
	const FLAT_TOP := {1: 0b1111, 2: 0b0100, 3: 0b0110, 4: 0b0100, 5: 0b0110, 6: 0b0010, 7: 0b0110,
		8: 0b0110, 9: 0b0110, 11: 0b0110, 13: 0b0110, 14: 0b0010, 15: 0b0010}
	var moving := false
	var side := 1
	var target: Vector2

	func tick(sim: Simulation) -> void:
		if not moving:
			_look(sim)
			return
		var dir := SimWorld.DIRS[side]
		var reach := sim.world.ray(pos, dir)
		if reach < absf(target.x - pos.x):
			target = pos + dir * (reach - 0.5)  # uma porta fechou no caminho
		var distance := absf(target.x - pos.x)
		if distance > SPEED * DT:
			pos.x += dir.x * SPEED * DT
			return
		pos.x = target.x
		_advance(sim)

	func _look(sim: Simulation) -> void:
		var ninja := sim.ninja
		if ninja.status != Ninja.Status.ALIVE or absf(pos.y - ninja.pos.y) >= 0.3:
			return
		side = 3 if pos.x >= ninja.pos.x else 1
		if sim.world.ray(pos, SimWorld.DIRS[side]) >= absf(pos.x - ninja.pos.x):
			moving = true
			_advance(sim)
			if moving:
				sim.events.append(["guard", pos])

	func _advance(sim: Simulation) -> void:
		var cell := Vector2i(pos.floor())
		var step := 1 if side == 1 else -1
		var center := cell.x + 0.5
		if (center - pos.x) * step > 0.001:
			target = Vector2(center, pos.y)
			return
		var below := sim.level.tile_at(cell.x + step, cell.y - 1)
		var flat: int = FLAT_TOP.get(below & 0xF, 0)
		if sim.world.is_passable(cell, side) and flat & (0b1000 >> ((below >> 4) & 3)) != 0:
			target = Vector2(center + step, pos.y)
		else:
			moving = false

	func collide(sim: Simulation, who: SimBody) -> void:
		var center := pos - Vector2(0.0, 0.2)
		if touches(who, center, 0.3):
			sim.ninja.kill(Ninja.Death.ELECTRIC, center, 4.0, Vector2.ZERO, who.pos)


class Thwump extends SimObject:
	enum { EXTENDING, RETRACTING, IDLE }
	const HALF := 0.4
	const FALL_SPEED := 7.14
	const RISE_SPEED := 2.857
	var normal: Vector2
	var base: Vector2
	var travel := 0.0
	var offset := 0.0

	func setup(data: LevelData.LevelObject, _world: SimWorld) -> void:
		normal = data.extra.normalized()
		base = pos
		state = IDLE

	func tick(sim: Simulation) -> void:
		travel = maxf(minf(sim.world.ray(base, -normal), SimWorld.MAX_RAY) - HALF, 0.0)
		match state:
			EXTENDING:
				offset += FALL_SPEED * DT
				if offset >= travel:
					offset = travel
					state = RETRACTING
			RETRACTING:
				offset -= RISE_SPEED * DT
				if offset <= 0.0:
					offset = 0.0
					state = IDLE
			IDLE:
				if sim.ninja.status == Ninja.Status.ALIVE and _in_path(sim.ninja.pos):
					state = EXTENDING
		pos = base - normal * offset

	func _in_path(point: Vector2) -> bool:
		if normal.dot(point - base) >= 0.36:
			return false
		var closest := Geometry2D.get_closest_point_to_segment(point, base, base - normal * travel)
		return point.distance_to(closest) < Ninja.RADIUS + 1.0

	func collide(sim: Simulation, who: SimBody) -> void:
		var side_dir := Vector2(-normal.y, normal.x)
		var to_ninja := who.pos - pos
		var front := to_ninja.dot(normal)
		var side := to_ninja.dot(side_dir)
		var half := who.radius + HALF
		if absf(front) >= half or absf(side) >= half:
			return
		if absf(side) > absf(front):
			var side_speed := who.velocity.dot(side_dir)
			if side_speed * side < 0.0:
				who.push(side_dir * signf(side), half - absf(side),
						who.velocity - side_dir * side_speed)
		elif front < 0.0:
			sim.ninja.kill(Ninja.Death.ELECTRIC, pos - normal * HALF, 4.0, Vector2.ZERO, who.pos)
		else:
			var face := -FALL_SPEED if state == EXTENDING else RISE_SPEED if state == RETRACTING else 0.0
			var into := who.velocity.dot(normal)
			if into < face:
				who.push(normal, half - front, who.velocity + normal * (face - into))


class GaussTurret extends SimObject:
	enum { LOOK, AIM, PREFIRE, COOLDOWN }
	var aim: Vector2
	var charge := 60.0
	var speed := 1.2
	var shot_length := 0.0

	func setup(_data: LevelData.LevelObject, _world: SimWorld) -> void:
		aim = pos

	func tick(sim: Simulation) -> void:
		counter += 1
		match state:
			LOOK:
				if sim.sees_ninja(pos):
					aim = pos
					charge = 60.0
					speed = 1.2
					set_state(AIM)
			AIM:
				if sim.sees_ninja(pos):
					_track(sim.ninja.pos + sim.ninja.velocity * 0.1)
					if state == PREFIRE:
						sim.events.append(["gauss_ready", pos])
				else:
					set_state(LOOK)
			PREFIRE:
				if counter > 15:
					var dir := (aim - pos).normalized()
					shot_length = sim.shoot(pos, dir, Ninja.Death.GAUSS)
					sim.events.append(["gauss", pos])
					set_state(COOLDOWN)
			COOLDOWN:
				if counter > 15:
					set_state(LOOK)

	func _track(target: Vector2) -> void:
		var distance := aim.distance_squared_to(target)
		aim -= (aim - target) * DT * speed
		if distance > 64.0:
			speed = 1.2
		elif distance < 1.0:
			charge -= 2.0
		elif distance < 12.25:
			speed = 2.0
			charge -= 1.0
		else:
			speed = 1.4
			charge -= 0.3333
		if charge < 0.0:
			charge = 60.0
			set_state(PREFIRE)


class HomingTurret extends SimObject:
	enum { LOOK, PREFIRE, FLYING }
	const MAX_SPEED := 5.71
	var missile: Vector2
	var dir := Vector2.RIGHT
	var speed := 0.0
	var accel := 4.0

	func tick(sim: Simulation) -> void:
		counter += 1
		match state:
			LOOK:
				if sim.sees_ninja(pos):
					set_state(PREFIRE)
			PREFIRE:
				if counter > 15:
					missile = pos
					dir = (sim.ninja.pos - pos).normalized()
					speed = 0.0
					accel = 4.0
					sim.events.append(["missile", pos])
					set_state(FLYING)
			FLYING:
				_fly(sim)

	func _fly(sim: Simulation) -> void:
		if speed < MAX_SPEED:
			accel *= 1.066
			speed += accel * DT
		else:
			speed = MAX_SPEED
		var step := speed * DT
		if sim.world.ray(missile, dir, step) != SimWorld.NO_HIT:
			sim.events.append(["missile_explosion", missile])
			set_state(LOOK)
			return
		missile += dir * step
		if sim.ninja.status == Ninja.Status.ALIVE:
			var error := (sim.ninja.pos + sim.ninja.velocity * DT - missile - dir * step).normalized()
			var side := Vector2(-dir.y, dir.x)
			dir = (dir + side * error.dot(side) * 4.0 * DT).normalized()

	func collide(sim: Simulation, who: SimBody) -> void:
		if state == FLYING and touches(who, missile, 0.0):
			sim.events.append(["missile_explosion", missile])
			sim.ninja.kill(Ninja.Death.EXPLOSION, missile, 4.0, Vector2.ZERO, who.pos)
			set_state(LOOK)


class RotatingTurret extends SimObject:
	const TURN := 0.0174533
	var angle := 0.0
	var spin := TURN
	var length := 0.0

	func setup(data: LevelData.LevelObject, _world: SimWorld) -> void:
		angle = data.extra.angle() - PI * 0.5
		spin = -TURN if data.flags == 0 else TURN

	func direction() -> Vector2:
		return Vector2(0.0, 1.0).rotated(angle)

	func tick(sim: Simulation) -> void:
		angle = wrapf(angle + spin, -PI, PI)
		length = sim.shoot(pos, direction(), Ninja.Death.LASER)
