class_name LevelObjects
extends RefCounted
## Desenha os objetos parados de uma fase, direto dos dados dela (0x821D4180). Coordenadas em
## tiles, com Y para cima.

const LINK := Color8(0xA0, 0x30, 0xE0)  # do objeto ao interruptor
const NAMES := {
	LevelData.ObjectType.GOLD: "Gold", LevelData.ObjectType.MINE: "Mine", LevelData.ObjectType.LAUNCH_PAD: "LaunchPad",
	LevelData.ObjectType.BOUNCE_BLOCK: "BounceBlock", LevelData.ObjectType.FLOOR_GUARD: "FloorGuard",
	LevelData.ObjectType.ONE_WAY_PLATFORM: "OneWayPlatform", LevelData.ObjectType.THWUMP: "Thwump",
	LevelData.ObjectType.GAUSS_TURRET: "GaussTurret", LevelData.ObjectType.ZAP_DRONE: "ZapDrone",
	LevelData.ObjectType.ZAP_DRONE_CHASER: "ZapDroneChaser", LevelData.ObjectType.LASER_DRONE: "LaserDrone",
	LevelData.ObjectType.CHAIN_GUN_DRONE: "ChainGunDrone", LevelData.ObjectType.PLAYER_START: "Ninja",
	LevelData.ObjectType.HOMING_TURRET: "HomingTurret", LevelData.ObjectType.EXIT_DOOR: "ExitDoor",
	LevelData.ObjectType.NORMAL_DOOR: "NormalDoor", LevelData.ObjectType.LOCKED_DOOR: "LockedDoor",
	LevelData.ObjectType.TRAP_DOOR: "TrapDoor", LevelData.ObjectType.HINT_SWITCH: "HintSwitch",
	LevelData.ObjectType.LASER_DOOR: "LaserDoor", LevelData.ObjectType.ROTATING_TURRET: "RotatingTurret",
	LevelData.ObjectType.FORCE_FIELD_DRONE: "ForceFieldDrone",
}
const DRONES := [LevelData.ObjectType.ZAP_DRONE, LevelData.ObjectType.ZAP_DRONE_CHASER,
		LevelData.ObjectType.LASER_DRONE, LevelData.ObjectType.CHAIN_GUN_DRONE, LevelData.ObjectType.FORCE_FIELD_DRONE]
const FLOOR := Vector2(0.0, 0.1)  # onde a simulacao poe o ninja em relacao ao inicio

var ninja_colors: Array[Color] = []

var _ctx: UIContext


func _init(ctx: UIContext) -> void:
	_ctx = ctx


static func path(type: int) -> String:
	return "Characters/%s.nchar" % NAMES[type]


## `pixel`: tamanho de um pixel da tela, para as linhas.
func draw(canvas: CanvasItem, object: LevelData.LevelObject, pixel: float) -> void:
	if object.has_switch():
		_draw_link(canvas, object, pixel)
	var at := Transform2D(0.0, object.position)
	match object.type:
		LevelData.ObjectType.PLAYER_START:
			_show(canvas, "Ninja", SimView.ninja_base(object.position + FLOOR, 0.0, false), "stand", 0.0, ninja_colors)
		LevelData.ObjectType.LAUNCH_PAD, LevelData.ObjectType.ONE_WAY_PLATFORM, LevelData.ObjectType.THWUMP:
			_show(canvas, NAMES[object.type], Transform2D(object.extra.angle() - PI * 0.5, object.position))
		LevelData.ObjectType.NORMAL_DOOR, LevelData.ObjectType.LASER_DOOR:
			var side := object.extra.normalized()
			_show(canvas, NAMES[object.type], Transform2D(side.angle(), object.position + side * 0.5))
		LevelData.ObjectType.LOCKED_DOOR, LevelData.ObjectType.TRAP_DOOR:
			_show(canvas, NAMES[object.type], Transform2D(_side(object).angle(), object.position + _side(object) * 0.5))
			_show(canvas, NAMES[object.type] + "Switch", Transform2D(0.0, object.extra))
		LevelData.ObjectType.EXIT_DOOR:
			_show(canvas, "ExitDoor", at)
			_show(canvas, "ExitDoorSwitch", Transform2D(0.0, object.extra))
		LevelData.ObjectType.ROTATING_TURRET:
			_show(canvas, "RotatingTurret", at, "idle", fposmod(-object.extra.angle() / TAU, 1.0))
		_:
			var turn := fposmod(-_side(object).angle() / TAU, 1.0) if object.type in DRONES else 0.0
			_show(canvas, NAMES[object.type], at, "idle", turn)


func _draw_link(canvas: CanvasItem, object: LevelData.LevelObject, pixel: float) -> void:
	canvas.draw_line(object.position + _side(object) * 0.5, object.extra, LINK, pixel * 1.5)


static func _side(object: LevelData.LevelObject) -> Vector2:
	return SimWorld.DIRS[(object.flags >> 4) & 3]


func _show(canvas: CanvasItem, character_name: String, at: Transform2D, anim := "idle", value := 0.0,
		colors: Array[Color] = []) -> void:
	var character := _ctx.character("Characters/%s.nchar" % character_name)
	character.draw(canvas, at, character.pose(anim, value), colors)
