class_name LevelSnapshot
extends SubViewport
## Fotografa uma partida com a fase inteira, para a transicao com a tela de episodios (0x82179540).

var _view: LevelView


func _init(data: GameData) -> void:
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view = LevelView.new(data)
	add_child(_view)


## `pixel_scale`: pixels da janela por pixel do jogo, para a imagem nao perder nitidez.
func take(sim: Simulation, actors: SimView, pixel_scale: float) -> Texture2D:
	var level_size := Vector2(sim.level.width, sim.level.height)
	var zoom := LevelCamera.whole_zoom(level_size) * pixel_scale
	size = Vector2i((level_size * zoom).round())
	_view.show_simulation(sim)
	_view.actors.copy_look(actors)
	_view.camera.zoom = zoom
	_view.camera.center = level_size * 0.5
	_view.fit()
	render_target_update_mode = SubViewport.UPDATE_ONCE
	return get_texture()
