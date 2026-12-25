class_name PauseScreen
extends ScreenController


const REMOVED: Array[String] = ["LeaderboardBtn"]  # so existiam na Xbox Live


func _setup() -> void:
	var shrink := screen.remove_buttons(REMOVED)
	screen.element("RenderablePanel1").rect.size.y -= shrink
	screen.element("Panel").rect.position.y += shrink * 0.5
	_play(SOUND_FORWARD)


func _on_activated(button: String) -> void:
	match button:
		"ResumeBtn":
			cancel()
		"HelpBtn":
			_play(SOUND_FORWARD)
			app.open("HelpAndOptions")
		"AchievementsBtn":
			_play(SOUND_FORWARD)
			app.open_achievements()
		"QuitBtn":
			_play(SOUND_FORWARD)
			app.ask(1515, app.show_results.bind(false))
