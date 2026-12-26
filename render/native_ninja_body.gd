class_name NativeNinjaBody
extends NinjaBody
## O NinjaBody feito em C++ (native/character.cpp), com a mesma cara para o resto do jogo.
## Os pontos so viram objetos depois da morte, quando as coisas da fase podem toca-los.

var native := Native.create(&"NativeBody")

var _serials := PackedInt32Array()


func _init(character: RefCounted, parents: PackedInt32Array) -> void:
	super(parents)
	native.setup(character)


func step_native(world: SimWorld, base: Transform2D, anim: String, value: float, push: Vector2, center: Vector2) -> void:
	for i in points.size():  # o que os objetos da fase empurraram
		if points[i].alive:
			native.set_point(i, points[i].pos, points[i].prev_pos)
	native.step(world.native, base, anim, value, push, center)
	hits.clear()
	var speeds: PackedFloat64Array = native.hit_speeds()
	if not points.is_empty() or not speeds.is_empty():
		_read_points()
	if speeds.is_empty():
		return
	var places: PackedVector2Array = native.hit_places()
	for i in range(0, speeds.size(), 2):
		var hit := Hit.new()
		hit.point = points[int(speeds[i])]
		hit.speed = speeds[i + 1]
		hit.pos = places[i]
		hit.normal = places[i + 1]
		hits.append(hit)


func blast(center: Vector2, force: float) -> void:
	native.blast(center, force)
	if not points.is_empty():
		_read_points()


func touchable() -> Array[SimBody]:
	_read_points()
	return super()


func focus_points(seconds: float) -> PackedVector2Array:
	return native.focus_points(seconds)


func _read_points() -> void:
	var places: PackedVector2Array = native.get_points()
	var states: PackedInt32Array = native.get_states()
	points.resize(states.size() / 2)
	_serials.resize(points.size())
	for i in points.size():
		if points[i] == null or _serials[i] != states[i * 2 + 1]:
			points[i] = Point.new()
			_serials[i] = states[i * 2 + 1]
		points[i].alive = states[i * 2] == 1
		points[i].pos = places[i * 2]
		points[i].prev_pos = places[i * 2 + 1]
