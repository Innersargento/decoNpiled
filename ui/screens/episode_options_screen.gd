class_name EpisodeOptionsScreen
extends ScreenController
## Trocar o nome ou apagar um episodio do jogador (SelectChapterOptions).

var _episode: Campaign.Episode
var _changed: Callable


func edit(episode: Campaign.Episode, changed: Callable) -> void:
	_episode = episode
	_changed = changed


func _on_activated(button: String) -> void:
	_play(SOUND_CLICK)
	if button == "ButtonRenameChapter":
		app.ask_text(_text(1133), 1136, _episode.name, _rename)
	else:
		app.ask(1134, _delete)


func _rename(title: String) -> bool:
	if UserLevels.is_name_used(title, _episode.path):
		app.tell("", 1115)
		return false
	_finish()
	if UserLevels.rename(_episode.path, title) != OK:
		app.tell("", 1139)
	_changed.call()
	return true


func _delete() -> void:
	_finish()
	if UserLevels.remove(_episode.path) == OK:
		app.campaign.forget(_episode)
	else:
		app.tell("", 1135)
	_changed.call()


func _finish() -> void:
	close()
