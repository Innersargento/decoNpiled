class_name EditorMenuScreen
extends ScreenController
## Menu do editor de fases (0x82146640). Sem fase aberta, so da para criar, abrir ou sair.

const NEEDS_LEVEL := ["ButtonResumeEditing", "ButtonLevelSettings", "ButtonSaveLevel"]


func cancel() -> void:
	if app.editing.editor.level != null:
		super()
	else:
		app.editing.ask_exit()


func key(pressed: String) -> void:
	if pressed == "START" and app.editing.editor.level != null:
		cancel()


func _setup() -> void:
	screen.hidden_elements["LabelImportFromN"] = true  # episodios do N original, pela rede
	if app.editing.editor.level == null:
		for button: String in NEEDS_LEVEL:
			screen.disabled[button] = true
		screen.set_focus("ButtonNewLevel")


func _on_activated(button: String) -> void:
	_play(SOUND_CLICK)
	match button:
		"ButtonResumeEditing":
			cancel()
		"ButtonLevelSettings":
			(app.open("LevelEditorMenuLevelSettings") as LevelSettingsScreen).change()
		"ButtonNewLevel":
			app.editing.ask_new()
		"ButtonLoadLevel":
			app.editing.ask_load()
		"ButtonSaveLevel":
			app.editing.ask_save()
		"ButtonExitToMainMenu":
			app.editing.ask_exit()
