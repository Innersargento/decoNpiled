class_name UserLevels
extends RefCounted
## Episodios feitos no editor. Cada um e uma pasta em user://levels com o nome e ate cinco
## fases no formato original (.nlev).

const NAME_FILE := "episode.cfg"
const LEVEL_FILE := "level%d.nlev"

static var root := "user://levels"  # os testes usam outra


## Pastas em ordem de criacao.
static func list() -> PackedStringArray:
	var out := PackedStringArray()
	if DirAccess.dir_exists_absolute(root):
		for folder in DirAccess.get_directories_at(root):
			if FileAccess.file_exists(root.path_join(folder).path_join(NAME_FILE)):
				out.append(folder)
	out.sort()
	return out


static func path_of(folder: String) -> String:
	return root.path_join(folder)


static func read_name(path: String) -> String:
	var file := ConfigFile.new()
	file.load(path.path_join(NAME_FILE))
	return file.get_value("episode", "name", "")


static func is_name_used(name: String, except_path := "") -> bool:
	for folder in list():
		var path := path_of(folder)
		if path != except_path and read_name(path).to_lower() == name.to_lower():
			return true
	return false


## Devolve o caminho do episodio novo, ou vazio se nao deu para gravar.
static func create(name: String) -> String:
	var number := 1
	for folder in list():
		number = maxi(number, folder.to_int() + 1)
	var path := path_of("%04d" % number)
	if DirAccess.make_dir_recursive_absolute(path) != OK or rename(path, name) != OK:
		return ""
	return path


static func rename(path: String, name: String) -> Error:
	var file := ConfigFile.new()
	file.set_value("episode", "name", name)
	return file.save(path.path_join(NAME_FILE))


static func remove(path: String) -> Error:
	for file in DirAccess.get_files_at(path):
		var err := DirAccess.remove_absolute(path.path_join(file))
		if err != OK:
			return err
	return DirAccess.remove_absolute(path)


static func has_level(path: String, index: int) -> bool:
	return FileAccess.file_exists(path.path_join(LEVEL_FILE % index))


## null se nao houver fase nesta posicao.
static func load_level(path: String, index: int) -> LevelData:
	if not has_level(path, index):
		return null
	return LevelData.parse(FileAccess.get_file_as_bytes(path.path_join(LEVEL_FILE % index)))


static func save_level(path: String, index: int, level: LevelData) -> Error:
	var file := FileAccess.open(path.path_join(LEVEL_FILE % index), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(level.write())
	file.close()
	return file.get_error()
