class_name SmoothCanvas
extends Node2D
## Desenha poligonos sem serrilhado: pinta numa imagem maior e reduz.
## O Godot nao tem MSAA em 2D no renderizador Compatibility; no original, a placa cuida disso.

const SAMPLES := 4  # por lado, por pixel da tela
const HANDHELD_SAMPLES := 2  # a placa do R36S e fraca
const HANDHELD := "handheld"  # ligado no preset de exportacao
const MAX_SIDE := 2048
const SIZE_STEP := 64  # a imagem muda de tamanho aos saltos, para nao ser recriada a toda hora
const SHRINK_AFTER := 60  # quadros sobrando espaco antes de a imagem diminuir
const SHADER := "shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;
uniform float spread;
varying float opacity;
void vertex() {
	opacity = COLOR.a;
}
void fragment() {
	vec2 d = TEXTURE_PIXEL_SIZE * spread;
	COLOR = opacity * 0.25 * (texture(TEXTURE, UV + d) + texture(TEXTURE, UV - d)
			+ texture(TEXTURE, UV + vec2(d.x, -d.y)) + texture(TEXTURE, UV + vec2(-d.x, d.y)));
}"

var _image := SubViewport.new()
var _pen := Node2D.new()
var _paint: Callable
var _area: Rect2i  # pixels da tela cobertos pela imagem
var _to_screen: Transform2D
var _spare_for := 0


## `paint` recebe o CanvasItem onde desenhar.
func _init(paint: Callable) -> void:
	_paint = paint
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	var shader := Shader.new()
	shader.code = SHADER
	material = ShaderMaterial.new()
	material.shader = shader
	_image.disable_3d = true
	_image.transparent_bg = true
	_image.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_image)
	_pen.visible = false  # nada a pintar antes do primeiro refresh()
	_image.add_child(_pen)
	_pen.draw.connect(func() -> void: _paint.call(_pen))


## `bounds`: o que sera desenhado, nas unidades do no pai. Chamar quando o desenho ou a camera mudar.
func refresh(bounds: Rect2) -> void:
	if not is_inside_tree():
		return
	_to_screen = get_viewport().get_final_transform() * get_global_transform_with_canvas()
	var pixels := (_to_screen * bounds).abs().grow(1.0)
	pixels = pixels.intersection(get_viewport().get_final_transform() * get_viewport_rect())
	if not pixels.has_area():  # fora da tela
		_area = Rect2i()
		queue_redraw()
		return
	_area.position = Vector2i(pixels.position.floor())
	_area.size = _steady(Vector2i(((pixels.end - Vector2(_area.position)) / SIZE_STEP).ceil()) * SIZE_STEP)
	var samples := HANDHELD_SAMPLES if OS.has_feature(HANDHELD) else SAMPLES
	while samples > 1 and _area.size[_area.size.max_axis_index()] * samples > MAX_SIDE:
		samples /= 2
	material.set_shader_parameter("spread", samples * 0.25)
	_image.size = _area.size * samples
	_pen.transform = Transform2D(0.0, Vector2.ONE * samples, 0.0, -Vector2(_area.position) * samples) * _to_screen
	_pen.visible = true
	_pen.queue_redraw()
	_image.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()


## Aumenta na hora e so diminui depois de um tempo: um corpo tremendo na divisa entre dois tamanhos
## faria a imagem ser recriada a cada quadro.
func _steady(wanted: Vector2i) -> Vector2i:
	var size := wanted.max(_area.size)
	_spare_for = _spare_for + 1 if size != wanted else 0
	if _spare_for < SHRINK_AFTER:
		return size
	_spare_for = 0
	return wanted


func _draw() -> void:
	if _area.has_area():
		draw_set_transform_matrix(_to_screen.affine_inverse())
		draw_texture_rect(_image.get_texture(), Rect2(_area), false)
