class_name BitmapFont
extends RefCounted
## Fonte original (.font + paginas .png), com as regras de espacamento e quebra do jogo.

enum Align { BEGIN, CENTER, END }

const NO_WRAP := INF


class Glyph:
	var page: int
	var uv: Rect2
	var offset: Vector2
	var size: Vector2
	var advance: float


var line_height: int
var spacing: float
var _glyphs: Dictionary = {}
var _pages: Array[Texture2D] = []
var _device_art: Dictionary = {}  # KeyArt.Device -> codigo do botao -> desenho que o substitui


static func load_font(data: GameData, path: String, size: int, letter_spacing: float) -> BitmapFont:
	var s := StreamPeerBuffer.new()
	s.big_endian = true
	s.data_array = data.read(path + ".font")
	if s.get_size() < 12 or s.get_32() != 1:
		return null
	var font := BitmapFont.new()
	font.line_height = size
	font.spacing = letter_spacing
	s.get_32()
	var count := s.get_32()
	if s.get_size() != 12 + count * 60:
		return null
	for i in count:
		var code := s.get_32()
		var g := Glyph.new()
		g.page = s.get_32()
		var top_left := Vector2(s.get_float(), s.get_float())
		s.seek(s.get_position() + 16)
		g.uv = Rect2(top_left, Vector2(s.get_float(), s.get_float()) - top_left)
		g.offset = Vector2(s.get_float(), s.get_float())
		g.size = Vector2(s.get_32(), s.get_32())
		g.advance = s.get_float()
		font._glyphs[code] = g
	var page := 0
	while data.has("%s_%d.png" % [path, page]):
		font._pages.append(data.load_texture("%s_%d.png" % [path, page]))
		page += 1
	return font if page > 0 else null


## Desenhos no lugar dos botoes do controle, para quem usa o teclado ou o toque.
func set_device_art(art: Dictionary) -> void:
	for device: KeyArt.Device in art:
		_device_art[device] = {}
		for code: int in art[device]:
			_device_art[device][code] = _whole_texture(art[device][code])


func has_letter(letter: String) -> bool:
	return letter == " " or _glyphs.has(letter.unicode_at(0))


func _whole_texture(texture: Texture2D) -> Glyph:
	var g := Glyph.new()
	g.page = _pages.size()
	g.uv = Rect2(0, 0, 1, 1)
	g.size = texture.get_size()
	g.offset = Vector2(0, -19)  # a mesma altura dos botoes da fonte
	g.advance = g.size.x
	_pages.append(texture)
	return g


func measure(text: String, wrap := NO_WRAP) -> Vector2:
	var size := Vector2.ZERO
	for item in _layout(text, wrap):
		size.x = maxf(size.x, item[1].x + item[0].advance + spacing)
		size.y = maxf(size.y, item[1].y + item[0].size.y)  # como no original: ultimo glifo inteiro
	return size


## Desenha dentro de rect. clip limita o texto na horizontal (x inicial, x final).
func draw(canvas: CanvasItem, text: String, rect: Rect2, color: Color, h := Align.BEGIN,
		v := Align.BEGIN, wrap := NO_WRAP, clip := Vector2(-INF, INF)) -> void:
	var free := rect.size - measure(text, wrap)
	var origin := (rect.position + Vector2(free.x * h * 0.5, free.y * v * 0.5)).round()
	for item in _layout(text, wrap):
		var g: Glyph = item[0]
		if g.page < 0:
			continue
		var pos: Vector2 = origin + item[1] + g.offset + Vector2(0, line_height)
		var x0 := maxf(pos.x, clip.x)
		var x1 := minf(pos.x + g.size.x, clip.y)
		if x1 <= x0:
			continue
		var page := _pages[g.page]
		var uv := Rect2(g.uv.position * page.get_size(), g.uv.size * page.get_size())
		var scale := uv.size.x / g.size.x
		uv = Rect2(uv.position.x + (x0 - pos.x) * scale, uv.position.y, (x1 - x0) * scale, uv.size.y)
		var tint := Color(1, 1, 1, color.a) if item[2] else color
		canvas.draw_texture_rect_region(page, Rect2(x0, pos.y, x1 - x0, g.size.y), uv, tint)


## Lista de [Glyph, posicao, e_botao_do_controle]. O espaco depois da palavra tambem precisa
## caber; a palavra maior que a linha e cortada (0x822F1E58).
func _layout(text: String, wrap: float) -> Array:
	var out := []
	var pen := Vector2.ZERO
	var device_art: Dictionary = _device_art.get(KeyArt.device, {})
	var word := 0  # primeiro item da palavra atual
	for i in text.length():
		var code := text.unicode_at(i)
		if code == 10:
			pen = Vector2(0, pen.y + line_height)
			word = out.size()
			continue
		var g: Glyph = device_art.get(code, _glyphs.get(code))
		if g == null:
			continue
		var advance := g.advance + spacing
		var is_space := code == 32 or code == 9
		if pen.x + advance >= wrap:
			var shift: float = out[word][1].x if word < out.size() else pen.x
			if shift > 0.0:
				for j in range(word, out.size()):
					out[j][1] += Vector2(-shift, line_height)
				pen = Vector2(pen.x - shift, pen.y + line_height)
			elif pen.x > 0.0:
				pen = Vector2(0, pen.y + line_height)
				word = out.size()
		out.append([g, pen, code >= 0xFF00 and code <= 0xFF09])
		pen.x += advance
		if is_space:
			word = out.size()
	return out
