class_name LevelHistory
extends RefCounted
## Mudancas numa fase, com desfazer e refazer (0x821CD5C0 a 0x821CD930).

const LIMIT := 100


## O que um comando mudou. Montar com os metodos e entregar a LevelHistory.apply().
class Change:
	var tiles: Dictionary = {}  # indice -> [antes, depois]
	var removed: Array[LevelData.LevelObject] = []
	var added: Array[LevelData.LevelObject] = []
	var _level: LevelData

	func _init(level: LevelData) -> void:
		_level = level

	func set_tile(x: int, y: int, tile: int) -> void:
		if x < 1 or y < 1 or x >= _level.width - 1 or y >= _level.height - 1:
			return
		var index := y * _level.width + x
		if _level.tiles[index] != tile:
			tiles[index] = [_level.tiles[index], tile]
		else:
			tiles.erase(index)

	func is_empty() -> bool:
		return tiles.is_empty() and removed.is_empty() and added.is_empty()

	func run(level: LevelData) -> void:
		for index: int in tiles:
			level.tiles[index] = tiles[index][1]
		_swap(level, removed, added)

	func revert(level: LevelData) -> void:
		for index: int in tiles:
			level.tiles[index] = tiles[index][0]
		_swap(level, added, removed)

	static func _swap(level: LevelData, out: Array[LevelData.LevelObject], into: Array[LevelData.LevelObject]) -> void:
		for object in out:
			level.objects.erase(object)
		level.objects.append_array(into)


var _changes: Array[Change] = []
var _done := 0  # quantas mudancas estao valendo


func clear() -> void:
	_changes.clear()
	_done = 0


## Devolve false se nao havia nada a mudar.
func apply(level: LevelData, change: Change) -> bool:
	if change.is_empty():
		return false
	change.run(level)
	_changes.resize(_done)
	_changes.append(change)
	if _changes.size() > LIMIT:
		_changes.pop_front()
	_done = _changes.size()
	return true


func can_undo() -> bool:
	return _done > 0


func can_redo() -> bool:
	return _done < _changes.size()


func undo(level: LevelData) -> void:
	if can_undo():
		_done -= 1
		_changes[_done].revert(level)


func redo(level: LevelData) -> void:
	if can_redo():
		_changes[_done].run(level)
		_done += 1
