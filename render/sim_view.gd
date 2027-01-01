class_name SimView
extends Node2D
## Desenha os objetos e o ninja de uma simulacao com os personagens .nchar originais.

const NINJA_SCALE := Ninja.RADIUS * 2.0
const CHARACTERS := {
	LevelData.ObjectType.MINE: "Mine", LevelData.ObjectType.BOUNCE_BLOCK: "BounceBlock",
	LevelData.ObjectType.FLOOR_GUARD: "FloorGuard",
	LevelData.ObjectType.ZAP_DRONE: "ZapDrone", LevelData.ObjectType.ZAP_DRONE_CHASER: "ZapDroneChaser",
	LevelData.ObjectType.LASER_DRONE: "LaserDrone", LevelData.ObjectType.CHAIN_GUN_DRONE: "ChainGunDrone",
	LevelData.ObjectType.NORMAL_DOOR: "NormalDoor", LevelData.ObjectType.LOCKED_DOOR: "LockedDoor",
	LevelData.ObjectType.TRAP_DOOR: "TrapDoor", LevelData.ObjectType.FORCE_FIELD_DRONE: "ForceFieldDrone",
}
## Moveis desenhados so em volta da propria posicao: fora da area visivel, nao sao desenhados.
const COMPACT := [LevelData.ObjectType.THWUMP, LevelData.ObjectType.BOUNCE_BLOCK,
		LevelData.ObjectType.FLOOR_GUARD, LevelData.ObjectType.ZAP_DRONE, LevelData.ObjectType.ZAP_DRONE_CHASER,
		LevelData.ObjectType.LASER_DRONE, LevelData.ObjectType.CHAIN_GUN_DRONE,
		LevelData.ObjectType.FORCE_FIELD_DRONE, LevelData.ObjectType.ROTATING_TURRET]
const COMPACT_SIZE := 2.0  # tiles, com folga
## Passos ate as animacoes acabarem, com folga (0,2 s e 0,4 s).
const STILL_EVENTS := ["gold", "explosion", "launch"]  # quando algum parado muda
const PICKUP_TICKS := 30
const LAUNCH_TICKS := 60
## Quase sempre parados: ficam em camadas que so sao redesenhadas quando algum deles muda.
const STILL := [LevelData.ObjectType.GOLD, LevelData.ObjectType.MINE, LevelData.ObjectType.LAUNCH_PAD,
		LevelData.ObjectType.ONE_WAY_PLATFORM]
const VICTORIES := 9


## Objetos seguidos da lista, todos parados ou todos moveis. Na ordem da lista, o que fica por
## cima continua por cima.
class Layer extends Node2D:
	var objects: Array[SimObject] = []
	var still: bool
	var from := 0  # posicao do primeiro na lista da simulacao
	var look := -1  # o que foi desenhado por ultimo

const WIN_SLIDE := 5.0  # 0x8219AB00
## Animacoes de morte: marcam que ossos se soltam.
const WHOLE := "ragdoll"
const IN_PIECES := "ragdoll_detached"
const IN_HALF := "ragdoll_cutinhalf"

var sim: Simulation
var visible_area := Rect2()  # em tiles; vazia: a fase toda
var body: NinjaBody  # a ponta da faixa e, depois da morte, o corpo todo
## Faixa, roupa e colete. O traje classico (0x8274E70C).
var ninja_colors: Array[Color] = [Color8(255, 0, 0), Color8(0, 0, 0), Color8(160, 160, 160)]

var _data: GameData
var _characters: Dictionary = {}
var _natives: Dictionary = {}  # nome -> NativeCharacter
var _textures: Dictionary = {}
var _anim := "stand"
var _anim_time := 0.0
var _angles: Dictionary = {}  # objeto -> angulo suavizado
var _awake := 0  # passos em que ainda vale olhar os parados
var _canvas: Node2D  # a camada que esta sendo desenhada
var _fast: RefCounted  # NativeView: o desenho dos objetos em C++, ou null
var _layers := Node2D.new()
var _ninja := SmoothCanvas.new(_paint_ninja)  # por cima dos objetos
var _push: Vector2  # por passo, para os ossos que ganham fisica
var _push_center: Vector2


func _init(data: GameData) -> void:
	_data = data
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_layers)
	add_child(_ninja)


func show_simulation(new_sim: Simulation) -> void:
	sim = new_sim
	_anim = "stand"
	_anim_time = 0.0
	var parents := _character("Ninja").parents
	body = NativeNinjaBody.new(_native("Ninja"), parents) if Native.enabled else NinjaBody.new(parents)
	_move_body()
	_angles.clear()
	_fast = null
	if sim.native() != null and ClassDB.class_exists(&"NativeView"):
		_fast = Native.create(&"NativeView")
		_fast.setup(sim.native(), _native)
	_build_layers()


## Mostra o ninja na mesma pose e com as mesmas cores de outra vista.
func copy_look(other: SimView) -> void:
	_anim = other._anim
	_anim_time = other._anim_time
	ninja_colors = other.ninja_colors
	body = other.body


## Chamar depois de cada passo da simulacao.
func after_step() -> void:
	_update_ninja_animation()
	var blow := sim.ninja.blow
	if blow != null:
		_choose_wreck(blow.cause)
		if blow.force > 0.0:
			_step_body()  # os ossos nascem com a velocidade que o ninja tinha
			body.blast(blow.at, blow.force)
		_push = blow.velocity * Ninja.DT
		_push_center = blow.at
	_move_body()
	if sim.ninja.status == Ninja.Status.DEAD:
		sim.dead_points = body.touchable()
	_refresh_layers()


## Velocidade com que o corpo morto bateu no cenario neste passo.
func body_hits() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if sim.ninja.status == Ninja.Status.DEAD:
		for hit in body.hits:
			out.append(hit.speed)
	return out


## O corpo se partiu?
func is_torn() -> bool:
	return _anim in [IN_PIECES, IN_HALF]


## O que a camera deve enquadrar: o ninja, ou o corpo depois da morte (0x82191EF0).
func focus_points(look_ahead := LevelCamera.LOOK_AHEAD) -> PackedVector2Array:
	if sim.ninja.status == Ninja.Status.DEAD:
		return body.focus_points(look_ahead)
	return [sim.ninja.pos + sim.ninja.velocity * look_ahead]


func _build_layers() -> void:
	_awake = 1
	for layer in _layers.get_children():
		layer.free()
	var layer: Layer = null
	for i in sim.objects.size():
		var object := sim.objects[i]
		var still := object.type in STILL
		if layer == null or layer.still != still:
			layer = Layer.new()
			layer.still = still
			layer.from = i
			layer.draw.connect(_draw_layer.bind(layer))
			_layers.add_child(layer)
		layer.objects.append(object)


func _refresh_layers() -> void:
	for event: Array in sim.events:
		if event[0] in STILL_EVENTS:
			_awake = maxi(PICKUP_TICKS, LAUNCH_TICKS) + 2
	_awake -= 1
	for layer: Layer in _layers.get_children():
		if layer.still:
			if _awake < 0:
				continue
			var look := 0
			if _fast != null:
				look = _fast.look(layer.from, layer.objects.size())
			else:
				for object in layer.objects:
					look = look * 31 + _look(object)
			if look == layer.look:
				continue
			layer.look = look
		layer.queue_redraw()


## Numero que muda quando o desenho de um objeto parado muda.
func _look(object: SimObject) -> int:
	match object.type:
		LevelData.ObjectType.GOLD:
			return 0 if object.active else mini(object.counter, PICKUP_TICKS) + 1
		LevelData.ObjectType.LAUNCH_PAD:
			return mini(object.counter, LAUNCH_TICKS)
	return 1 if object.active else 0


func _draw_layer(layer: Layer) -> void:
	if _fast != null:
		_fast.draw(layer.get_canvas_item(), layer.from, layer.objects.size(), layer.still, visible_area)
		return
	_canvas = layer
	var area := visible_area.grow(COMPACT_SIZE)
	var all := layer.still or not visible_area.has_area()
	for object in layer.objects:
		if all or area.has_point(object.pos) or object.type not in COMPACT:
			_draw_object(object)


## Chamar quando o ninja ou a camera mudar.
func refresh_ninja() -> void:
	if body is NativeNinjaBody:
		_ninja.refresh(body.native.bounds())
	else:
		_ninja.refresh(_character("Ninja").bounds(Transform2D.IDENTITY, body.poses))


func _paint_ninja(canvas: CanvasItem) -> void:
	if body is NativeNinjaBody:
		body.native.draw(canvas.get_canvas_item(), ninja_colors)
	else:
		_character("Ninja").draw(canvas, Transform2D.IDENTITY, body.poses, ninja_colors)


func _move_body() -> void:
	if sim.ninja.status == Ninja.Status.ALIVE:
		_push = sim.ninja.velocity * Ninja.DT
		_push_center = sim.ninja.pos
	_step_body()


func _step_body() -> void:
	if body is NativeNinjaBody:
		body.step_native(sim.world, _ninja_base(), _anim, _pose_value(), _push, _push_center)
	else:
		body.step(sim.world, _ninja_base(), _character("Ninja").pose(_anim, _pose_value()), _push, _push_center)


## Como o corpo fica (0x8219A058): a mina despedaca, o laser corta ao meio, o resto derruba inteiro.
## Um corpo inteiro tocado depois por outra mina se despedaca uma vez em cada tres.
func _choose_wreck(cause: int) -> void:
	if is_torn():
		return
	var next := WHOLE
	if cause == Ninja.Death.LASER:
		next = IN_HALF
	elif cause == Ninja.Death.EXPLOSION and (_anim != WHOLE or randi() % 3 == 0):
		next = IN_PIECES
	_anim = next
	_anim_time = 0.0


func _draw_object(object: SimObject) -> void:
	var seconds := object.counter * Ninja.DT
	var at := Transform2D(0.0, object.pos)
	match object.type:
		LevelData.ObjectType.GOLD:
			if object.active:
				_show("Gold", at, "idle")
			elif seconds < _character("Gold").duration("pickup"):
				_show("Gold", at, "pickup", seconds)
		LevelData.ObjectType.MINE:
			if object.active:
				_show("Mine", at, "idle")
		LevelData.ObjectType.LAUNCH_PAD:
			_show("LaunchPad", _facing(object.pos, object.normal), "launch", seconds)
		LevelData.ObjectType.ONE_WAY_PLATFORM:
			_show("OneWayPlatform", _facing(object.pos, object.normal), "idle")
		LevelData.ObjectType.THWUMP:
			_show("Thwump", _facing(object.pos, object.normal), "idle")
		LevelData.ObjectType.EXIT_DOOR:
			_show("ExitDoor", at, "open" if object.open else "idle", seconds)
			_show("ExitDoorSwitch", Transform2D(0.0, object.switch_pos), "on" if object.open else "idle",
					seconds)
		LevelData.ObjectType.NORMAL_DOOR, LevelData.ObjectType.LOCKED_DOOR, LevelData.ObjectType.TRAP_DOOR:
			_draw_door(object, seconds)
		LevelData.ObjectType.LASER_DOOR:
			_show("LaserDoor", Transform2D(object.side.angle(), object.center), "idle")
		LevelData.ObjectType.HINT_SWITCH:
			_show("HintSwitch", at, "idle" if object.active else "off", seconds)
		LevelData.ObjectType.ZAP_DRONE, LevelData.ObjectType.ZAP_DRONE_CHASER, \
				LevelData.ObjectType.LASER_DRONE, LevelData.ObjectType.CHAIN_GUN_DRONE, \
				LevelData.ObjectType.FORCE_FIELD_DRONE:
			var way: Vector2 = SimWorld.DIRS[object.dir]
			if object is SimDrones.Shooter and object.state != SimDrones.Shooter.PATROL:
				way = object.aim - object.pos
			_show(CHARACTERS[object.type], at, "idle", _turn(object, way))
		LevelData.ObjectType.GAUSS_TURRET:
			_show("GaussTurret", at, "idle", _turn(object, object.aim - object.pos))
			if object.state == SimEnemies.GaussTurret.AIM or object.state == SimEnemies.GaussTurret.PREFIRE:
				var charged: float = 1.0 if object.state == SimEnemies.GaussTurret.PREFIRE \
						else 1.0 - object.charge / 60.0
				_show("GaussTurretAim", Transform2D(0.0, object.aim), "aim", charged)
		LevelData.ObjectType.HOMING_TURRET:
			_show("HomingTurret", at, "idle", _turn(object, sim.ninja.pos - object.pos))
			if object.state == SimEnemies.HomingTurret.FLYING:
				_show("HomingMissile", Transform2D(object.dir.angle(), object.missile), "idle")
		LevelData.ObjectType.ROTATING_TURRET:
			_show("RotatingTurret", at, "idle", fposmod(-object.direction().angle() / TAU, 1.0))
		_:
			_show(CHARACTERS[object.type], at, "idle")


func _draw_door(door: SimItems.Door, seconds: float) -> void:
	var at := Transform2D(PI * 0.5 if door.side % 2 == 0 else 0.0, door.center)
	match door.type:
		LevelData.ObjectType.NORMAL_DOOR:
			_show("NormalDoor", at, "close" if door.edges.closed else "open", seconds)
		LevelData.ObjectType.LOCKED_DOOR:
			_show("LockedDoor", at, "open" if door.used else "idle", seconds)
			_show("LockedDoorSwitch", Transform2D(0.0, door.switch_pos), "on" if door.used else "idle",
					seconds)
		LevelData.ObjectType.TRAP_DOOR:
			_show("TrapDoor", at, "close" if door.used else "idle", seconds)
			_show("TrapDoorSwitch", Transform2D(0.0, door.switch_pos), "on" if door.used else "idle",
					seconds)


func _show(character_name: String, at: Transform2D, anim: String, value := 0.0) -> void:
	if Native.enabled:
		_native(character_name).draw(_canvas.get_canvas_item(), at, anim, value)
		return
	var character := _character(character_name)
	character.draw(_canvas, at, character.pose(anim, value))


func _facing(pos: Vector2, normal: Vector2) -> Transform2D:
	return Transform2D(normal.angle() - PI * 0.5, pos)


## Fracao de volta em sentido horario, com o giro suave do original (0x821A12E0).
func _turn(object: SimObject, way: Vector2) -> float:
	var target := -way.angle()
	var angle: float = lerp_angle(_angles.get(object, target), target, 12.0 * Ninja.DT)
	_angles[object] = angle
	return fposmod(angle / TAU, 1.0)


func _update_ninja_animation() -> void:
	var ninja := sim.ninja
	if ninja.status == Ninja.Status.DEAD:
		return
	var next := "stand"
	match ninja.state:
		Ninja.State.AIR, Ninja.State.JUMP:
			next = "fall" if ninja.velocity.y < 0.0 else "jump"
		Ninja.State.RUN:
			next = "run"
		Ninja.State.SKID:
			next = "skid"
		Ninja.State.WALL:
			next = "wallslide"
	if ninja.status == Ninja.Status.WON:
		next = _anim if _anim.begins_with("victory") else "victory%d" % (randi() % VICTORIES)
	if next != _anim:
		_anim = next
		_anim_time = 0.0
	_anim_time += Ninja.DT * (absf(ninja.velocity.x) if next == "run" else 1.0)


## Instante da animacao do ninja.
func _pose_value() -> float:
	var value := _anim_time
	match _anim:  # estas seguem a velocidade em vez do tempo
		"jump":
			value = _inverted("jump", sim.ninja.velocity.y)
		"skid":
			value = _inverted("skid", absf(sim.ninja.velocity.x))
		"fall":
			value = -sim.ninja.velocity.y
	return value


func _inverted(anim: String, value: float) -> float:
	var speed: float = _character("Ninja").animations[anim].speed
	return (1.0 - clampf(value * speed, 0.0, 1.0)) / speed


func _ninja_base() -> Transform2D:
	if sim.ninja.status == Ninja.Status.DEAD:
		return ninja_base(sim.ninja.pos, 0.0, false)
	if sim.ninja.status == Ninja.Status.WON:
		var speed: float = _character("Ninja").animations[_anim].speed
		var slide := clampf(_anim_time * speed * WIN_SLIDE, 0.0, 1.0)
		return ninja_base(sim.ninja.pos.lerp(sim.ninja.win_pos, slide), 0.0, sim.ninja.facing_left)
	return ninja_base(sim.ninja.pos, sim.ninja.angle, sim.ninja.facing_left)


static func ninja_base(pos: Vector2, angle: float, facing_left: bool) -> Transform2D:
	var mirror := Vector2(-NINJA_SCALE if facing_left else NINJA_SCALE, NINJA_SCALE)
	return Transform2D(angle, pos) * Transform2D(0.0, mirror, 0.0, Vector2(0.0, -0.1))


func _character(character_name: String) -> Character:
	if not _characters.has(character_name):
		_characters[character_name] = Character.parse(
				_data.read("Characters/%s.nchar" % character_name), _texture)
	return _characters[character_name]


func _native(character_name: String) -> RefCounted:
	if not _natives.has(character_name):
		_natives[character_name] = Native.create(&"NativeCharacter")
		_natives[character_name].parse(_data.read("Characters/%s.nchar" % character_name), _texture)
	return _natives[character_name]


func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = _data.load_texture(path)
	return _textures[path]
