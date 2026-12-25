class_name LevelData
extends RefCounted
## Fase original (.nlev). Formato lido das funcoes 0x821C19D8 (fase), 0x821C4938 (mapa)
## e 0x821C9710 (objeto). Ver docs/formato-nlev.md.

enum ObjectType {
	GOLD = 0, MINE = 1, LAUNCH_PAD = 2, BOUNCE_BLOCK = 3, FLOOR_GUARD = 4,
	ONE_WAY_PLATFORM = 5, THWUMP = 6, GAUSS_TURRET = 7, ZAP_DRONE = 8,
	ZAP_DRONE_CHASER = 9, LASER_DRONE = 10, CHAIN_GUN_DRONE = 11, PLAYER_START = 12,
	HOMING_TURRET = 13, EXIT_DOOR = 14, NORMAL_DOOR = 16, LOCKED_DOOR = 17,
	TRAP_DOOR = 19, HINT_SWITCH = 21, LASER_DOOR = 22, ROTATING_TURRET = 23,
	FORCE_FIELD_DRONE = 24,
}

const LEVEL_MAGIC := 0x4C45564C  # "LEVL"
const MAP_MAGIC := 0x4D415020  # "MAP "
const OBJECT_SIZE := 21


class LevelObject:
	var type: int
	var position: Vector2
	var extra: Vector2  # direcao ou posicao do interruptor, conforme o tipo
	var flags: int

	static func make(new_type: int, new_position: Vector2, new_extra := Vector2.ZERO, new_flags := 0) -> LevelObject:
		var object := LevelObject.new()
		object.type = new_type
		object.position = new_position
		object.extra = new_extra
		object.flags = new_flags
		return object

	## O interruptor fica longe do objeto e conta como parte dele.
	func has_switch() -> bool:
		return type in [ObjectType.EXIT_DOOR, ObjectType.LOCKED_DOOR, ObjectType.TRAP_DOOR]

	func copy() -> LevelObject:
		return make(type, position, extra, flags)


var width: int
var height: int
var tiles: PackedByteArray  # width * height, com a borda; linha 0 embaixo
var objects: Array[LevelObject] = []
var name_id: int = -1
var name: String = ""


static func parse(bytes: PackedByteArray) -> LevelData:
	var s := StreamPeerBuffer.new()
	s.data_array = bytes
	s.big_endian = true
	if bytes.size() < 24:
		return _fail("arquivo truncado")
	var level := read(s)
	if level != null and s.get_available_bytes() != 0:
		push_warning("Sobraram %d bytes no fim da fase" % s.get_available_bytes())
	return level


## Le uma fase no meio de outro arquivo, como nos replays.
static func read(s: StreamPeerBuffer) -> LevelData:
	if s.get_u32() != LEVEL_MAGIC:
		return _fail("identificador LEVL ausente")
	var version := s.get_u32()
	if version > 2:
		return _fail("versao %d desconhecida" % version)
	if s.get_u32() != MAP_MAGIC or s.get_u32() > 1:
		return _fail("mapa invalido")

	var level := LevelData.new()
	level.width = s.get_32()
	level.height = s.get_32()
	if level.width <= 4 or level.height <= 4 or level.width >= 60 or level.height >= 40:
		return _fail("tamanho %dx%d fora do limite" % [level.width, level.height])
	if s.get_available_bytes() < (level.width - 2) * (level.height - 2) + 4:
		return _fail("arquivo truncado")

	# O arquivo guarda so o miolo; a borda fica zerada, como no original.
	level.tiles.resize(level.width * level.height)
	for y in range(1, level.height - 1):
		for x in range(1, level.width - 1):
			level.tiles[y * level.width + x] = s.get_u8()

	var count := s.get_32()
	if count < 0 or s.get_available_bytes() < count * OBJECT_SIZE:
		return _fail("lista de objetos truncada")
	for i in count:
		var obj := LevelObject.new()
		obj.type = s.get_32()
		obj.position = Vector2(s.get_float(), s.get_float())
		obj.extra = Vector2(s.get_float(), s.get_float())
		obj.flags = s.get_u8()
		level.objects.append(obj)

	if version >= 2:
		level.name_id = s.get_32()
		if level.name_id == -1:
			var length := s.get_u8()
			level.name = (s.get_data(length)[1] as PackedByteArray).get_string_from_utf8()
	return level


static func empty(new_width: int, new_height: int) -> LevelData:
	var level := LevelData.new()
	level.width = new_width
	level.height = new_height
	level.tiles.resize(new_width * new_height)
	return level


func copy() -> LevelData:
	var out := empty(width, height)
	out.tiles = tiles.duplicate()
	for object in objects:
		out.objects.append(object.copy())
	out.name = name
	out.name_id = name_id
	return out


## A mesma fase em outro tamanho: o canto de baixo a esquerda fica no lugar e o que sobra para
## fora se perde (0x821C1208).
func resized(new_width: int, new_height: int) -> LevelData:
	var out := empty(new_width, new_height)
	out.name = name
	out.name_id = name_id
	for y in range(1, mini(height, new_height) - 1):
		for x in range(1, mini(width, new_width) - 1):
			out.tiles[y * new_width + x] = tiles[y * width + x]
	var area := Rect2(1, 1, new_width - 2, new_height - 2)
	for object in objects:
		if area.has_point(object.position) and (not object.has_switch() or area.has_point(object.extra)):
			out.objects.append(object.copy())
	return out


## O arquivo .nlev desta fase, versao 2.
func write() -> PackedByteArray:
	var s := StreamPeerBuffer.new()
	s.big_endian = true
	for value in [LEVEL_MAGIC, 2, MAP_MAGIC, 1, width, height]:
		s.put_u32(value)
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			s.put_u8(tiles[y * width + x])
	s.put_32(objects.size())
	for object in objects:
		s.put_32(object.type)
		for value: float in [object.position.x, object.position.y, object.extra.x, object.extra.y]:
			s.put_float(value)
		s.put_u8(object.flags)
	s.put_32(name_id)
	if name_id == -1:
		var text := name.to_utf8_buffer().slice(0, 255)
		s.put_u8(text.size())
		s.put_data(text)
	return s.data_array


## Tile para desenho e colisao: a borda e tudo fora do mapa contam como solido (0x821D3EB0).
func tile_at(x: int, y: int) -> int:
	if x <= 0 or y <= 0 or x >= width - 1 or y >= height - 1:
		return 1
	return tiles[y * width + x]


static func _fail(reason: String) -> LevelData:
	push_error("Fase invalida: " + reason)
	return null
