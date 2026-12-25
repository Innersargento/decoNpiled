class_name HintPopupScreen
extends ScreenController
## Dica do tutorial, aberta pelo interruptor de dica: um texto e uma partida que o mostra.

const REPLAY := "Replays/hint_replay%s.dat"
## Cada dica: partida e texto (0x8207D428).
const HINTS := [
	["0-0", 10500], ["0-1", 10501], ["0-2", 10522], ["0-3", 10502], ["1-0", 10705], ["1-1", 10706],
	["2-0", 10510], ["2-1", 10511], ["2-2", 10512], ["3-0", 10701], ["3-1", 10703], ["4-0", 10520],
	["4-1", 10521], ["4-2", 10702], ["4-3", 10704],
]
## Onde pode ficar o canto da janela (0x821746E8).
const SAFE_LOW := Vector2(102.4, 57.6)
const SAFE_HIGH := Vector2(1177.6, 662.4)

var _replay: ReplayBox


## `at`: o interruptor, na tela; o canto de baixo da janela encosta nele.
func show_hint(id: int, at: Vector2) -> void:
	var hint_data: Array = HINTS[mini(id, HINTS.size() - 1)]
	screen.texts["HintTxt"] = _text(hint_data[1])
	var panel := screen.element("Panel")
	panel.rect.position = (at - panel.rect.size).clamp(SAFE_LOW, SAFE_HIGH)
	_replay = ReplayBox.new(app, screen, "HintReplay", "LStickMiddle")
	_replay.view.repeat = true
	_replay.play(REPLAY % hint_data[0])


func process(delta: float) -> void:
	_replay.process(delta)


func accept() -> void:
	close()


func cancel() -> void:
	close()


func close() -> void:
	_replay.view.stop()
	super()


func click(_pos: Vector2) -> bool:
	app.accept(self)
	return true
