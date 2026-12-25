class_name GameImporter
extends RefCounted
## Tira de uma copia XBLA do N+ os arquivos que o jogo usa e os guarda em GameData.FOLDER.
## Aceita o pacote ou um zip com ele dentro.

const NOT_FOUND := "This file is not an N+ XBLA package."
const DAMAGED := "The package is damaged. Try dumping it again."
const NO_SPACE := "Could not save the game files. Is there enough free space?"
const UNREADABLE := "Could not read this file."
const MAX_SIZE := 256 << 20  # o pacote tem 13 MB
const PROOF := "Screens/MainMenu.nscr"  # existe no Data1.zip do N+
const ACHIEVEMENT := "Achievement_%02d.png"

static var folder := GameData.FOLDER  # os testes usam outra


## Devolve o erro para mostrar, ou vazio se deu certo.
static func import_file(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return UNREADABLE
	if file.get_length() > MAX_SIZE:
		return NOT_FOUND
	var bytes := file.get_buffer(file.get_length())
	file.close()
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return NO_SPACE
	if bytes.slice(0, 2).get_string_from_ascii() == "PK":
		bytes = _package_in_zip(bytes)
	var package := XblaPackage.new()
	if not package.open(bytes):
		return DAMAGED if XblaPackage.is_package(bytes) else NOT_FOUND
	return _extract(package)


static func _extract(package: XblaPackage) -> String:
	for zip_name: String in GameData.ZIPS:
		if not package.files.has(zip_name):
			return NOT_FOUND
	var parts := PackedStringArray()
	for zip_name: String in GameData.ZIPS:
		var bytes := package.read(zip_name)
		if bytes.is_empty():
			return DAMAGED
		if not _write(zip_name, bytes):
			return NO_SPACE
		parts.append(zip_name)
	var zip := ZIPReader.new()
	var valid := false
	if zip.open(_part(GameData.ZIPS[-1])) == OK:
		valid = zip.file_exists(PROOF)
		zip.close()
	if not valid:
		for zip_name in parts:
			DirAccess.remove_absolute(_part(zip_name))
		return NOT_FOUND
	if _pack_achievements(package):
		parts.insert(0, GameData.EXTRA)
	for zip_name in parts:  # so valem depois de inteiros
		if DirAccess.rename_absolute(_part(zip_name), folder.path_join(zip_name)) != OK:
			return NO_SPACE
	return ""


## Os desenhos das conquistas ficam soltos no pacote.
static func _pack_achievements(package: XblaPackage) -> bool:
	var zip := ZIPPacker.new()
	if zip.open(_part(GameData.EXTRA)) != OK:
		return false
	for number in range(1, 13):
		var art := package.read(ACHIEVEMENT % number)
		if not art.is_empty():
			zip.start_file(Achievements.ART % number)
			zip.write_file(art)
			zip.close_file()
	return zip.close() == OK


## O maior arquivo do zip que for um pacote.
static func _package_in_zip(bytes: PackedByteArray) -> PackedByteArray:
	var found := PackedByteArray()
	if _write("import", bytes):
		var zip := ZIPReader.new()
		if zip.open(_part("import")) == OK:
			for path in zip.get_files():
				var inner := PackedByteArray() if path.ends_with("/") else zip.read_file(path)
				if XblaPackage.is_package(inner) and inner.size() > found.size():
					found = inner
			zip.close()
	DirAccess.remove_absolute(_part("import"))
	return found


static func _write(file_name: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(_part(file_name), FileAccess.WRITE)
	if file == null:
		return false
	var ok := file.store_buffer(bytes)
	file.close()
	return ok


static func _part(file_name: String) -> String:
	return folder.path_join(file_name + ".part")
