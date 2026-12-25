class_name XblaPackage
extends RefCounted
## Le os arquivos de dentro de um pacote de Xbox 360 (STFS: LIVE, PIRS ou CON). Cada bloco e
## conferido com o SHA-1 que o pacote guarda, entao uma copia estragada e recusada.

const MAGICS := ["LIVE", "PIRS", "CON "]
const BLOCK := 0x1000
const VOLUME := 0x379  # descritor do volume
const PER_TABLE := 0xAA  # blocos por tabela de SHA-1
const PER_GROUP := 0x70E4  # blocos por tabela de tabelas
const HASH := 0x18
const ENTRY := 0x40
const NAME := 0x28


class Entry:
	var start: int
	var size: int


var files: Dictionary = {}  # nome -> Entry, so da raiz

var _bytes: PackedByteArray
var _first := 0  # onde acaba o cabecalho
var _copies := 1  # pacotes regravaveis guardam cada tabela em dobro


static func is_package(bytes: PackedByteArray) -> bool:
	return bytes.size() > BLOCK and bytes.slice(0, 4).get_string_from_ascii() in MAGICS


## Devolve false se nao for um pacote legivel.
func open(bytes: PackedByteArray) -> bool:
	if not is_package(bytes):
		return false
	_bytes = bytes
	_first = (_big(0x340, 4) + BLOCK - 1) / BLOCK * BLOCK
	_copies = 1 if bytes[VOLUME + 2] & 1 else 2
	var table := _chain(_little(VOLUME + 5, 3), _little(VOLUME + 3, 2) * BLOCK)
	for at in range(0, table.size(), ENTRY):
		var flags := table[at + NAME]
		if flags & 0x3F == 0:
			break
		if flags & 0x80 or table[at + 0x32] != 0xFF or table[at + 0x33] != 0xFF:
			continue  # pasta, ou arquivo dentro de uma
		var entry := Entry.new()
		entry.start = table[at + 0x2F] | table[at + 0x30] << 8 | table[at + 0x31] << 16
		entry.size = table[at + 0x34] << 24 | table[at + 0x35] << 16 | table[at + 0x36] << 8 | table[at + 0x37]
		files[table.slice(at, at + (flags & 0x3F)).get_string_from_ascii()] = entry
	return not files.is_empty()


## Vazio se o arquivo nao existir ou estiver estragado.
func read(file_name: String) -> PackedByteArray:
	var entry: Entry = files.get(file_name)
	return PackedByteArray() if entry == null else _chain(entry.start, entry.size)


func _chain(block: int, size: int) -> PackedByteArray:
	var out := PackedByteArray()
	if size > _bytes.size():
		return out
	while out.size() < size:
		var data := _bytes.slice(_block_at(block), _block_at(block) + BLOCK)
		var record := _record(block, data)
		if record < 0:
			return PackedByteArray()
		out.append_array(data)
		block = _big(record + 0x15, 3)
	out.resize(size)
	return out


## Onde esta o registro (SHA-1 e proximo bloco) que confere com `data`, ou -1.
func _record(block: int, data: PackedByteArray) -> int:
	if data.size() < BLOCK:
		return -1
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA1)
	context.update(data)
	var sha := context.finish()
	for copy in _copies:
		var at := _table_at(block) + copy * BLOCK + block % PER_TABLE * HASH
		if _bytes.slice(at, at + 20) == sha:
			return at
	return -1


## Antes de cada 170 blocos vem a tabela deles; a cada 170 tabelas, mais uma, e assim por diante.
func _block_at(block: int) -> int:
	var tables := block / PER_TABLE + 1
	if block >= PER_TABLE:
		tables += block / PER_GROUP + 1
	if block >= PER_GROUP:
		tables += 1
	return _first + (block + tables * _copies) * BLOCK


func _table_at(block: int) -> int:
	return _block_at(block - block % PER_TABLE) - _copies * BLOCK


func _big(at: int, count: int) -> int:
	var value := 0
	for i in count:
		value = value << 8 | _bytes[at + i]
	return value


func _little(at: int, count: int) -> int:
	var value := 0
	for i in count:
		value |= _bytes[at + i] << 8 * i
	return value
