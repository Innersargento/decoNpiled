class_name GameData
extends RefCounted
## Acesso aos arquivos originais do jogo, lidos direto dos zips que GameImporter tira da copia XBLA.
## A pasta vem de RECONPILED_ASSETS, de FOLDER ou de assets/ no projeto.

const ZIPS := ["Data0.zip", "Data1.zip"]
const EXTRA := "Achievements.zip"  # desenhos das conquistas; pode faltar
const FOLDER := "user://assets"

var _zips: Array[ZIPReader] = []
var _index: Dictionary = {}  # caminho em minusculas -> [ZIPReader, caminho real]


func open() -> Error:
	var dir := _find_dir()
	if dir.is_empty():
		return ERR_FILE_NOT_FOUND
	for zip_name: String in ZIPS + [EXTRA]:
		if zip_name == EXTRA and not FileAccess.file_exists(dir.path_join(EXTRA)):
			continue
		var zip := ZIPReader.new()
		var err := zip.open(dir.path_join(zip_name))
		if err != OK:
			return err
		_zips.append(zip)
		for path in zip.get_files():
			_index[path.to_lower()] = [zip, path]
	return OK


func has(path: String) -> bool:
	return _index.has(_key(path))


func read(path: String) -> PackedByteArray:
	var entry: Array = _index.get(_key(path), [])
	if entry.is_empty():
		push_error("Arquivo nao encontrado nos dados do jogo: %s" % path)
		return PackedByteArray()
	return entry[0].read_file(entry[1])


func list(suffix: String) -> PackedStringArray:
	var out := PackedStringArray()
	for key: String in _index:
		if key.ends_with(suffix):
			out.append(_index[key][1])
	out.sort()
	return out


func load_texture(path: String) -> ImageTexture:
	var bytes := read(path)
	if bytes.is_empty():
		return null
	var image := Image.new()
	var err := image.load_dds_from_buffer(bytes) if path.to_lower().ends_with(".dds") \
			else image.load_png_from_buffer(bytes)
	if err != OK:
		push_error("Textura invalida: %s (%s)" % [path, error_string(err)])
		return null
	if image.is_compressed():
		image.decompress()  # DXT nao existe na maioria dos aparelhos Android
	if not image.has_mipmaps():
		image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _key(path: String) -> String:
	return path.trim_prefix("DATA:").replace("\\", "/").to_lower()


static func _find_dir() -> String:
	var candidates := [
		OS.get_environment("RECONPILED_ASSETS"),
		FOLDER,
		ProjectSettings.globalize_path("res://").path_join("assets"),
	]
	for dir: String in candidates:
		if not dir.is_empty() and FileAccess.file_exists(dir.path_join("Data1.zip")):
			return dir
	return ""
