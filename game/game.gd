class_name Game
extends Node2D
## Uma partida de campanha: fases em sequencia, relogio do episodio e textos sobre a fase.
## Os menus por cima (pausa, dica) sao do Menu, que e quem fala com o jogador.

signal hint_shown(id: int, at: Vector2)  # `at`: o interruptor, na tela
signal finished
signal died  # nao vale para quem desistiu ou ficou sem tempo
signal level_loaded
signal level_started
signal level_left  # a camera terminou de afastar: chamar load_next_level
signal stepped(sim: Simulation, body_hits: PackedFloat32Array, torn: bool)

const RETRY_DELAY := 0.5  # segundos entre a morte e poder tentar de novo (0x82129540)
const LABELS := ["LevelTxt", "PressStartTxt", "LabelEpisodeNrLevelNr"]
const AXIS_SCALE := 3.5
const KEEP_RECORDING := 3.0  # segundos gravados depois da morte ou da vitoria

## Repeticao da tentativa: a camera afasta, a partida gravada corre na propria fase e, no fim,
## fica parada no ultimo momento (estados 4 e 5 de 0x82127CB0).
enum Watch { OFF, LEAVING, PLAYING, ENDED }
enum Phase { READY, PLAYING, DEAD, WON, LEAVING, LEFT }  # LEAVING: a camera afasta antes da proxima fase

var ctx: UIContext
var phase := Phase.READY
var paused := false
var covered := false  # ha uma transicao por cima: o nome da fase espera
var episode: Campaign.Episode
var level_index := 0
var time_left := 0.0
var sim: Simulation
var recording: Replay  # desta tentativa
var retries := 0  # derrotas neste episodio, inclusive desistencias
var gold := 0  # ouros das fases vencidas deste episodio
var watch := Watch.OFF

var _campaign: Campaign
var _view: LevelView
var _overlay: UIScreen
var _level_start_time := 0.0
var _player: Replay.Player
var _watched_time := 0.0  # relogio durante a repeticao
var _out_of_time := false
var _gave_up := false
var _gold_before := 0  # antes da fase vencida, para o caso de ela ser repetida
var _ended_for := 0.0  # segundos desde a morte ou a vitoria
var _labels_alpha := 0.0
var _overlay_shows := []  # de que situacao sao os textos fixos
var _next_episode: Campaign.Episode  # troca de episodio quando a camera terminar de afastar
var _jump_released := false  # o botao que comeca a fase nao pode virar pulo


func _init(context: UIContext, campaign: Campaign, new_episode: Campaign.Episode, first_level := 0) -> void:
	ctx = context
	_campaign = campaign
	episode = new_episode
	level_index = first_level
	time_left = episode.time
	_view = LevelView.new(ctx.data)
	add_child(_view)
	_overlay = ctx.open_screen(_overlay_name())
	_overlay.use_native()  # o relogio faz o HUD ser redesenhado a cada passo
	_overlay.scales["LevelTxt"] = 2.0  # 0x82126BD0
	add_child(_overlay)


func _ready() -> void:
	get_viewport().size_changed.connect(_fit)
	_fit()
	_load_level()


## O que a transicao com a tela de episodios fotografa.
func actors() -> SimView:
	return _view.actors


## Na transicao entre fases a barra de tempo fica por cima da tela de episodios.
func raise_overlay(raised: bool) -> void:
	_overlay.z_index = 1 if raised else 0


func set_ninja_colors(colors: Array[Color]) -> void:
	_view.actors.ninja_colors = colors


## Botao de comecar, continuar ou tentar de novo. Devolve true se foi usado.
func confirm() -> bool:
	match phase:
		Phase.READY:
			phase = Phase.PLAYING
			_jump_released = false
			level_started.emit()
		Phase.DEAD:
			if _ended_for <= RETRY_DELAY:
				return false
			restart_level()
		Phase.WON:
			watch = Watch.OFF
			if _is_last_level():
				finished.emit()
				return true
			_leave()
		_:
			return false
	_update_overlay()
	return true


## Repete a fase com o relogio que havia no inicio dela.
func restart_level() -> void:
	time_left = _level_start_time
	if phase == Phase.WON:
		gold = _gold_before  # 0x821294A0
	_load_level()


## Mostra de novo a tentativa que acabou. Pode ser pedido outra vez durante a repeticao.
func watch_replay() -> void:
	if phase != Phase.DEAD and phase != Phase.WON or watch == Watch.LEAVING:
		return
	watch = Watch.LEAVING
	_view.camera.leave()
	_update_overlay()


func is_recorded() -> bool:
	return watch == Watch.PLAYING or watch == Watch.ENDED


## Botao de desistir: mata o ninja, e a fase pode ser repetida (0x82113F78).
func give_up() -> void:
	if phase == Phase.PLAYING:
		_explode_ninja()


## Depois dos resultados o jogo segue direto para o episodio seguinte (0x821296B8).
func go_to_episode(next: Campaign.Episode) -> void:
	_next_episode = next
	_leave()
	_update_overlay()


## Barra de ajuda do fim da fase (0x82128CD8), ou vazia se a fase nao acabou.
func hint() -> Dictionary:
	const REPLAY := ["Y", 10102]
	match phase:
		Phase.WON:
			return {0: ["", ctx.loc.text(1501) % [episode.index, level_index]],
					1: ["X", 1506], 3: ["A", 1502], 4: REPLAY}
		Phase.DEAD:
			return {0: ["", 10101], 3: ["A", 10103], 4: REPLAY}
	return {}


func _physics_process(delta: float) -> void:
	var fade := delta / UIAnimation.DURATION
	_labels_alpha = move_toward(_labels_alpha, 1.0 if phase == Phase.READY and not covered else 0.0, fade)
	_update_labels()
	if paused or phase == Phase.READY or phase == Phase.LEFT:
		return
	var jump := Input.is_action_pressed("game_jump") or Input.is_action_just_pressed("game_jump")
	if not jump:
		_jump_released = true
	step(_axis(), jump and _jump_released,
			Input.get_vector("camera_left", "camera_right", "camera_down", "camera_up"))


## Troca entre fase inteira, camera normal e camera proxima.
func cycle_camera() -> void:
	_view.camera.cycle_mode()


func _move_camera(stick: Vector2) -> void:
	var points := _view.actors.focus_points()
	var area := Rect2(points[0], Vector2.ZERO)
	for point in points:
		area = area.expand(point)
	_view.camera.update(Ninja.DT, area.position, area.end, stick)
	_view.fit()
	if not _view.camera.settled():
		return
	if phase == Phase.LEAVING:
		phase = Phase.LEFT
		level_left.emit()
	elif watch == Watch.LEAVING:
		_start_watching()


func _start_watching() -> void:
	watch = Watch.PLAYING
	_watched_time = _level_start_time
	_player = Replay.Player.new(recording)
	sim = _player.sim
	_view.show_simulation(sim)
	level_loaded.emit()
	_update_overlay()


func load_next_level() -> void:
	level_index = _campaign.next_level(episode, level_index)
	if _next_episode != null:
		episode = _next_episode
		_next_episode = null
		level_index = _campaign.next_level(episode)
		time_left = episode.time
		retries = 0
		gold = 0
	_load_level()


func _leave() -> void:
	phase = Phase.LEAVING
	_view.camera.leave()


func _explode_ninja() -> void:
	_gave_up = true
	recording.add_kill()
	sim.explode_ninja()


func step(axis: float, jump: bool, camera_stick := Vector2.ZERO) -> void:
	if is_recorded():
		_step_recorded()
	else:
		_step_live(axis, jump)
	_update_overlay()
	_move_camera(camera_stick)


func _step_recorded() -> void:
	_ended_for += Ninja.DT
	var was_alive := sim.ninja.status == Ninja.Status.ALIVE
	if watch == Watch.PLAYING:
		_player.advance()
		if _player.finished():
			watch = Watch.ENDED
	else:
		sim.step(0.0, false)
	if was_alive:
		_watched_time = maxf(_watched_time + sim.gold_taken * Campaign.GOLD_TIME - Ninja.DT, 0.0)
	_view.after_step()
	stepped.emit(sim, _view.actors.body_hits(), _view.actors.is_torn())


func _step_live(axis: float, jump: bool) -> void:
	if _ended_for < KEEP_RECORDING:
		recording.add_step(axis, jump)
	sim.step(axis, jump)
	time_left += sim.gold_taken * Campaign.GOLD_TIME
	if phase == Phase.PLAYING:
		time_left -= Ninja.DT
		if time_left <= 0.0:
			time_left = 0.0
			_out_of_time = true
			_explode_ninja()
	_view.after_step()
	stepped.emit(sim, _view.actors.body_hits(), _view.actors.is_torn())
	for event: Array in sim.events:
		if event[0] == "hint":
			hint_shown.emit(event[2], _view.to_global(event[1]))
	_ended_for += Ninja.DT
	if phase == Phase.PLAYING:
		_ended_for = 0.0
		if sim.ninja.status == Ninja.Status.DEAD:
			phase = Phase.DEAD
			retries += 1  # 0x82128CD8
			if not _gave_up:
				died.emit()
		elif sim.ninja.status == Ninja.Status.WON:
			phase = Phase.WON
			_gold_before = gold
			gold += sim.ninja.gold
			if _is_last_level():
				_on_last_level_won()


func _on_last_level_won() -> void:
	_campaign.complete(episode, time_left)


## Tres velocidades para cada lado, conforme o analogico (0x8210D678).
func _axis() -> float:
	var stick := Input.get_action_raw_strength("game_right") - Input.get_action_raw_strength("game_left")
	return int(stick * AXIS_SCALE) / 3.0


func _load_level() -> void:
	recording = Replay.record(_read_level())
	watch = Watch.OFF
	sim = Simulation.new(recording.level)
	_view.show_simulation(sim)
	_level_start_time = time_left
	_out_of_time = false
	_gave_up = false
	phase = Phase.READY
	_labels_alpha = 0.0
	level_loaded.emit()
	_update_overlay()


func _overlay_name() -> String:
	return "CampaignGameOverlay"


func _is_last_level() -> bool:
	return _campaign.next_level(episode, level_index) < 0


func _read_level() -> LevelData:
	return _campaign.load_level(episode, level_index)


func _update_overlay() -> void:
	var shown_time := _watched_time if is_recorded() else time_left
	_overlay.texts["TimeTxt"] = "%.2f" % shown_time
	_overlay.values["TimeBar"] = clampf(shown_time / (episode.time * 2.0), 0.0, 1.0)  # 0x8212AC70
	var shown := [phase, watch, _out_of_time, episode, level_index, sim]
	if shown == _overlay_shows:
		return
	_overlay_shows = shown
	var ended := (phase == Phase.DEAD or phase == Phase.WON) and (watch == Watch.OFF or watch == Watch.ENDED)
	var hidden := {}
	for entry: Array in [["LabelOutOfTime", _out_of_time and ended], ["LabelContinueRetry", ended]]:
		if not entry[1]:
			hidden[entry[0]] = true
	_overlay.hidden_elements = hidden
	_overlay.texts["LevelTxt"] = sim.level.name if sim.level.name_id < 0 else ctx.loc.text(sim.level.name_id)
	_overlay.texts["LabelContinueRetry"] = ctx.loc.text(1513 if phase == Phase.WON else 1514)
	_overlay.texts["LabelEpisodeNrLevelNr"] = ctx.loc.text(31) % [episode.index, level_index]


## O nome da fase e os avisos surgem e somem em 0,3 s (0x8212AE38).
func _update_labels() -> void:
	for label: String in LABELS:
		var color := _overlay.element(label).color
		_overlay.tints[label] = Color(color, color.a * _labels_alpha)


func _fit() -> void:
	_view.fit()
	_overlay.position = ((get_viewport_rect().size - UIScreen.SIZE) * 0.5).floor()
