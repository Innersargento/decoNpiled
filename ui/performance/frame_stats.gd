class_name FrameStats
extends RefCounted
## Mede quanto dura cada parte do quadro. So trabalha entre start() e stop().
## Os monitores TIME_* do Godot nao servem: mudam uma vez por segundo e so guardam o pior valor.

const HISTORY := 120  # quadros guardados para o grafico e o pior caso
const LATE := 1.08  # quadro acima disto do prazo conta como atrasado
const BUSY := 0.9  # parte do prazo que, gasta em processador, ja explica o atraso
const GPU_IDLE := 0.7

enum Limit { NONE, GAME, SCREENS, RENDER, GPU, DISPLAY }


## Medias por quadro, em milissegundos.
class Summary:
	var frame := 0.0
	var worst := 0.0  # de todo o historico
	var budget := 0.0  # prazo de cada quadro
	var game := 0.0  # passos da simulacao, com o desenho da fase
	var steps := 0.0  # passos por quadro
	var screens := 0.0  # _process de todos os nos e o desenho dos menus
	var render := 0.0  # envio dos desenhos a placa
	var wait := 0.0  # resto do envio: espera pela placa ou pela tela
	var gpu := 0.0  # 0: a placa nao informa (OpenGL ES)

	func cpu() -> float:
		return game + screens + render


	func limit() -> Limit:
		if frame <= budget * LATE:
			return Limit.NONE
		if cpu() >= budget * BUSY:
			if game >= screens and game >= render:
				return Limit.GAME
			return Limit.SCREENS if screens >= render else Limit.RENDER
		if gpu > 0.0 and gpu < budget * GPU_IDLE:
			return Limit.DISPLAY
		return Limit.GPU


var history := PackedFloat32Array()  # duracao dos ultimos quadros, do mais velho ao mais novo

var _tree: SceneTree
var _viewports: Array[Viewport] = []
var _game_start := 0
var _process_start := 0
var _render_start := 0
var _last_end := 0
var _game := 0
var _screens := 0
var _steps := 0
var _frames := 0
var _sum := Summary.new()


func start(tree: SceneTree) -> void:
	if _tree != null:
		return
	_tree = tree
	history.clear()
	_last_end = 0
	_game_start = 0
	_reset()
	tree.physics_frame.connect(_on_physics)
	tree.process_frame.connect(_on_process)
	RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	_find_viewports()


func stop() -> void:
	if _tree == null:
		return
	_tree.physics_frame.disconnect(_on_physics)
	_tree.process_frame.disconnect(_on_process)
	RenderingServer.frame_pre_draw.disconnect(_on_pre_draw)
	RenderingServer.frame_post_draw.disconnect(_on_post_draw)
	_measure_viewports(false)
	_viewports.clear()
	_tree = null


func running() -> bool:
	return _tree != null


## Medias desde a ultima chamada, ou null se nenhum quadro terminou.
func take() -> Summary:
	if _frames == 0:
		return null
	var out := _sum
	for part in ["frame", "game", "steps", "screens", "render", "wait", "gpu"]:
		out.set(part, out.get(part) / _frames)
	for time in history:
		out.worst = maxf(out.worst, time)
	out.budget = budget()
	_reset()
	_find_viewports()
	return out


## Prazo de um quadro: o da tela, ou o do limite de fps se for mais lento.
static func budget() -> float:
	var rate := DisplayServer.screen_get_refresh_rate()
	if rate <= 0.0:
		rate = 60.0
	if Engine.max_fps > 0:
		rate = minf(rate, Engine.max_fps)
	return 1000.0 / rate


func _reset() -> void:
	_sum = Summary.new()
	_frames = 0
	_game = 0
	_screens = 0
	_steps = 0


## O ninja, os replays e as miniaturas tem as suas proprias imagens.
func _find_viewports() -> void:
	_viewports.assign(_tree.root.find_children("*", "SubViewport", true, false))
	_viewports.append(_tree.root)
	_measure_viewports(true)


func _measure_viewports(on: bool) -> void:
	for viewport in _viewports:
		if is_instance_valid(viewport):
			RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), on)


func _on_physics() -> void:
	if _game_start == 0:
		_game_start = Time.get_ticks_usec()
	_steps += 1


func _on_process() -> void:
	_process_start = Time.get_ticks_usec()
	if _game_start > 0:
		_game += _process_start - _game_start
		_game_start = 0


func _on_pre_draw() -> void:
	_render_start = Time.get_ticks_usec()
	_screens += _render_start - _process_start


func _on_post_draw() -> void:
	var now := Time.get_ticks_usec()
	if _last_end > 0 and _render_start > _last_end:
		_add_frame((now - _last_end) * 0.001, (now - _render_start) * 0.001)
	_last_end = now
	_game = 0
	_screens = 0
	_steps = 0


func _add_frame(frame: float, drawing: float) -> void:
	var cpu := RenderingServer.get_frame_setup_time_cpu()
	var gpu := 0.0
	for viewport in _viewports:
		if is_instance_valid(viewport):
			var rid := viewport.get_viewport_rid()
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	cpu = clampf(cpu, 0.0, drawing)
	_sum.frame += frame
	_sum.game += _game * 0.001
	_sum.steps += _steps
	_sum.screens += _screens * 0.001
	_sum.render += cpu
	_sum.wait += drawing - cpu
	_sum.gpu += gpu
	_frames += 1
	history.append(frame)
	if history.size() > HISTORY:
		history = history.slice(history.size() - HISTORY)
