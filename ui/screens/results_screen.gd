class_name ResultsScreen
extends ScreenController
## Resultado do episodio, terminado ou abandonado (CampaignGameResults, 0x8215BBE8).

var _on_continue: Callable


func show_results(episode: Campaign.Episode, completed: bool, time_left: float, on_continue: Callable) -> void:
	_on_continue = on_continue
	screen.texts["TitleTxt"] = _text(1404 if completed else 1405)
	screen.texts["ChapterNameTxt"] = episode.name
	screen.texts["TimeTxt"] = _text(1406) % time_left if completed else _text(1408)
	screen.texts["Label1"] = "Player"  # era "Gamertag"
	var best := app.campaign.best_time(episode)
	screen.list = ResultsList.new(app.ctx, PLAYER_NAME, _text(14) % best if best > 0.0 else _text(26))


func hint() -> Dictionary:
	return {3: ["A", 23]}


func cancel() -> void:
	pass  # so sai pelo botao


func _on_activated(_button: String) -> void:
	_play(SOUND_CLICK)
	close()
	_on_continue.call()


## No original e o gamertag; sem Xbox Live nao ha nome de jogador.
const PLAYER_NAME := "NINJA"
