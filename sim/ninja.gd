class_name Ninja
extends SimBody
## Fisica do ninja (0x821998E8 e 0x82199820). Constantes de 0x82198210, em tiles e segundos.

enum State { AIR, JUMP, RUN, SKID, STAND, WALL }
enum Status { ALIVE, DEAD, WON }
enum Death { ELECTRIC = 1, EXPLOSION, CHAIN_GUN, GAUSS, IMPACT, LASER }

const DT := 1.0 / 60.0
const RADIUS := 0.41666666
const MAX_SPEED := 8.3333
const AIR_ACCEL := 6.66667
const GROUND_ACCEL := 10.0
const GRAVITY := 10.0
const GRAVITY_JUMPING := 1.66667
const DRAG := 0.4
const WALL_FRICTION := 5.2
const SKID_FRICTION := 3.2
const STAND_FRICTION := 6.0
const JUMP_SPEED := 1.66667
const JUMP_EXTRA := 3.3333
const JUMP_FRAMES := 45
const STAND_SPEED := 0.1666
const IMPACT_SPEED := 12.0
const SKIN := 0.01
const WALL_PROBE := 0.05
const FAR := Vector2(-1000.0, -1000.0)  # sem centro (0x821994F0)

var state := State.AIR
var status := Status.ALIVE
var death := 0
var blow: Blow  # a deste passo, se houve
var win_pos: Vector2
var facing_left := false
var in_air := true
var heavy := true
var touching_wall := false
var wall_normal := Vector2.ZERO
var floor_normal := Vector2.ZERO
var angle := 0.0
var jump_dir := Vector2.UP * -1.0  # do ultimo pulo
var gold := 0
var state_ticks := 0  # para a animacao
var events: Array[String] = []

var _accel := Vector2.ZERO
var _axis := 0.0  # -1 a 1, em tercos
var _jump_held := false
var _jump_pressed := false
var _jump_ticks := 0
var _pending_blow: Blow


func _init(start: Vector2) -> void:
	radius = RADIUS
	pos = start
	prev_pos = start


func set_input(axis: float, jump: bool) -> void:
	_jump_pressed = _jump_pressed or (jump and not _jump_held)
	_jump_held = jump
	_axis = axis


## Uma pancada que mata, ou que atinge o corpo ja morto (0x82197A90).
class Blow:
	var cause: int
	var at: Vector2  # de onde vem
	var force: float  # empurrao para longe de `at`
	var velocity: Vector2  # com que o corpo sai voando
	var touched: Vector2  # o que foi atingido


## A morte so vale no proximo passo, como no original.
func kill(cause: int, at: Vector2, force: float, new_velocity: Vector2, touched: Vector2) -> void:
	if status == Status.WON or _pending_blow != null:
		return
	_pending_blow = Blow.new()
	_pending_blow.cause = cause
	_pending_blow.at = at
	_pending_blow.force = force
	_pending_blow.velocity = new_velocity
	_pending_blow.touched = touched


## `door`: para onde o ninja desliza, em vez de continuar andando (0x8219AA60).
func win(door: Vector2) -> void:
	if status == Status.ALIVE:
		status = Status.WON
		win_pos = door


func tick() -> void:
	blow = _pending_blow
	_pending_blow = null
	if blow != null and status == Status.ALIVE:
		status = Status.DEAD
		death = blow.cause
	if status != Status.ALIVE:
		return
	_integrate()
	if floor_normal != Vector2.ZERO:
		floor_normal = floor_normal.normalized()
	_move_sideways()
	if velocity.x > 0.1:
		facing_left = false
	elif velocity.x < -0.1:
		facing_left = true
	var old := state
	_update_state()
	state_ticks = state_ticks + 1 if state == old else 0
	touching_wall = false
	in_air = true
	floor_normal = Vector2.ZERO
	_jump_pressed = false


## Colisao com o cenario, depois dos objetos.
func collide_world(world: SimWorld) -> void:
	if status != Status.ALIVE:
		return
	for i in 2:
		var contact := world.deepest_contact(pos, RADIUS, velocity)
		if contact == null:
			break
		_respond(contact)
	if in_air and not touching_wall:
		var reach := RADIUS + WALL_PROBE
		if world.ray(pos, Vector2.LEFT, reach) != SimWorld.NO_HIT:
			_touch_wall(Vector2.RIGHT)
		elif world.ray(pos, Vector2.RIGHT, reach) != SimWorld.NO_HIT:
			_touch_wall(Vector2.LEFT)
	var target := 0.0 if in_air else floor_normal.angle() - PI * 0.5
	angle += (target - angle) * DT * 16.0


## Contato com um objeto solido (0x82199C90).
func push(normal: Vector2, depth: float, new_velocity: Vector2) -> void:
	pos += normal * depth
	velocity = new_velocity
	if absf(normal.y) < 0.01:
		_touch_wall(normal)
	elif normal.y > 0.0:
		in_air = false
		floor_normal += normal


func launch(new_velocity: Vector2) -> void:
	velocity = new_velocity
	pos += velocity * DT
	heavy = true
	_set_state(State.AIR)


func _integrate() -> void:
	prev_pos = pos
	if absf(velocity.x) < 0.001:
		velocity.x = 0.0
	if absf(_accel.x) < 0.001:
		_accel.x = 0.0
	velocity += _accel * DT
	pos += velocity * DT
	pos.y = maxf(pos.y, 0.0)
	_accel = Vector2(0.0, -(GRAVITY if heavy else GRAVITY_JUMPING)) - velocity * DRAG


func _move_sideways() -> void:
	if _axis == 0.0:
		return
	if state == State.WALL and wall_normal.x * _axis <= 0.0:
		return
	var dir := Vector2.RIGHT
	if not in_air and absf(floor_normal.y) >= 0.95 * absf(floor_normal.x):
		dir = Vector2(floor_normal.y, -floor_normal.x)
	if absf(velocity.dot(dir)) < MAX_SPEED:
		_accel += dir * _axis * (AIR_ACCEL if in_air else GROUND_ACCEL)


func _update_state() -> void:
	var n := floor_normal
	var along := velocity.x * n.y - velocity.y * n.x  # velocidade ao longo do chao
	match state:
		State.AIR:
			if not in_air:
				_land()
			elif touching_wall:
				if _jump_pressed:
					_jump(Vector2(wall_normal.x * 1.5, wall_normal.y + 0.7))
				elif velocity.y < 0.0 and wall_normal.x * _axis < 0.0:
					heavy = true
					_set_state(State.WALL)
		State.JUMP:
			if not in_air and velocity.y <= 0.0:
				_land()
			else:
				_jump_ticks += 1
				if not _jump_held or _jump_ticks > JUMP_FRAMES:
					heavy = true
					_set_state(State.AIR)
		State.RUN:
			if in_air:
				heavy = true
				_set_state(State.AIR)
			elif not _ground_jump():
				if absf(along) * velocity.x * _axis <= 0.0:
					_start_skid()
				elif _axis * n.x < 0.0 and absf(velocity.x) < MAX_SPEED:
					var slope := absf(n.y) * 0.5  # ajuda para subir rampas
					_accel.x += GROUND_ACCEL * slope * (n.y if n.x < 0.0 else -n.y)
					_accel.y += GROUND_ACCEL * absf(n.x) * slope
		State.SKID:
			if in_air:
				heavy = true
				_set_state(State.AIR)
			elif not _ground_jump():
				if velocity.x * absf(along) * _axis > 0.0:
					heavy = true
					_set_state(State.RUN)
				elif absf(along) < STAND_SPEED:
					heavy = true
					_set_state(State.STAND)
				else:
					_accel += Vector2(-n.y, n.x) * SKID_FRICTION * velocity.x
		State.STAND:
			if in_air:
				heavy = true
				_set_state(State.AIR)
			elif not _ground_jump():
				if _axis != 0.0:
					heavy = true
					_set_state(State.RUN)
				elif absf(along) >= STAND_SPEED:
					_start_skid()
				else:
					_accel -= velocity * STAND_FRICTION
		State.WALL:
			facing_left = wall_normal.x > 0.0
			if not in_air:
				_land()
			elif not touching_wall:
				heavy = true
				_set_state(State.AIR)
			elif _jump_pressed:
				if _axis * wall_normal.x < 0.0:
					_jump(Vector2(wall_normal.x, wall_normal.y + 0.5))
				else:
					_jump(Vector2(wall_normal.x * 1.5, wall_normal.y + 0.7))
			elif _axis * wall_normal.x > 0.0:
				heavy = true
				_set_state(State.AIR)
			else:
				_accel.y -= WALL_FRICTION * velocity.y


func _ground_jump() -> bool:
	if not _jump_pressed:
		return false
	_jump(Vector2(0.0, 0.7) if _axis * floor_normal.x < 0.0 else floor_normal)
	return true


func _jump(dir: Vector2) -> void:
	if absf(dir.x) < 0.01:
		dir.x = 0.0
	if absf(dir.y) < 0.01:
		dir.y = 0.0
	jump_dir = dir
	heavy = false
	if velocity.x * dir.x < 0.0:
		velocity.x = 0.0
	if velocity.y * dir.y < 0.0:
		velocity.y = 0.0
	velocity += Vector2(dir.x * JUMP_SPEED, dir.y * (JUMP_SPEED + JUMP_EXTRA))
	angle = 0.0
	_jump_ticks = 0
	_set_state(State.JUMP)
	events.append("jump")


func _land() -> void:
	heavy = true
	events.append("land")
	if _axis * velocity.x > 0.0:
		_set_state(State.RUN)
	else:
		_start_skid()


func _start_skid() -> void:
	heavy = true
	_set_state(State.SKID)


func _set_state(new_state: State) -> void:
	state = new_state


func _touch_wall(normal: Vector2) -> void:
	touching_wall = true
	wall_normal = normal


func _respond(contact: SimWorld.Contact) -> void:
	if contact.depth > RADIUS * 0.8:
		kill(Death.EXPLOSION, pos, 3.0, Vector2.ZERO, pos)  # esmagado
		return
	var n := contact.normal
	pos += n * (contact.depth - SKIN * (-1.0 if n.y < 0.0 else 1.0))
	var into := velocity.dot(n)
	if absf(into) > IMPACT_SPEED:
		kill(Death.IMPACT, FAR, 0.0, velocity, pos)
		return
	velocity -= n * into
	if absf(n.y) < 0.01:
		_touch_wall(n)
	elif n.y > 0.0:
		in_air = false
		floor_normal += n
