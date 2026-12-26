class_name VisualEffect
extends RefCounted
## Um efeito em andamento (0x82241C68, 0x82259CF0).


class LivePoint:
	var data: EffectFile.Point
	var at := Transform3D.IDENTITY
	var children: Array[LivePoint] = []
	var emitters: Array[EffectEmitters.Base] = []

	func _init(new_data: EffectFile.Point) -> void:
		data = new_data
		for child in data.children:
			children.append(LivePoint.new(child))
		for emitter in data.emitters:
			emitters.append(EffectEmitters.create(emitter))

	## Devolve false quando nao sobra nada vivo.
	func tick(delta: float, parent: LivePoint, other: Transform3D) -> bool:
		if data.kind == "STAT":
			at = parent.at * data.local
		elif data.kind == "AIMA":
			at = _aimed(parent.at.origin, other.origin)
		# Quem acabou sai, e o ultimo ocupa o lugar vago.
		var i := 0
		while i < children.size():
			if children[i].tick(delta, self, other):
				i += 1
			else:
				children[i] = children[-1]
				children.pop_back()
		i = 0
		while i < emitters.size():
			if emitters[i].tick(delta, at, other):
				i += 1
			else:
				emitters[i] = emitters[-1]
				emitters.pop_back()
		return not children.is_empty() or not emitters.is_empty()

	## Eixo Z, para onde as particulas saem, virado para o alvo (0x82255C68).
	static func _aimed(from: Vector3, to: Vector3) -> Transform3D:
		var z := (to - from).normalized()
		var up := Vector3.RIGHT if z.distance_squared_to(Vector3.RIGHT) >= 0.00001 else Vector3.UP
		var y := z.cross(up).normalized()
		return Transform3D(y.cross(z).normalized(), y, z, from)

	func stop() -> void:
		for child in children:
			child.stop()
		for emitter in emitters:
			emitter.time = emitter.duration

	func draw(mesh: EffectMesh, other: Transform3D) -> void:
		for child in children:
			child.draw(mesh, other)
		for emitter in emitters:
			emitter.draw(mesh, at, other)


## 1/60 em 32 bits, como no original: decide em que passo um efeito curto termina.
const DT := 0.0166666675359010696

var file: EffectFile
var mesh: EffectMesh
var _source: LivePoint
var _target: LivePoint
var _stale := false


func _init(new_file: EffectFile, from: Transform2D, to: Transform2D) -> void:
	file = new_file
	mesh = EffectMesh.new(file.cells)
	_source = LivePoint.new(file.source)
	_target = LivePoint.new(file.target)
	move(from, to)


func move(from: Transform2D, to: Transform2D) -> void:
	_source.at = _in_space(from)
	_target.at = _in_space(to)


static func _in_space(at: Transform2D) -> Transform3D:
	return Transform3D(Vector3(at.x.x, at.x.y, 0.0), Vector3(at.y.x, at.y.y, 0.0), Vector3.BACK,
			Vector3(at.origin.x, at.origin.y, 0.0))


func tick() -> bool:
	var source_alive := _source.tick(DT, null, _target.at)
	var target_alive := _target.tick(DT, null, _source.at)
	_stale = true
	return source_alive or target_alive


## Monta o desenho do passo atual. Fica fora de tick(): com varios passos num quadro, so o
## ultimo aparece.
func refresh() -> void:
	if not _stale:
		return
	_stale = false
	mesh.clear()
	_source.draw(mesh, _target.at)
	_target.draw(mesh, _source.at)
	mesh.finish()


## Para de emitir; o que ja saiu termina sozinho (0x8225A190).
func stop() -> void:
	_source.stop()
	_target.stop()
