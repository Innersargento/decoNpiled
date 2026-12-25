class_name Achievements
extends RefCounted
## As conquistas do original e quando cada uma sai (0x82129800 e 0x8210DB98). Os nomes, os pontos e
## os desenhos vem do executavel do Xbox 360. As duas de partidas online (7 e 8) ficaram de fora;
## as de cooperativo (5 e 6) aparecem, mas ainda nao ha como consegui-las.

signal unlocked(entry: Entry)

const DISCIPLE := 9
const PERFECTIONIST := 10
const TREASURE_HUNTER := 11
const PRACTICE := 12
const EPISODE_GOALS := {1: 15, 2: 30, 3: 40, 4: 50}
const DEATHS := 1000
const ART := "Achievements/%02d.png"


class Entry:
	var id: int
	var name: String
	var description: String
	var points: int

	func _init(new_id: int, new_name: String, text: String, new_points: int) -> void:
		id = new_id
		name = new_name
		description = text
		points = new_points


static var path := "user://achievements.cfg"  # os testes usam outro

var entries: Array[Entry] = [
	Entry.new(1, "Complete 15 Episodes", "Complete 15 Single Player episodes.", 10),
	Entry.new(2, "Complete 30 Episodes", "Complete 30 Single Player episodes.", 15),
	Entry.new(3, "Complete 40 Episodes", "Complete 40 Single Player episodes.", 20),
	Entry.new(4, "Complete all 50 Episodes", "Complete all 50 Single Player episodes.", 25),
	Entry.new(5, "Complete 5 Co-op Episodes", "Complete 5 co-op episodes.", 15),
	Entry.new(6, "Complete 10 Co-op Episodes", "Complete 10 co-op episodes.", 15),
	Entry.new(9, "Disciple", "Complete one tutorial episode.", 5),
	Entry.new(10, "Perfectionist", "Complete an episode without dying in Single Player mode.", 20),
	Entry.new(11, "Treasure Hunter", "Complete an episode and obtain every gold piece in Single Player mode.", 20),
	Entry.new(12, "Practice Makes Perfect", "Die 1000 times in Single Player mode.", 15),
]
var _save := ConfigFile.new()


func _init() -> void:
	_save.load(path)  # sem arquivo, nenhuma saiu ainda


func has(id: int) -> bool:
	return _save.get_value("unlocked", str(id), false)


func deaths() -> int:
	return _save.get_value("count", "deaths", 0)


func points() -> int:
	return entries.reduce(func(sum: int, e: Entry) -> int: return sum + (e.points if has(e.id) else 0), 0)


## [feito, meta] das que contam alguma coisa; vazio nas outras.
func progress(id: int, campaign: Campaign) -> Array:
	if EPISODE_GOALS.has(id):
		return [mini(campaign.completed("episodes"), EPISODE_GOALS[id]), EPISODE_GOALS[id]]
	return [mini(deaths(), DEATHS), DEATHS] if id == PRACTICE else []


## Desistir da fase ou ficar sem tempo nao conta (causa 7 em 0x8210DB98).
func count_death() -> void:
	_save.set_value("count", "deaths", deaths() + 1)
	if deaths() >= DEATHS:
		_unlock(PRACTICE)
	_store()


## O jogador seguiu adiante depois da ultima fase do episodio.
func finish_episode(campaign: Campaign, episode: Campaign.Episode, retries: int, gold: int) -> void:
	check_progress(campaign)
	if episode.group == "episodes":
		if retries == 0:
			_unlock(PERFECTIONIST)
		if gold > 0 and gold == campaign.gold_in(episode):
			_unlock(TREASURE_HUNTER)


## As que so dependem do progresso salvo; vale tambem para o que foi terminado antes de elas existirem.
func check_progress(campaign: Campaign) -> void:
	var done := campaign.completed("episodes")
	for id: int in EPISODE_GOALS:
		if done >= EPISODE_GOALS[id]:
			_unlock(id)
	if campaign.completed("tutorial") > 0:
		_unlock(DISCIPLE)


func _unlock(id: int) -> void:
	if has(id):
		return
	_save.set_value("unlocked", str(id), true)
	_store()
	for entry in entries:
		if entry.id == id:
			unlocked.emit(entry)


func _store() -> void:
	var err := _save.save(path)
	if err != OK:
		push_error("Conquistas nao salvas: %s" % error_string(err))
