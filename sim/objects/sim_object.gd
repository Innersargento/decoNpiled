class_name SimObject
extends RefCounted
## Base dos objetos da fase. Medidas em 0x8277B408; ver docs/objetos.md.

const DT := Ninja.DT
const TOUCH_DEAD := [LevelData.ObjectType.MINE, LevelData.ObjectType.LAUNCH_PAD, LevelData.ObjectType.BOUNCE_BLOCK,
		LevelData.ObjectType.ONE_WAY_PLATFORM, LevelData.ObjectType.FLOOR_GUARD, LevelData.ObjectType.THWUMP,
		LevelData.ObjectType.ZAP_DRONE, LevelData.ObjectType.ZAP_DRONE_CHASER]

var type: int
var pos: Vector2
var state := 0
var counter := 0  # passos desde a ultima troca de estado
var active := true
var touches_dead := false  # tambem age sobre o corpo do ninja


static func create(data: LevelData.LevelObject, world: SimWorld) -> SimObject:
	var object: SimObject
	match data.type:
		LevelData.ObjectType.GOLD: object = SimItems.Gold.new()
		LevelData.ObjectType.MINE: object = SimItems.Mine.new()
		LevelData.ObjectType.LAUNCH_PAD: object = SimItems.LaunchPad.new()
		LevelData.ObjectType.BOUNCE_BLOCK: object = SimItems.BounceBlock.new()
		LevelData.ObjectType.ONE_WAY_PLATFORM: object = SimItems.OneWay.new()
		LevelData.ObjectType.EXIT_DOOR: object = SimItems.ExitDoor.new()
		LevelData.ObjectType.NORMAL_DOOR, LevelData.ObjectType.LOCKED_DOOR, \
				LevelData.ObjectType.TRAP_DOOR: object = SimItems.Door.new()
		LevelData.ObjectType.HINT_SWITCH: object = SimItems.HintSwitch.new()
		LevelData.ObjectType.FLOOR_GUARD: object = SimEnemies.FloorGuard.new()
		LevelData.ObjectType.THWUMP: object = SimEnemies.Thwump.new()
		LevelData.ObjectType.GAUSS_TURRET: object = SimEnemies.GaussTurret.new()
		LevelData.ObjectType.HOMING_TURRET: object = SimEnemies.HomingTurret.new()
		LevelData.ObjectType.ROTATING_TURRET: object = SimEnemies.RotatingTurret.new()
		LevelData.ObjectType.ZAP_DRONE, LevelData.ObjectType.ZAP_DRONE_CHASER:
			object = SimDrones.Zap.new()
		LevelData.ObjectType.LASER_DRONE: object = SimDrones.Laser.new()
		LevelData.ObjectType.CHAIN_GUN_DRONE: object = SimDrones.ChainGun.new()
		LevelData.ObjectType.FORCE_FIELD_DRONE: object = SimDrones.ForceField.new()
		LevelData.ObjectType.LASER_DOOR: object = SimItems.ElectricFence.new()
		_:
			return null
	object.type = data.type
	object.touches_dead = data.type in TOUCH_DEAD
	object.pos = data.position
	object.setup(data, world)
	return object


func setup(_data: LevelData.LevelObject, _world: SimWorld) -> void:
	pass


func tick(_sim: Simulation) -> void:
	pass


## `who`: o ninja vivo ou, nos objetos com `touches_dead`, um ponto do corpo.
func collide(_sim: Simulation, _who: SimBody) -> void:
	pass


func set_state(new_state: int) -> void:
	state = new_state
	counter = 0


func touches(who: SimBody, center: Vector2, radius: float) -> bool:
	var reach := radius + who.radius
	return center.distance_squared_to(who.pos) < reach * reach


## Direcao cardinal mais proxima de um vetor: 0 cima, 1 direita, 2 baixo, 3 esquerda.
static func side_of(dir: Vector2) -> int:
	if absf(dir.x) > absf(dir.y):
		return 1 if dir.x > 0.0 else 3
	return 0 if dir.y >= 0.0 else 2
