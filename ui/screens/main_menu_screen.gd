class_name MainMenuScreen
extends ScreenController

const EXIT_QUESTION := "Do you really want to exit the game?"
## Placares e compras so existiam na Xbox Live.
const REMOVED: Array[String] = ["LeaderboardBtn", "ContentBtn"]
const SIDEBAR := "Textures/UserInterface/rightFiller6.png"  # a do menu do editor, tambem de 6 botoes
const SIDEBAR_SIZE := Vector2(335, 545)


func cancel() -> void:
	app.ask(EXIT_QUESTION, app.quit)


func _setup() -> void:
	screen.remove_buttons(REMOVED)
	screen.disabled["MPBtn"] = true  # multiplayer local: fora da versao inicial
	screen.texts["QuitBtn"] = _text(1151)
	screen.textures["RightSidebar"] = SIDEBAR
	screen.element("RightSidebar").rect.size = SIDEBAR_SIZE


func hint() -> Dictionary:
	var entry := super().duplicate()
	if screen.focus_name() == "QuitBtn":
		entry.erase(0)
	return entry


func _on_activated(button: String) -> void:
	_play(SOUND_CLICK)
	match button:
		"SPBtn":
			_play(SOUND_FORWARD)
			app.open("SelectCategoryScreen")
		"UserContentBtn":
			_play(SOUND_FORWARD)
			app.open_editor()
		"AchievementsBtn":
			_play(SOUND_FORWARD)
			app.open_achievements()
		"HelpBtn":
			_play(SOUND_FORWARD)
			app.open("HelpAndOptions")
		"QuitBtn":
			cancel()
