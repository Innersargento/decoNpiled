class_name TestGame
extends Game
## Teste da fase aberta no editor (LevelEditorTestLevelOverlay, 0x82147EF8): comeca na hora,
## repete quantas vezes quiser e volta para o editor.

var _tested: LevelData
var _spot: Array  # centro e aproximacao da camera do editor


func _init(context: UIContext, level: LevelData, camera_spot: Array) -> void:
	_tested = level
	_spot = camera_spot
	var alone := Campaign.Episode.new()
	alone.name = level.name
	super(context, null, alone)


func confirm() -> bool:
	if phase == Phase.DEAD and _ended_for > RETRY_DELAY or phase == Phase.WON:
		restart_level()
		return true
	return false


func hint() -> Dictionary:
	return {}


func camera_spot() -> Array:
	return [_view.camera.center, _view.camera.zoom]


func _overlay_name() -> String:
	return "LevelEditorTestLevelOverlay"


func _is_last_level() -> bool:
	return true


func _on_last_level_won() -> void:
	pass


func _read_level() -> LevelData:
	return _tested.copy()


func _load_level() -> void:
	super()
	phase = Phase.PLAYING
	_jump_released = false
	_ended_for = 0.0
	_view.camera.center = _spot[0]
	_view.camera.zoom = _spot[1]
	_view.fit()
	_spot = camera_spot()


func _update_labels() -> void:
	pass


func _update_overlay() -> void:
	_overlay.hidden_elements = {} if phase == Phase.DEAD or phase == Phase.WON else {"LabelContinueRetry": true}
	_overlay.texts["TimeTxt"] = "%.2f" % time_left
	_overlay.values["TimeBar"] = clampf(time_left / (episode.time * 2.0), 0.0, 1.0)
