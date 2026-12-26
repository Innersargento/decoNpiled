class_name SettingsScreen
extends ScreenController

const ONLINE_HEIGHT := 100.0
const PERFORMANCE := "PerformanceBtn"
const PERFORMANCE_ID := 1001
const RENDERER_ID := 1002
const ROW := 50.0


func hint() -> Dictionary:
	match screen.focus_name():
		PERFORMANCE:
			return _hint_like("OkBtn", "Choose which performance numbers\nto show over the game.")
		Settings.RENDERER:
			return _hint_like("SelectionBoxGore", "Choose how the game is drawn.\nChanging it needs a restart.")
	return super()


## Ajuda de um elemento que o original nao tem, com os botoes de outro parecido.
func _hint_like(other: String, text: String) -> Dictionary:
	var entry := app.ctx.help.lookup(screen.layout.name, other).duplicate()
	entry[0] = ["", text]
	return entry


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
	_add_performance_button()
	if Renderer.can_choose():
		_add_renderer_box()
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


## O original nao tem este botao; ele fica acima dos outros dois.
func _add_performance_button() -> void:
	var reset := screen.element("ButtonResetToDefaults")
	var button := ScreenData.Element.new()
	button.type = ScreenData.Type.BUTTON
	button.id = PERFORMANCE_ID
	button.name = PERFORMANCE
	button.rect = reset.rect
	button.style = reset.style
	button.icon = 3
	button.number = 1
	button.nav[UIScreen.Nav.UP] = screen.element("SelectionBoxGore").id
	button.nav[UIScreen.Nav.DOWN] = reset.id
	screen.add_element("Panel", button)
	screen.texts[PERFORMANCE] = "PERFORMANCE"
	screen.element("SelectionBoxGore").nav[UIScreen.Nav.DOWN] = button.id
	reset.nav[UIScreen.Nav.UP] = button.id
	for other: String in ["ButtonResetToDefaults", "OkBtn"]:
		screen.element(other).rect.position.y += ROW
		screen.element(other).number += 1
	screen.element("RenderablePanel1").rect.size.y += ROW
	screen.element("Panel").rect.position.y -= ROW * 0.5


## Outra linha que o original nao tem, entre o sangue e o botao de desempenho.
func _add_renderer_box() -> void:
	var gore := screen.element("SelectionBoxGore")
	var below := screen.element(PERFORMANCE)
	var label := ScreenData.Element.new()
	label.type = ScreenData.Type.STATIC_TEXT
	label.name = "LabelRenderer"
	label.rect = screen.element("LabelBlood").rect
	label.rect.position.y += ROW
	label.align = screen.element("LabelBlood").align
	label.color = UIScreen.LIGHT
	screen.add_element("Panel", label)
	screen.texts[label.name] = "RENDERER"
	var box := ScreenData.Element.new()
	box.type = ScreenData.Type.SELECTION_BOX
	box.id = RENDERER_ID
	box.name = Settings.RENDERER
	box.rect = Rect2(gore.rect.position + Vector2(0, ROW), screen.element("NinjaSelect").rect.size)
	box.nav[UIScreen.Nav.UP] = gore.id
	box.nav[UIScreen.Nav.DOWN] = below.id
	screen.add_element("Panel", box)
	screen.options[box.name] = PackedStringArray(["OpenGL", "Vulkan"])
	gore.nav[UIScreen.Nav.DOWN] = box.id
	below.nav[UIScreen.Nav.UP] = box.id
	for other: String in ["BarArt", PERFORMANCE, "ButtonResetToDefaults", "OkBtn"]:
		screen.element(other).rect.position.y += ROW
	screen.element("RenderablePanel1").rect.size.y += ROW
	screen.element("Panel").rect.position.y -= ROW * 0.5


func _on_activated(button: String) -> void:
	match button:
		PERFORMANCE:
			_play(SOUND_FORWARD)
			(app.open(PerformanceScreen.LAYOUT, PerformanceScreen.new()) as PerformanceScreen).on_saved(
					func(chosen: Dictionary) -> void: screen.values.merge(chosen, true))
		"OkBtn":
			var chosen: int = screen.values[Settings.RENDERER]
			var changed: bool = chosen != app.settings.values[Settings.RENDERER]
			app.settings.save(screen.values)
			close()
			if changed and chosen != Renderer.running():
				app.ask_restart()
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
