class_name EffectsView
extends Node2D
## Guarda e desenha os efeitos em andamento.

const DIR := "InGame/%s"

var _data: GameData
var _files: Dictionary = {}  # nome -> EffectFile
var _live: Array[VisualEffect] = []
var _loops: Dictionary = {}  # chave -> efeito que dura enquanto algo acontece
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
	_loops.clear()
	_redraw()


func count(effect_name: String) -> int:
	return _live.filter(func(e: VisualEffect) -> bool: return e.file == _files.get(effect_name)).size()


func play(effect_name: String, from: Transform2D, to := Transform2D.IDENTITY) -> VisualEffect:
	var effect := VisualEffect.new(_file(effect_name), from, to)
	_live.append(effect)
	return effect


## `wanted`: chave -> [nome, origem, alvo] dos efeitos que devem estar ligados agora.
func set_loops(wanted: Dictionary) -> void:
	for key: Variant in _loops.keys():
		if not wanted.has(key):
			_loops[key].stop()
			_loops.erase(key)
	for key: Variant in wanted:
		var loop: Array = wanted[key]
		if _loops.has(key):
			_loops[key].move(loop[1], loop[2])
		else:
			_loops[key] = play(loop[0], loop[1], loop[2])


func tick() -> void:
	_live = _live.filter(func(effect: VisualEffect) -> bool: return effect.tick())
	_redraw()


func _redraw() -> void:
	queue_redraw()
	_light.queue_redraw()


func _draw() -> void:
	_draw_batches(self, EffectFile.Blend.ALPHA)


func _draw_batches(canvas: Node2D, blend: EffectFile.Blend) -> void:
	for effect in _live:
		var batch := effect.mesh.batches[blend]
		if not batch.indices.is_empty():
			RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), batch.indices, batch.points,
					batch.colors, batch.uvs, PackedInt32Array(), PackedFloat32Array(), effect.file.texture.get_rid())


func _file(effect_name: String) -> EffectFile:
	if not _files.has(effect_name):
		var path := DIR % effect_name
		_files[effect_name] = EffectFile.new(_data.read("VisualEffects/%s.visfx" % path),
				_data.load_texture("Textures/%s.png" % path))
	return _files[effect_name]
