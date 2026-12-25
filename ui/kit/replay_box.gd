class_name ReplayBox
extends RefCounted
## Liga uma caixa de replay de uma tela aos dois botoes desenhados junto dela, que imitam o
## controle de quem gravou (0x82169228, 0x82174A38).

var view: ReplayView

var _screen: UIScreen
var _data: GameData
var _jump := "AButton"
var _move := "LStick"
var _neutral: String  # desenho do analogico solto durante a gravacao


func _init(app: App, screen: UIScreen, element_name: String, neutral: String) -> void:
	_screen = screen
	_data = app.ctx.data
	_neutral = neutral
	view = ReplayView.new(_data, GameSounds.new(app.sounds))
	view.size = screen.element(element_name).rect.size
	screen.insert(element_name, view)


func play(path: String) -> void:
	view.play(Replay.parse(_data.read(path)))
	view.refresh()
	_jump = "AButton"
	_move = "LStick"
	_show_keys()


func process(delta: float) -> void:
	if view.player == null:
		return
	view.advance(delta)
	view.refresh()
	if view.player.step > view.player.start():
		var axis := view.player.axis
		_jump = "AButtonPressed" if view.player.jump else "AButton"
		_move = "LStickLeft" if axis < 0.0 else "LStickRight" if axis > 0.0 else _neutral
	_show_keys()


func _show_keys() -> void:
	_screen.textures["JumpArt"] = KeyArt.path(_jump, true)
	_screen.textures["MoveArt"] = KeyArt.path(_move, true)
