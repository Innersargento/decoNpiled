class_name Campaign
extends RefCounted
## Episodios da campanha e progresso. Regra de liberacao de 0x82119B40: abre o primeiro de
## cada coluna de 5; os demais, ao terminar o anterior. Tutorial e desafio ficam sempre abertos.

const LEVELS := 5
const PER_COLUMN := 5  # Chapters/ChapterInfo.txt
const EPISODE_TIME := 90.0
const GOLD_TIME := 2.0
const SAVE_PATH := "user://progress.cfg"
## Pasta, primeiro numero, quantidade e titulo (id do texto).
const GROUPS := {
	"tutorial": ["Tutorial/SPChapter%d", 0, 5, 1112],
	"episodes": ["Chapters/SPChapter%d", 100, 50, 1110],
	"expert": ["Unlockable/SPChapter%d", 200, 10, 1113],
	"user": ["", 0, 0, 1111],  # os do editor: ver UserLevels
}
const USER := "user"


class Episode:
	var group: String
	var index: int
	var path: String
	var name: String
	var time := EPISODE_TIME

	func is_user() -> bool:
		return group == USER


var _data: GameData
var _save_path: String
var _best := ConfigFile.new()
var _groups: Dictionary = {}


func _init(data: GameData, save_path := SAVE_PATH) -> void:
	_data = data
	_save_path = save_path
	_best.load(save_path)  # sem arquivo, nada foi terminado ainda


func episodes(group: String) -> Array[Episode]:
	if group == USER:
		return _user_episodes()
	if _groups.has(group):
		return _groups[group]
	var out: Array[Episode] = []
	var info: Array = GROUPS[group]
	for i: int in info[2]:
		var episode := Episode.new()
		episode.group = group
		episode.index = i
		episode.path = info[0] % (info[1] + i)
		_read_chapter(episode)
		out.append(episode)
	_groups[group] = out
	return out


func load_level(episode: Episode, index: int) -> LevelData:
	if episode.is_user():
		return UserLevels.load_level(episode.path, index)
	return LevelData.parse(_data.read("%s/Level%d.nlev" % [episode.path, index]))


## A fase que vem depois de `after`, ou -1. So os episodios do jogador tem posicoes vazias.
func next_level(episode: Episode, after := -1) -> int:
	for index in range(after + 1, LEVELS):
		if not episode.is_user() or UserLevels.has_level(episode.path, index):
			return index
	return -1


func is_unlocked(episode: Episode) -> bool:
	return episode.group != "episodes" or episode.index % PER_COLUMN == 0 \
			or best_time(episodes(episode.group)[episode.index - 1]) >= 0.0


## O seguinte do mesmo grupo, ou null se este e o ultimo ou se o seguinte esta fechado (0x82119C40).
func next_episode(episode: Episode) -> Episode:
	var group := episodes(episode.group)
	if episode.index + 1 >= group.size() or not is_unlocked(group[episode.index + 1]):
		return null
	return group[episode.index + 1]


## Tempo que sobrou na melhor partida, ou -1 se o episodio ainda nao foi terminado.
func best_time(episode: Episode) -> float:
	return _best.get_value(episode.group, _key(episode), -1.0)


## Quantos episodios do grupo ja foram terminados (0x821041E0).
func completed(group: String) -> int:
	return episodes(group).filter(func(e: Episode) -> bool: return best_time(e) >= 0.0).size()


## Ouros nas fases do episodio (0x82119DE8).
func gold_in(episode: Episode) -> int:
	var total := 0
	for index in LEVELS:
		var level := load_level(episode, index)
		if level != null:
			total += level.objects.filter(func(o: LevelData.LevelObject) -> bool:
				return o.type == LevelData.ObjectType.GOLD).size()
	return total


## A melhor partida deixa de valer: o episodio mudou ou foi apagado.
func forget(episode: Episode) -> void:
	if _best.has_section_key(episode.group, _key(episode)):
		_best.erase_section_key(episode.group, _key(episode))
		_save()


func complete(episode: Episode, time_left: float) -> void:
	if time_left <= best_time(episode):
		return
	_best.set_value(episode.group, _key(episode), time_left)
	_save()


## Os do jogador podem ser apagados, entao o numero na lista nao serve.
func _key(episode: Episode) -> String:
	return episode.path.get_file() if episode.is_user() else str(episode.index)


func _user_episodes() -> Array[Episode]:
	var out: Array[Episode] = []
	for folder in UserLevels.list():
		var episode := Episode.new()
		episode.group = USER
		episode.index = out.size()
		episode.path = UserLevels.path_of(folder)
		episode.name = UserLevels.read_name(episode.path)
		out.append(episode)
	return out


func _save() -> void:
	var err := _best.save(_save_path)
	if err != OK:
		push_error("Progresso nao salvo: %s" % error_string(err))


## .nchapter: versao 2, id, modo, tempo, id do nome, nome.
func _read_chapter(episode: Episode) -> void:
	var path := episode.path + "/chapter.nchapter"
	if not _data.has(path):
		return
	var s := StreamPeerBuffer.new()
	s.data_array = _data.read(path)
	s.big_endian = true
	s.seek(12)
	episode.time = s.get_float()
	s.get_32()
	episode.name = (s.get_data(s.get_u8())[1] as PackedByteArray).get_string_from_utf8()
