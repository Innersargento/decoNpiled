class_name IconArt
extends Node2D
## Imagem no meio de uma celula de grade.

const SCALE := 0.8

var region: Rect2
var upside_down := false
var color := Color.WHITE

var _texture: Texture2D
var _area: Vector2


func _init(texture: Texture2D, area: Vector2) -> void:
	_texture = texture
	_area = area
	region = Rect2(Vector2.ZERO, texture.get_size())


func _draw() -> void:
	var size := region.size * minf(_area.x / region.size.x, _area.y / region.size.y) * SCALE
	if upside_down:
		draw_set_transform(Vector2(0, _area.y), 0, Vector2(1, -1))
	draw_texture_rect_region(_texture, Rect2((_area - size) * 0.5, size), region, color)
