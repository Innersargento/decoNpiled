class_name EffectsView
extends Node2D
## Guarda e desenha os efeitos em andamento.

const DIR := "InGame/%s"

var _data: GameData
var _files: Dictionary = {}  # nome -> EffectFile
var _live: Array[VisualEffect] = []
var _loops: Dictionary = {}  # chave -> efeito que dura enquanto algo acontece
var _native := Native.create(&"NativeEffects")  # faz tudo isto em C++, ou null
var _light := Node2D.new()  # os que somam luz


func _init(data: GameData) -> void:
	_data = data
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	var material_add := CanvasItemMaterial.new()
	material_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light.material = material_add
	_light.draw.connect(_draw_batches.bind(_light, EffectFile.Blend.ADD))
	add_child(_light)


func clear() -> void:
	_live.clear()
	if _native != null:
		_native.clear()
	_loops.clear()
	_redraw()


func count(effect_name: String) -> int:
	if _native != null:
		return _native.count(_file(effect_name))
	return _live.filter(func(e: VisualEffect) -> bool: return e.file == _files.get(effect_name)).size()


## Devolve o que move() e stop() pedem: um VisualEffect ou um numero, se for em C++.
func play(effect_name: String, from: Transform2D, to := Transform2D.IDENTITY) -> Variant:
	if _native != null:
		return _native.play(_file(effect_name), from, to)
	var effect := VisualEffect.new(_file(effect_name), from, to)
	_live.append(effect)
	return effect


## `wanted`: chave -> [nome, origem, alvo] dos efeitos que devem estar ligados agora.
func set_loops(wanted: Dictionary) -> void:
	for key: Variant in _loops.keys():
		if not wanted.has(key):
			_stop(_loops[key])
			_loops.erase(key)
	for key: Variant in wanted:
		var loop: Array = wanted[key]
		if _loops.has(key):
			_move(_loops[key], loop[1], loop[2])
		else:
			_loops[key] = play(loop[0], loop[1], loop[2])


func _move(effect: Variant, from: Transform2D, to: Transform2D) -> void:
	if _native != null:
		_native.move(effect, from, to)
	else:
		effect.move(from, to)


func _stop(effect: Variant) -> void:
	if _native != null:
		_native.stop(effect)
	else:
		effect.stop()


func tick() -> void:
	if _native != null:
		_native.tick()
		_redraw()
		return
	var alive: Array[VisualEffect] = []
	for effect in _live:
		if effect.tick():
			alive.append(effect)
	_live = alive
	_redraw()


func _redraw() -> void:
	queue_redraw()
	_light.queue_redraw()


func _draw() -> void:
	_draw_batches(self, EffectFile.Blend.ALPHA)


func _draw_batches(canvas: Node2D, blend: EffectFile.Blend) -> void:
	if _native != null:
		_native.draw(canvas.get_canvas_item(), blend)
		return
	for effect in _live:
		effect.refresh()
		var batch := effect.mesh.batches[blend]
		if not batch.indices.is_empty():
			RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), batch.indices, batch.points,
					batch.colors, batch.uvs, PackedInt32Array(), PackedFloat32Array(), effect.file.texture.get_rid())


## EffectFile, ou o numero dele na biblioteca em C++.
func _file(effect_name: String) -> Variant:
	if not _files.has(effect_name):
		var path := DIR % effect_name
		var bytes := _data.read("VisualEffects/%s.visfx" % path)
		var texture := _data.load_texture("Textures/%s.png" % path)
		_files[effect_name] = _native.add_file(bytes, texture) if _native != null else EffectFile.new(bytes, texture)
	return _files[effect_name]
