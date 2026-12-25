class_name LevelSettingsScreen
extends ScreenController
## Nome e tamanho da fase, nova ou aberta (0x82147948 e 0x821485A8). O tipo fica fixo: os
## outros sao de multiplayer.

const DEFAULT_NAME := "New Level"

var _is_new := false


func create() -> void:
	_is_new = true
	screen.texts["RenderablePanel1"] = _text(2001)
	_fill(DEFAULT_NAME, LevelEditor.DEFAULT_SIZE)


func change() -> void:
	var level := app.editing.editor.level
	_fill(app.ctx.loc.text(level.name_id) if level.name_id >= 0 else level.name, Vector2i(level.width, level.height))


func _setup() -> void:
	screen.options["SelectionBoxType"] = PackedStringArray([_text(1120)])
	screen.disabled["SelectionBoxType"] = true
	screen.ranges = {"SliderWidth": LevelEditor.WIDTHS, "SliderHeight": LevelEditor.HEIGHTS}
	screen.set_focus("ButtonOk")


func _fill(level_name: String, size: Vector2i) -> void:
	screen.values["TextBoxName"] = level_name
	screen.values["SliderWidth"] = size.x
	screen.values["SliderHeight"] = size.y


func _on_activated(element: String) -> void:
	_play(SOUND_CLICK)
	if element == "TextBoxName":
		var old: String = screen.values["TextBoxName"]
		app.ask_text(_text(2036), 2037, "" if old == DEFAULT_NAME else old, func(text: String) -> bool:
			screen.values["TextBoxName"] = text
			return true)
	elif element == "ButtonOk":
		_confirm()


func _confirm() -> void:
	var size := Vector2i(screen.values["SliderWidth"], screen.values["SliderHeight"])
	var level_name: String = screen.values["TextBoxName"]
	if _is_new:
		var level := LevelData.empty(size.x, size.y)
		level.name = level_name
		level.name_id = -1
		app.editing.place = ["", 0]
		app.editing.open_level(level, true)
		return
	var editor := app.editing.editor
	var apply := func() -> void:
		editor.change_settings(level_name, size)
		app.close_all_screens()
	if size.x < editor.level.width or size.y < editor.level.height:
		app.ask(2052, apply)
	else:
		apply.call()
