class_name TextEntryScreen
extends ScreenController
## Escrever um nome. No original quem fazia isso era o teclado do proprio console; aqui e uma
## caixa de texto no dialogo comum, com teclado, teclado do celular ou direcional do controle.

const MAX_LENGTH := 24
const BOX := "TextBox"
const LETTERS := " ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789!?.,-+'&()"
const TOUCH_TOP := 20.0  # o teclado do celular cobre a metade de baixo

var _done: Callable


## `done` recebe o texto e devolve false se ele nao serve.
func ask(title: String, body_id: int, text: String, done: Callable) -> void:
	screen.texts["RenderablePanelDialog"] = title
	screen.texts["BodyTxt"] = _text(body_id)
	screen.values[BOX] = text.left(MAX_LENGTH)
	_done = done
	_play(SOUND_POPUP)
	if KeyArt.device == KeyArt.Device.TOUCH:
		screen.element("Panel").rect.position.y = TOUCH_TOP
		_show_keyboard()


func hint() -> Dictionary:
	if KeyArt.device == KeyArt.Device.PAD:
		return {5: ["LSLeft", "Add or erase"], 6: ["LSUp", "Change letter"], 3: ["A", 13], 4: ["B", 22]}
	return {3: ["A", 13], 4: ["B", 22]}


func typed(event: InputEventKey) -> bool:
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			if not event.echo:
				app.accept(self)
		KEY_ESCAPE, KEY_BACK:
			app.cancel(self)
		KEY_BACKSPACE:
			_erase()
		_:
			if event.unicode >= 32:
				_add(char(event.unicode))
	return true


## So com o controle: para cima e para baixo trocam a ultima letra.
func navigate(nav: UIScreen.Nav, _held: bool) -> void:
	if KeyArt.device != KeyArt.Device.PAD:
		return
	var text: String = screen.values[BOX]
	match nav:
		UIScreen.Nav.LEFT:
			_erase()
		UIScreen.Nav.RIGHT:
			_add("A" if text.is_empty() or text.ends_with(" ") else "a")
		_:
			if text.is_empty():
				_add("A")
				return
			var step := 1 if nav == UIScreen.Nav.DOWN else -1
			var index := posmod(maxi(LETTERS.find(text.right(1)), 0) + step, LETTERS.length())
			screen.values[BOX] = text.left(-1) + LETTERS[index]
			_play(SOUND_MOVE)


func accept() -> void:
	var text: String = (screen.values[BOX] as String).strip_edges()
	if text.is_empty():
		return
	_play(SOUND_CLICK)
	if _done.call(text):
		close()


func click(pos: Vector2) -> bool:
	if screen.is_over(BOX, pos):
		_show_keyboard()
		return true
	return false


func hover(_pos: Vector2) -> void:
	pass


func close() -> void:
	KeyArt.typing = false
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()
	super()


func _setup() -> void:
	KeyArt.typing = true
	screen.hidden_elements = {"YesBtn": true, "NoBtn": true, "WaitingIcon": true}
	screen.element("BodyTxt").rect.size.y = 70.0
	var box := ScreenData.Element.new()
	box.type = ScreenData.Type.TEXT_BOX
	box.id = 1000
	box.name = BOX
	box.rect = Rect2(140, 145, 500, 45)
	screen.add_element("Panel", box)
	screen.set_focus(BOX)
	screen.typing = BOX


func _on_activated(_button: String) -> void:
	accept()


func _add(letter: String) -> void:
	if screen.values[BOX].length() < MAX_LENGTH and app.ctx.loc.large_font.has_letter(letter):
		screen.values[BOX] += letter
		_play(SOUND_MOVE)


func _erase() -> void:
	screen.values[BOX] = (screen.values[BOX] as String).left(-1)


func _show_keyboard() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_show(screen.values[BOX], Rect2(), DisplayServer.KEYBOARD_TYPE_DEFAULT, MAX_LENGTH)
