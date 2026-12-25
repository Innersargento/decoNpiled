extends SceneTree
## Importacao: pacotes montados aqui, inteiros e estragados. Com --rom=<arquivo> tenta tambem uma
## copia de verdade e compara com --assets=<pasta>, se for dada.

const BLOCK := XblaPackage.BLOCK

var failures := 0


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	GameImporter.folder = "user://test_import"
	var small := _noise(5000, 1)
	var large := _noise(400 * BLOCK + 77, 2)  # passa de duas tabelas de SHA-1
	for copies in [1, 2]:
		var bytes := _build({"small.bin": small, "large.bin": large}, copies)
		var package := XblaPackage.new()
		_check(package.open(bytes) and package.files.size() == 2, "abrir, tabelas x%d" % copies)
		_check(package.read("small.bin") == small and package.read("large.bin") == large, "conteudo x%d" % copies)
		_check(package.read("outro").is_empty(), "arquivo que nao existe")
		bytes[package._block_at(package.files["large.bin"].start + 200) + 9] ^= 1
		package = XblaPackage.new()
		_check(package.open(bytes) and package.read("large.bin").is_empty(), "bloco estragado e recusado")
		_check(package.read("small.bin") == small, "o outro arquivo continua bom")
		_check(_import(bytes) == GameImporter.NOT_FOUND, "pacote de outro jogo")
		_check(not XblaPackage.new().open(bytes.slice(0, 0xB000)), "pacote cortado")
	_check(_import(_noise(9000, 3)) == GameImporter.NOT_FOUND, "arquivo qualquer")
	_check(_import(PackedByteArray()) == GameImporter.NOT_FOUND, "arquivo vazio")
	_check(_import("PK nada".to_ascii_buffer()) == GameImporter.NOT_FOUND, "zip invalido")
	_check(_import(_build({"Data0.zip": small, "Data1.zip": large}, 1)) == GameImporter.NOT_FOUND, "zips falsos")
	_check(GameImporter.import_file("user://nao_existe") == GameImporter.UNREADABLE, "arquivo que sumiu")
	_check(DirAccess.get_files_at(GameImporter.folder).is_empty(), "nada fica para tras")
	var rom := _argument("--rom=")
	if not rom.is_empty():
		_real(rom, _argument("--assets="))
	for file in DirAccess.get_files_at(GameImporter.folder):
		DirAccess.remove_absolute(GameImporter.folder.path_join(file))
	DirAccess.remove_absolute(GameImporter.folder)
	DirAccess.remove_absolute("user://test_import.bin")
	print("importacao: %d falhas" % failures)
	quit(1 if failures > 0 else 0)


func _real(rom: String, assets: String) -> void:
	var started := Time.get_ticks_msec()
	_check(GameImporter.import_file(rom) == "", "copia de verdade")
	print("copia de verdade em %d ms" % (Time.get_ticks_msec() - started))
	var folder := GameImporter.folder
	_check(DirAccess.get_files_at(folder).size() == 3, "tres arquivos: %s" % DirAccess.get_files_at(folder))
	var zip := ZIPReader.new()
	_check(zip.open(folder.path_join(GameData.EXTRA)) == OK and zip.file_exists(Achievements.ART % 12), "desenhos")
	if not assets.is_empty():
		for file: String in GameData.ZIPS:
			_check(FileAccess.get_sha256(folder.path_join(file)) == FileAccess.get_sha256(assets.path_join(file)),
					"%s igual" % file)


func _import(bytes: PackedByteArray) -> String:
	var file := FileAccess.open("user://test_import.bin", FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	return GameImporter.import_file("user://test_import.bin")


func _noise(size: int, number: int) -> PackedByteArray:
	var random := RandomNumberGenerator.new()
	random.seed = number
	var out := PackedByteArray()
	out.resize(size)
	for i in size:
		out[i] = random.randi() & 0xFF
	return out


## Pacote minimo: bloco 0 com a lista de arquivos, e cada arquivo em blocos seguidos.
func _build(contents: Dictionary, copies: int) -> PackedByteArray:
	var layout := XblaPackage.new()
	layout._first = 0xB000
	layout._copies = copies
	var table := PackedByteArray()
	table.resize(BLOCK)
	var data := PackedByteArray()
	data.resize(BLOCK)
	var ends := {0: true}
	var at := 0
	for file: String in contents:
		var start := data.size() / BLOCK
		var size: int = contents[file].size()
		for i in file.length():
			table[at + i] = file.unicode_at(i)
		table[at + 0x28] = 0x40 | file.length()
		for i in 3:
			table[at + 0x2F + i] = start >> 8 * i & 0xFF
		table[at + 0x32] = 0xFF
		table[at + 0x33] = 0xFF
		for i in 4:
			table[at + 0x34 + i] = size >> 8 * (3 - i) & 0xFF
		data.append_array(contents[file])
		data.resize(ceili(data.size() / float(BLOCK)) * BLOCK)
		ends[data.size() / BLOCK - 1] = true
		at += 0x40
	for i in BLOCK:
		data[i] = table[i]
	var count := data.size() / BLOCK
	var out := PackedByteArray()
	out.resize(layout._block_at(count - 1) + BLOCK)
	for i in 4:
		out[i] = "LIVE".unicode_at(i)
	out[0x342] = 0xAD
	out[0x343] = 0x0E
	out[0x379 + 2] = 1 if copies == 1 else 0
	out[0x379 + 3] = 1
	for block in count:
		var piece := data.slice(block * BLOCK, (block + 1) * BLOCK)
		var place := layout._block_at(block)
		var context := HashingContext.new()
		context.start(HashingContext.HASH_SHA1)
		context.update(piece)
		var record := context.finish()
		var next := 0xFFFFFF if ends.has(block) else block + 1
		record.append_array([0x80, next >> 16 & 0xFF, next >> 8 & 0xFF, next & 0xFF])
		var record_at := layout._table_at(block) + (copies - 1) * BLOCK + block % 0xAA * 0x18
		for i in record.size():
			out[record_at + i] = record[i]
		for i in BLOCK:
			out[place + i] = piece[i]
	return out


func _argument(name: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(name):
			return arg.trim_prefix(name)
	return ""


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FALHOU: ", what)
