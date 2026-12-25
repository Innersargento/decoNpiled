class_name DialogScreen
extends ScreenController
## Pergunta de sim ou nao (GenericDialog), sem titulo como no original. Abrir por App.ask.

var _action: Callable


## `body`: id do texto original ou texto pronto.
func ask(body: Variant, action: Callable) -> void:
	screen.texts["RenderablePanelDialog"] = ""
	screen.texts["BodyTxt"] = body if body is String else _text(body)
	screen.hidden_elements = {"OkBtn": true, "WaitingIcon": true}
	screen.set_focus("NoBtn")
	_action = action
	_play(SOUND_POPUP)


## So um aviso, com OK.
func tell(title: String, body_id: int) -> void:
	screen.texts["RenderablePanelDialog"] = title
	screen.texts["BodyTxt"] = _text(body_id)
	screen.hidden_elements = {"YesBtn": true, "NoBtn": true, "WaitingIcon": true}
	screen.set_focus("OkBtn")
	_play(SOUND_POPUP)


func hint() -> Dictionary:
	return super() if _action.is_valid() else {3: ["A", 13]}


func cancel() -> void:
	close()


func _on_activated(button: String) -> void:
	close()
	if button == "YesBtn":
		_action.call()
