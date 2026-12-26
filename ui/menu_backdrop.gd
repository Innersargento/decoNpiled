class_name MenuBackdrop
extends Node2D
## O que se ve atras dos menus: tres partidas gravadas, uma sobre a outra, que descem
## devagar. A que sai por baixo volta por cima com outra partida (0x821766E8).

const REPLAYS := "Replays/replay%d.dat"
const BOXES := 3
const CYCLE := 30.0  # segundos para dar a volta (0x8274E0A4)
const GAP := 20.0
const VOLUME := 0.5
const MIN_RECORDING := 600  # passos: a partida do jogador so aparece aqui se durar 10 s (0x8213BDC0)

## Em aparelhos fracos so a partida mais a vista anda; as outras ficam paradas.
static var one_at_a_time := OS.has_feature(SmoothCanvas.HANDHELD)

var pinned: Replay  # a ultima partida do jogador, sempre numa das caixas

var _data: GameData
var _paper: Texture2D
var _screen: UIScreen
var _boxes: Array[ReplayView] = []
var _shown: Array[Replay] = [null, null, null]
var _last_y := PackedFloat32Array([0.0, 0.0, 0.0])
var _active := -1  # a que anda, com one_at_a_time
var _count := 0
var _time := 0.0


func _init(ctx: UIContext, sounds: SoundPlayer) -> void:
	_data = ctx.data
	while _data.has(REPLAYS % _count):
		_count += 1
	_screen = ctx.open_screen("ReplayScreen")
	_screen.rests = true
	add_child(_screen)
	_paper = ctx.texture(_screen.element("Background").texture)
	for i in BOXES:
		var element := _screen.element("ReplayBox%d" % (i + 1))
		_screen.hidden_elements[element.name] = true
		var box := ReplayView.new(_data, GameSounds.new(sounds, VOLUME))
		box.position = element.rect.position
		box.size = element.rect.size
		_boxes.append(box)
		add_child(box)
	visible = false


## O original so cobre 1280x720; em janelas mais largas ou altas o pontilhado continua.
func _draw() -> void:
	for x in range(-1, 2):
		for y in range(-1, 2):
			draw_texture(_paper, Vector2(x, y) * UIScreen.SIZE)


func start() -> void:
	visible = true
	for i in BOXES:
		_load(i)
	_move_boxes()


func stop() -> void:
	visible = false
	for box in _boxes:
		box.stop()


## Os replays do How To Play tocam sozinhos (0x82168988).
func set_muted(muted: bool) -> void:
	for box in _boxes:
		box.set_volume(0.0 if muted else VOLUME)


## Passa a mostrar a partida que o jogador acabou de jogar.
func pin(replay: Replay) -> void:
	if replay.length >= MIN_RECORDING:
		pinned = replay


func _process(delta: float) -> void:
	if not visible:
		return
	delta = minf(delta, ReplayView.MAX_DELTA)
	_time = fmod(_time + delta, CYCLE)
	if one_at_a_time:
		_choose_active()
		_boxes[_active].advance(delta)
	else:
		for box in _boxes:
			box.advance(delta)
	_move_boxes()


## A mais perto do meio da tela. A que para cala os seus sons continuos.
func _choose_active() -> void:
	var best := 0
	for i in BOXES:
		if _distance_to_middle(i) < _distance_to_middle(best):
			best = i
	if best != _active:
		if _active >= 0:
			_boxes[_active].stop()
		_active = best


func _distance_to_middle(i: int) -> float:
	return absf(_boxes[i].position.y + _boxes[i].size.y * 0.5 - UIScreen.SIZE.y * 0.5)


func _move_boxes() -> void:
	var pitch := _boxes[0].size.y + GAP
	var total := pitch * BOXES
	var y := total * _time / CYCLE - pitch
	for i in BOXES:
		if _last_y[i] > y:
			_load(i)
		# A parada so precisa ser refeita quando anda um pixel inteiro.
		var same := one_at_a_time and i != _active and floorf(_last_y[i]) == floorf(y)
		_last_y[i] = y
		_boxes[i].position.y = y
		if not same:
			_boxes[i].refresh()
		y += pitch
		if y > total - pitch:
			y -= total


func _load(i: int) -> void:
	if pinned != null and pinned not in _shown:
		_shown[i] = pinned
	else:
		_shown[i] = Replay.parse(_data.read(REPLAYS % (randi() % _count)))
	_boxes[i].play(_shown[i])
