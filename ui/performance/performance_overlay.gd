class_name PerformanceOverlay
extends Node2D
## Medidas de desempenho por cima do jogo. Cada linha se liga em Settings > Performance.
## As linhas sao curtas para caber a esquerda dos paineis dos menus, que comecam em x = 300.
## Usa a fonte do Godot: a do jogo e desenhada letra a letra e pesaria na propria medida.

const ENABLED := "PerfOverlay"
const INTERVAL := 0.5  # segundos entre atualizacoes, para dar tempo de ler
const FONT_SIZE := 22
const ROW := 28.0
const MARGIN := 10.0
const LEFT := 8.0
const TOP := 78.0  # abaixo da barra de tempo
const GRAPH := Vector2(240, 70)
const GRAPH_BUDGETS := 3.0  # altura do grafico, em prazos de quadro
const BACK := Color(0, 0, 0, 0.7)
const GOOD := Color8(0x8C, 0xE0, 0x6C)
const BAD := Color8(0xFF, 0x70, 0x50)
const LIMITS := {
	FrameStats.Limit.NONE: "nothing",
	FrameStats.Limit.GAME: "CPU, game",
	FrameStats.Limit.SCREENS: "CPU, screens",
	FrameStats.Limit.RENDER: "CPU, draws",
	FrameStats.Limit.GPU: "GPU",
	FrameStats.Limit.DISPLAY: "display",
}

var stats := FrameStats.new()
var lines: Array[Array] = []  # [texto, cor]

var _device := DeviceStats.new()
var _shown: Dictionary = {}
var _since := 0.0
var _budget := 1.0
var _bars := PackedVector2Array()


func _init() -> void:
	z_index = 200  # acima do aviso de conquista
	visible = false
	set_process(false)


func _exit_tree() -> void:
	stats.stop()


## `values`: as opcoes do jogador, com as chaves Perf*.
func configure(values: Dictionary) -> void:
	_shown = values.duplicate()
	var on: bool = values[ENABLED] == 1
	visible = on
	set_process(on)
	if not on:
		stats.stop()
	elif not stats.running():
		lines.clear()
		_bars.clear()
		_since = 0.0
		stats.start(get_tree())
	elif not lines.is_empty():
		_since = INTERVAL  # a previa das opcoes responde logo


func _process(delta: float) -> void:
	_since += delta
	if _since < INTERVAL:
		return
	_since = 0.0
	var summary := stats.take()
	if summary == null:
		return
	_device.update()
	_write(summary)
	position = Vector2(LEFT, maxf((get_viewport_rect().size.y - UIScreen.SIZE.y) * 0.5, 0.0) + TOP).floor()
	queue_redraw()


func _has(option: String) -> bool:
	return _shown.get(option, 0) == 1


func _write(s: FrameStats.Summary) -> void:
	lines.clear()
	var late := s.frame > s.budget * FrameStats.LATE
	var color := BAD if late else GOOD
	if _has("PerfFps"):
		_add("FPS %.0f (lowest %.0f)" % [1000.0 / s.frame, 1000.0 / s.worst], color)
	if _has("PerfFrame"):
		_add("Frame %.1f ms (worst %.0f)" % [s.frame, s.worst], color)
	if _has("PerfLimit"):
		_add("Limited by: " + LIMITS[s.limit()], color)
	if _has("PerfCpu"):
		_add("CPU %.1f ms" % s.cpu())
		_add("    game %.1f (%.1f steps)" % [s.game, s.steps])
		_add("    screens %.1f" % s.screens)
		_add("    draws %.1f" % s.render)
	if _has("PerfGpu"):
		_add_gpu(s)
	if _has("PerfDraws"):
		var size := get_window().size
		_add("Draws %d, at %dx%d" % [
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				size.x, size.y])
		_add("    triangles %d" % RenderingServer.get_rendering_info(
				RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	if _has("PerfMemory"):
		_add_memory()
	if _has("PerfDevice"):
		_add_device()
	_budget = s.budget
	_bars.clear()
	if _has("PerfGraph"):
		_build_graph()


func _add(text: String, color := Color.WHITE) -> void:
	lines.append([text, color])


## Junta as partes que o aparelho informou.
func _add_parts(title: String, parts: PackedStringArray) -> void:
	if not parts.is_empty():
		_add(title + ", ".join(parts))


func _add_gpu(s: FrameStats.Summary) -> void:
	var times := PackedStringArray()
	if s.gpu > 0.0:
		times.append("%.1f ms" % s.gpu)
	times.append("wait %.1f ms" % s.wait)
	_add_parts("GPU ", times)
	var use := PackedStringArray()
	if _device.gpu_load >= 0.0:
		use.append("load %.0f%%" % (_device.gpu_load * 100.0))
	if _device.gpu_mhz >= 0.0:
		use.append("%.0f MHz" % _device.gpu_mhz)
	_add_parts("    ", use)


func _add_memory() -> void:
	var video := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	if _device.memory_mb >= 0.0:
		_add("Memory %.0f MB" % _device.memory_mb)
	_add("Video memory %.0f MB" % video)
	if _device.free_mb >= 0.0:
		_add("Free memory %.0f MB" % _device.free_mb)


func _add_device() -> void:
	if _device.main_load >= 0.0:
		_add("Main thread %.0f%%" % (_device.main_load * 100.0))
	if _device.total_load >= 0.0:
		_add("All threads %.0f%%" % (_device.total_load * 100.0))
	var chip := PackedStringArray()
	if _device.cpu_ghz >= 0.0:
		chip.append("%.2f GHz" % _device.cpu_ghz)
	if _device.temperature >= 0.0:
		chip.append("%.0f C" % _device.temperature)
	_add_parts("CPU at ", chip)


## Uma barra por quadro, o mais novo a direita.
func _build_graph() -> void:
	var step := GRAPH.x / FrameStats.HISTORY
	var x := GRAPH.x - stats.history.size() * step + step * 0.5
	for time in stats.history:
		_bars.append(Vector2(x, 0.0))
		_bars.append(Vector2(x, -minf(time / (_budget * GRAPH_BUDGETS), 1.0) * GRAPH.y))
		x += step


func _draw() -> void:
	if lines.is_empty() and _bars.is_empty():
		return
	var font := ThemeDB.fallback_font
	var size := Vector2(0.0, lines.size() * ROW)
	for line in lines:
		size.x = maxf(size.x, font.get_string_size(line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
	var graph_top := size.y + MARGIN * 0.5
	if not _bars.is_empty():
		size = Vector2(maxf(size.x, GRAPH.x), graph_top + GRAPH.y)
	draw_rect(Rect2(Vector2.ZERO, size + Vector2.ONE * MARGIN * 2.0), BACK)
	var y := MARGIN + FONT_SIZE
	for line in lines:
		draw_string(font, Vector2(MARGIN, y), line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, line[1])
		y += ROW
	if _bars.is_empty():
		return
	var base := Vector2(MARGIN, MARGIN + graph_top + GRAPH.y)
	draw_set_transform(base)
	draw_multiline(_bars, UIScreen.LIGHT, GRAPH.x / FrameStats.HISTORY - 1.0)
	var target := -GRAPH.y / GRAPH_BUDGETS  # a linha do prazo
	draw_line(Vector2(0.0, target), Vector2(GRAPH.x, target), UIScreen.FOCUS, 2.0)
	draw_set_transform(Vector2.ZERO)
