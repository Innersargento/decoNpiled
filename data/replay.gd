class_name Replay
extends RefCounted
## Partida gravada (Replays/*.dat): a fase e as entradas do jogador (0x8211BAF0).
## Rodar a simulacao com elas repete a partida.

## KILL: o jogador desistiu ou o tempo acabou; so existe nas partidas gravadas aqui.
enum Kind { PRESS = 1, RELEASE = 2, AXIS = 3, KILL = 4 }

const VERSION := 5
const INPUT := 1  # as outras entradas so dizem quem joga
const EVENT_SIZE := 24

var level: LevelData
var length := 0  # em passos
var start := 0  # passo em que o ninja aparece

var _steps: PackedInt32Array
var _kinds: PackedByteArray
var _values: PackedFloat32Array
var _last_axis := 0.0
var _last_jump := false


static func parse(bytes: PackedByteArray) -> Replay:
	var s := StreamPeerBuffer.new()
	s.data_array = bytes
	s.big_endian = true
	if bytes.size() < 36 or s.get_u32() != VERSION:
		push_error("Replay invalido")
		return null
	var replay := Replay.new()
	replay.length = s.get_u32()
	s.get_u32()
	replay.level = LevelData.read(s)
	if replay.level == null:
		return null
	var count := s.get_u32()
	if s.get_available_bytes() < count * EVENT_SIZE:
		push_error("Replay truncado")
		return null
	for i in count:
		var is_input := s.get_u32() == INPUT
		var step := s.get_u32()
		s.seek(s.get_position() + 8)  # ordem e jogador
		var kind := s.get_u32()
		var value := s.get_float()
		if is_input:
			replay._steps.append(step)
			replay._kinds.append(kind)
			replay._values.append(value)
		else:
			replay.start = step
	return replay


## Comeca a gravar uma partida nesta fase.
static func record(new_level: LevelData) -> Replay:
	var replay := Replay.new()
	replay.level = new_level
	return replay


## Chamar antes de cada passo, com as mesmas entradas dele.
func add_step(axis: float, jump: bool) -> void:
	if axis != _last_axis:
		_add(Kind.AXIS, axis)
	if jump != _last_jump:
		_add(Kind.PRESS if jump else Kind.RELEASE)
	_last_axis = axis
	_last_jump = jump
	length += 1


func add_kill() -> void:
	_add(Kind.KILL)


func _add(kind: Kind, value := 0.0) -> void:
	_steps.append(length)
	_kinds.append(kind)
	_values.append(value)


## Repete a partida, um passo por vez.
class Player:
	var sim: Simulation
	var step := 0
	var axis := 0.0
	var jump := false

	var _replay: Replay
	var _next := 0

	func _init(replay: Replay) -> void:
		_replay = replay
		sim = Simulation.new(replay.level)

	## Passo do primeiro comando; antes dele ninguem tocou no controle.
	func start() -> int:
		return _replay._steps[0] if not _replay._steps.is_empty() else _replay.length

	func finished() -> bool:
		return step >= _replay.length

	func advance() -> void:
		while _next < _replay._steps.size() and _replay._steps[_next] <= step:
			match _replay._kinds[_next]:
				Kind.PRESS: jump = true
				Kind.RELEASE: jump = false
				Kind.AXIS: axis = _replay._values[_next]
				Kind.KILL: sim.explode_ninja()
			_next += 1
		sim.step(axis, jump)
		step += 1
