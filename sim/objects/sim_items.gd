class_name SimItems
## Objetos que nao perseguem o ninja: ouro, minas, plataformas, portas e interruptores.


class Gold extends SimObject:
	func collide(sim: Simulation, who: SimBody) -> void:
		if active and touches(who, pos, 0.2):
			active = false
			sim.ninja.gold += 1
			sim.gold_taken += 1
			sim.start_ticking(self)
			sim.events.append(["gold", pos])

	func tick(_sim: Simulation) -> void:
		counter += 1 if not active else 0


class Mine extends SimObject:
	func collide(sim: Simulation, who: SimBody) -> void:
		if active and touches(who, pos, 0.1):
			active = false
			sim.events.append(["explosion", pos])
			sim.ninja.kill(Ninja.Death.EXPLOSION, pos, 4.0, Vector2.ZERO, who.pos)


class LaunchPad extends SimObject:
	const SPEED := 8.5
	var normal: Vector2

	func setup(data: LevelData.LevelObject, _world: SimWorld) -> void:
		normal = data.extra.normalized()
		counter = 1000

	func tick(_sim: Simulation) -> void:
		counter += 1

	func collide(sim: Simulation, who: SimBody) -> void:
		var offset := who.pos - pos
		if normal.dot(offset) < 0.0 or offset.length_squared() >= 0.64 \
				or normal.dot(offset - normal * who.radius) > 0.0:
			return
		var lift := 1.0 + absf(normal.y) if normal.y > 0.0 else 1.0
		who.launch(Vector2(normal.x * SPEED, normal.y * SPEED * lift))
		counter = 0
		sim.events.append(["launch", pos])


class BounceBlock extends SimObject:
	const HALF := 0.4
	var home: Vector2
	var prev: Vector2

	func setup(_data: LevelData.LevelObject, _world: SimWorld) -> void:
		home = pos
		prev = pos

	func tick(_sim: Simulation) -> void:
		var next := pos + (pos - prev) * 0.999
		prev = pos
		pos = next + (home - next) * 2.0 * DT

	func collide(sim: Simulation, who: SimBody) -> void:
		var offset := who.pos - pos
		var overlap := Vector2.ONE * (who.radius + HALF) - offset.abs()
		if overlap.x <= 0.0 or overlap.y <= 0.0:
			return
		var normal := Vector2(1.0 if offset.x >= 0.0 else -1.0, 0.0)
		var depth := overlap.x
		if overlap.y < overlap.x:
			normal = Vector2(0.0, 1.0 if offset.y >= 0.0 else -1.0)
			depth = overlap.y
		pos -= normal * 0.8 * depth
		who.push(normal, 0.2 * depth, who.velocity + normal * 0.2 * depth / DT)


class OneWay extends SimObject:
	var normal: Vector2

	func setup(data: LevelData.LevelObject, _world: SimWorld) -> void:
		normal = data.extra.normalized()

	func collide(sim: Simulation, who: SimBody) -> void:
		var offset := who.pos - pos
		if absf(offset.x) >= who.radius + 0.5 or absf(offset.y) >= who.radius + 0.5:
			return
		var into := who.velocity.dot(normal)
		var sideways := absf(normal.x) > 0.9
		if into > (0.02 if sideways else 0.0):
			return
		if normal.dot(who.prev_pos - pos) < who.radius - 0.05:
			return
		var depth := who.radius - normal.dot(offset) - (0.01 if sideways else 0.0)
		if depth <= (-0.05 if sideways else 0.0):
			return
		who.push(normal, depth, who.velocity - normal * into * 0.95)


class ExitDoor extends SimObject:
	var switch_pos: Vector2
	var open := false

	func setup(data: LevelData.LevelObject, _world: SimWorld) -> void:
		switch_pos = data.extra

	func tick(_sim: Simulation) -> void:
		counter += 1 if open else 0

	func collide(sim: Simulation, who: SimBody) -> void:
		if not open:
			if touches(who, switch_pos, 0.4):
				open = true
				sim.events.append(["exit_open", pos])
		elif touches(who, pos, 0.7):
			sim.ninja.win(pos)
			sim.events.append(["win", pos])


## Portas normal (abre ao chegar perto), trancada (abre no interruptor) e alcapao (fecha nele).
class Door extends SimObject:
	const CLOSE_TICKS := 7
	var switch_pos: Vector2
	var side: int
	var center: Vector2
	var edges: SimWorld.DoorEdges
	var used := false

	func setup(data: LevelData.LevelObject, world: SimWorld) -> void:
		switch_pos = data.extra
		side = side_of(data.extra) if type == LevelData.ObjectType.NORMAL_DOOR \
				else (data.flags >> 4) & 3
		var cell := Vector2i((pos + Vector2.ONE * 0.1).floor())
		edges = world.add_door(cell, side)
		center = Vector2(cell) + Vector2.ONE * 0.5 + SimWorld.DIRS[side] * 0.5
		edges.closed = type != LevelData.ObjectType.TRAP_DOOR
		counter = 1000

	func tick(sim: Simulation) -> void:
		counter += 1
		if type == LevelData.ObjectType.NORMAL_DOOR and not edges.closed and counter > CLOSE_TICKS:
			edges.closed = true
			counter = 0
			sim.events.append(["door_close", center])

	func collide(sim: Simulation, who: SimBody) -> void:
		if type == LevelData.ObjectType.NORMAL_DOOR:
			if touches(who, center, 0.42):
				if edges.closed:
					sim.events.append(["door_open", center])
				edges.closed = false
				counter = 0
		elif not used and touches(who, switch_pos, 0.4):
			used = true
			counter = 0
			edges.closed = type == LevelData.ObjectType.TRAP_DOOR
			sim.events.append(["door_trap" if edges.closed else "door_unlock", center])


class HintSwitch extends SimObject:
	const REST := 420
	var hint: int

	func setup(data: LevelData.LevelObject, _world: SimWorld) -> void:
		hint = data.flags
		counter = 1000

	func tick(_sim: Simulation) -> void:
		counter += 1
		active = counter > REST

	func collide(sim: Simulation, who: SimBody) -> void:
		if active and touches(who, pos, 0.1):
			active = false
			counter = 0
			sim.events.append(["hint", pos, hint])


## Cerca eletrica: liga e desliga a cada 2 s e mata quem encosta nela ligada (0x821A3610).
class ElectricFence extends SimObject:
	const PERIOD := 120
	var side: Vector2  # do centro do tile para a borda onde ela fica
	var center: Vector2
	var powered := false

	func setup(data: LevelData.LevelObject, _world: SimWorld) -> void:
		side = data.extra.normalized()
		center = pos + side * 0.5
		counter = data.flags * 2
		if counter >= PERIOD:
			powered = true
			counter -= PERIOD

	func tick(_sim: Simulation) -> void:
		counter += 1
		if counter >= PERIOD:
			powered = not powered
			counter = 0

	func ends() -> PackedVector2Array:
		return [center - side.orthogonal() * 0.5, center + side.orthogonal() * 0.5]

	func collide(sim: Simulation, who: SimBody) -> void:
		if not powered or not who is Ninja:
			return
		var line := ends()
		var near := Geometry2D.get_closest_point_to_segment(who.pos, line[0], line[1])
		if near.distance_squared_to(who.pos) < who.radius * who.radius:
			sim.ninja.kill(Ninja.Death.ELECTRIC, center, 3.0, Vector2.ZERO, who.pos)
