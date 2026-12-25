class_name SettingsScreen
extends ScreenController

const ONLINE_HEIGHT := 100.0


func cancel() -> void:
	if screen.values != app.settings.values:
		app.ask(1320, close)
	else:
		close()


## Vale o que esta salvo: desfaz a previa dos volumes se a pessoa saiu sem salvar.
func close() -> void:
	app.apply_settings()
	super()


func _setup() -> void:
	screen.values = app.settings.values.duplicate()
	_remove_online_part()
	var costumes := PackedStringArray()
	for id in app.costumes.name_ids():
		costumes.append(_text(id))
	screen.options["NinjaSelect"] = costumes
	for box in ["SelectionBoxVibration", "SelectionBoxGore"]:
		screen.options[box] = PackedStringArray([_text(12), _text(11)])
	screen.set_focus("SoundSlider")
	_show_ninja()


## Os mapas de outros jogadores so existiam na Xbox Live. O resto sobe para o lugar deles.
func _remove_online_part() -> void:
	for part in ["BarArt2", "MPSettingsTxt", "UserMapsTxt", "UserMapsSelect"]:
		screen.hidden_elements[part] = true
	for button in ["OkBtn", "ButtonResetToDefaults"]:
		screen.element(button).rect.position.y -= ONLINE_HEIGHT
	screen.element("RenderablePanel1").rect.size.y -= ONLINE_HEIGHT
	screen.element("Panel").rect.position.y += ONLINE_HEIGHT * 0.5


func _on_activated(button: String) -> void:
	match button:
		"OkBtn":
			app.settings.save(screen.values)
			close()
		"ButtonResetToDefaults":
			app.ask(1307, _reset)


func _reset() -> void:
	screen.values = Settings.DEFAULTS.duplicate()
	_preview_volumes()
	_show_ninja()


## Os volumes mudam na hora; o dos sons toca o do ouro como amostra (0x821869F8).
func _on_value_changed(element: String) -> void:
	super(element)
	if element == "SoundSlider" or element == "MusicSlider":
		_preview_volumes()
	if element == "NinjaSelect":
		_show_ninja()
	if element == "SoundSlider":
		_play("Gold")


func _preview_volumes() -> void:
	app.sounds.set_volumes(screen.values["SoundSlider"] * 0.01, screen.values["MusicSlider"] * 0.01)


## O ninja corre ao lado do nome do traje, com as cores dele.
func _show_ninja() -> void:
	if not screen.inserts.has("NinjaArt"):
		var e := screen.element("NinjaArt")
		screen.insert("NinjaArt", CharacterArt.new(app.ctx.character(e.character), e.animation, e.rect.size, e.zoom, true))
	(screen.inserts["NinjaArt"] as CharacterArt).colors = app.costumes.colors(screen.values["NinjaSelect"])
