class_name GameSounds
extends RefCounted
## Transforma o que acontece na simulacao em som. So observa: a simulacao nao conhece o audio.

## evento da simulacao -> som
const EVENTS := {
	"jump": "NinjaJump", "land": "NinjaLand", "gold": "Gold", "explosion": "Mine",
	"launch": "Launchpad", "exit_open": "Switch", "door_open": "NormalDoorOpen",
	"door_close": "NormalDoorClose", "door_unlock": "LockedDoorOpen", "door_trap": "TrapDoor",
	"guard": "FloorGuard", "chase": "ChasingDrone", "gauss_ready": "TurretActivate",
	"gauss": "TurretShoot", "missile": "MissileLaunch", "missile_explosion": "MissileExplode",
	"laser_charge": "LaserCharge", "gun_start": "ChainGunActivate", "bullet": "ChainGunShoot",
	"gun_stop": "ChainGunDeactivate", "force": "ForceFieldDroneShoot",
}
## As outras mortes nao tem som proprio: quem fala e a mina, o missil ou o tiro (0x821976B8).
const DEATHS := {
	Ninja.Death.ELECTRIC: "NinjaDieElectricShock", Ninja.Death.IMPACT: "NinjaDieRagdollBreakBones",
	Ninja.Death.LASER: "LaserDeath",
}
const HIT_SPEED := 2.0  # tiles por segundo
const HIT_VOLUME := 0.2

static var gore := true

var volume: float  # 0 deixa esta partida muda

var _player: SoundPlayer
var _loops: Dictionary = {}  # os continuos que esta partida ligou


func _init(player: SoundPlayer, new_volume := 1.0) -> void:
	_player = player
	volume = new_volume


func level_loaded() -> void:
	_update_loops({})


## Chamar depois de cada passo. `hits` sao as velocidades com que o corpo bateu no cenario;
## partido (`torn`), as batidas soam molhadas (0x8219A280).
func after_step(sim: Simulation, hits: PackedFloat32Array, torn: bool) -> void:
	if volume <= 0.0:
		_update_loops({})
		return
	for event: Array in sim.events:
		if event[0] == "death":
			if DEATHS.has(sim.ninja.death):
				_player.play(DEATHS[sim.ninja.death], volume)
		elif EVENTS.has(event[0]):
			_player.play(EVENTS[event[0]], volume)
	var body := "NinjaDieRagdollWet" if gore and torn else "NinjaDieRagdollDry"
	for speed in hits:
		if speed > HIT_SPEED:
			_player.play(body, minf((speed - HIT_SPEED) * HIT_VOLUME, 1.0) * volume)
	_update_loops(_wanted_loops(sim))


func _update_loops(wanted: Dictionary) -> void:
	for key: Variant in _loops.keys():
		if not wanted.has(key):
			_player.stop_loop(key)
			_loops.erase(key)
	for key: Variant in wanted:
		if _player.has_loop(key):
			_player.set_loop_volume(key, wanted[key][1] * volume)
		else:
			_loops[key] = true
			_player.start_loop(key, wanted[key][0], wanted[key][1] * volume)


## chave -> [som, volume] do que deve estar soando agora.
func _wanted_loops(sim: Simulation) -> Dictionary:
	var out := {}
	var ninja := sim.ninja
	if ninja.status == Ninja.Status.ALIVE:  # 0x82196CE8
		if ninja.state == Ninja.State.SKID:
			var along := absf(ninja.velocity.cross(ninja.floor_normal))
			out[[self, "skid"]] = ["NinjaSlideLoop", clampf(along * 0.5, 0.0, 1.0)]
		elif ninja.state == Ninja.State.WALL:
			out[[self, "wall"]] = ["NinjaWallSlideLoop", clampf(ninja.velocity.length() * 0.1, 0.0, 1.0)]
	for object in sim.objects:
		if object is SimEnemies.HomingTurret and object.state == SimEnemies.HomingTurret.FLYING:
			out[object] = ["MissileLoop", object.speed / SimEnemies.HomingTurret.MAX_SPEED]
		elif object is SimDrones.Laser and object.state == SimDrones.Shooter.FIRE:
			out[object] = ["LaserLoop", 1.0]
		elif object is SimItems.ElectricFence and object.powered:  # 0x821A39B8
			out[object] = ["NinjaDieElectricShock", 1.0]
		elif object is SimEnemies.RotatingTurret:  # comeca alto e baixa no passo seguinte (0x821AA358)
			out[object] = ["LaserLoop", 0.3 if _player.has_loop(object) else 1.0]
	return out
