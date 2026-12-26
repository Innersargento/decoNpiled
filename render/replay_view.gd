class_name ReplayView
extends Control
## Caixa que mostra uma partida gravada (0x8220F7E8).

const ZOOM := 25.0  # pixels por tile
## No maximo dois passos por quadro. Num aparelho lento a gravacao anda devagar; tentar recuperar
## o atraso so aumentaria o atraso, ate travar (1 fps no fundo do menu do R36S).
const MAX_DELTA := 2.0 * Ninja.DT + 0.001

var player: Replay.Player
var follow := true  # o ninja fica no meio; senao, a fase
var repeat := false  # recomeca no fim da gravacao; senao, a fase continua sem comandos

var _view: LevelView
var _sounds: GameSounds
var _replay: Replay
var _ahead := 0.0  # tempo que ainda nao virou passo


func _init(data: GameData, sounds: GameSounds) -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sounds = sounds
	_view = LevelView.new(data)
	_view.screen_center = Vector2.ZERO  # quem centraliza e refresh()
	add_child(_view)


func play(replay: Replay) -> void:
	_sounds.level_loaded()
	_replay = replay
	player = Replay.Player.new(replay)
	_view.show_simulation(player.sim)


func advance(delta: float) -> void:
	_ahead += minf(delta, MAX_DELTA)
	while _ahead >= Ninja.DT:
		_ahead -= Ninja.DT
		tick()


func tick() -> void:
	if repeat and player.finished():
		play(_replay)
	player.advance()
	_view.after_step()
	_sounds.after_step(player.sim, _view.actors.body_hits(), _view.actors.is_torn())


func stop() -> void:
	_sounds.level_loaded()


## Chamar depois de andar ou de mover a caixa.
func refresh() -> void:
	var level_size := Vector2(player.sim.level.width, player.sim.level.height)
	var focus := level_size * 0.5
	if follow:
		var half := size * 0.5 / ZOOM
		focus = _ninja_center().max(half).min(level_size - half)
	# A camera fica no meio da tela, nao da caixa: e dali que sai a borda clara das paredes.
	var to_screen := UIScreen.SIZE * 0.5 - (position + size * 0.5)
	_view.camera.zoom = ZOOM
	_view.camera.center = focus + Vector2(to_screen.x, -to_screen.y) / ZOOM
	_view.screen_center = UIScreen.SIZE * 0.5 - position
	var seen := size / ZOOM
	_view.actors.visible_area = Rect2(focus - seen * 0.5, seen)
	_view.fit()


func set_volume(volume: float) -> void:
	_sounds.volume = volume


func _ninja_center() -> Vector2:
	var points := _view.actors.focus_points(0.0)
	var area := Rect2(points[0], Vector2.ZERO)
	for point in points:
		area = area.expand(point)
	return area.get_center()
