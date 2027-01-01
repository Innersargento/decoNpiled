class_name UIScreen
extends Node2D
## Desenha e navega uma tela .nscr. Medidas e cores vem dos desenhistas do executavel original.

signal activated(element_name: String)
signal value_changed(element_name: String)
signal focus_moved
signal closed

enum State { OPENING, OPEN, CLOSING, CLOSED }

const SIZE := Vector2(1280, 720)
const DARK := Color8(0x38, 0x33, 0x30)
const LIGHT := Color8(0xA0, 0x97, 0x90)
const BODY := Color8(0x66, 0x5D, 0x58)
const FOCUS := Color8(0xFF, 0xD0, 0x00)
const BUTTON_TEXT := Color8(0xA9, 0xA0, 0x99)
const BUTTON_TEXT_FOCUS := Color8(0x69, 0x60, 0x59)
const NUMBER := Color8(0xFF, 0xD1, 0x02)
const GAIN := Color8(0xFF, 0xFF, 0x00)  # trecho recem-ganho de uma barra (0x8274E8B0)
const GAIN_WAIT := 1.0
const GAIN_MOVE := 0.5
const DISABLED := Color8(0x50, 0x50, 0x50)
const FOCUSABLE := [ScreenData.Type.BUTTON, ScreenData.Type.SELECTION_BOX, ScreenData.Type.SLIDER,
		ScreenData.Type.TEXT_BOX]
const PERCENT := Vector2i(0, 100)
const POINTABLE := [ScreenData.Type.GRID_BOX, ScreenData.Type.STATIC_ART]

enum Nav { LEFT, RIGHT, UP, DOWN }

var layout: ScreenData
var state := State.OPENING
var focus: ScreenData.Element
var disabled: Dictionary = {}  # nome -> true
var hidden_elements: Dictionary = {}  # nome -> true
var texts: Dictionary = {}  # nome -> texto que substitui o original
var tints: Dictionary = {}  # nome -> cor
var scales: Dictionary = {}  # nome -> ampliacao do texto
var textures: Dictionary = {}  # nome -> caminho ou Texture2D
var values: Dictionary = {}  # slider: numero; caixa de selecao: indice; caixa de texto: texto
var ranges: Dictionary = {}  # slider -> Vector2i(menor, maior); sem entrada, 0 a 100
var typing := ""  # caixa de texto que esta recebendo letras
var options: Dictionary = {}  # caixa de selecao -> PackedStringArray
var grid_selected := 0
var list: ListContent  # conteudo do elemento LIST_BOX
var inserts: Dictionary = {}  # nome -> no que ocupa o lugar do elemento (replay, personagem)
var cells: Array[Node2D] = []  # desenho de cada celula da grade

## So redesenha quando algo muda. Para telas simples: quem mexer num elemento depois de aberta
## (posicao, tamanho) precisa chamar queue_redraw().
var rests := false

var _ctx: UIContext
var _drawn := 0  # resumo do que foi desenhado por ultimo
var _sliding_text := false
var _by_name: Dictionary = {}
var _by_id: Dictionary = {}
var _hit: Dictionary = {}  # nome -> Rect2 na tela
var _time := 0.0
var _clock := 0.0
var _hold_steps := 0
var _hud: RefCounted  # NativeHud, quando a tela e desenhada em C++
var _hud_device := -1
var _bars: Dictionary = {}  # barra -> [valor mostrado, tempo do ganho]


func _init(ctx: UIContext, screen_layout: ScreenData) -> void:
	_ctx = ctx
	layout = screen_layout
	name = layout.name
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_register(layout.root)


## Passa a desenhar em C++, se a biblioteca estiver ligada e a tela for simples como o HUD da
## partida: um painel com retangulos, textos e barras, sem animacao nem foco. Chamar antes de mostrar.
func use_native() -> void:
	if not Native.enabled or not layout.anims_in.is_empty() or not layout.anims_out.is_empty() \
			or layout.root.type != ScreenData.Type.PANEL:
		return
	var hud := Native.create(&"NativeHud")
	if hud == null:
		return
	for e in layout.root.children:
		var rect := Rect2((layout.root.rect.position.floor() + e.rect.position).floor(), e.rect.size)
		match e.type:
			ScreenData.Type.STATIC_TEXT:
				hud.add_text(e.name, rect, e.color, _ctx.loc.text(e.text_id), e.align)
			ScreenData.Type.PROGRESS_BAR:
				hud.add_bar(e.name, rect, e.color)
				_bars[e.name] = [0.0, 0.0]
			ScreenData.Type.STATIC_ART when e.texture.is_empty() and e.rect.size.x < SIZE.x:
				hud.add_rect(e.name, rect, e.color)
			_:
				_bars.clear()
				return
	_hud = hud


func is_native() -> bool:
	return _hud != null


func element(element_name: String) -> ScreenData.Element:
	return _by_name.get(element_name)


## Poe um no no lugar do elemento; ele acompanha as animacoes da tela.
func insert(element_name: String, node: CanvasItem) -> void:
	if inserts.has(element_name):
		inserts[element_name].queue_free()
	inserts[element_name] = node
	node.modulate.a = 0.0
	add_child(node)


func set_cells(new_cells: Array[Node2D]) -> void:
	for cell in cells:
		cell.queue_free()
	cells = new_cells
	for cell in cells:
		add_child(cell)


## Celula da grade neste ponto, ou -1.
func cell_at(grid_name: String, pos: Vector2) -> int:
	var e := element(grid_name)
	var rect: Rect2 = _hit.get(grid_name, Rect2())
	if not rect.has_point(pos):
		return -1
	var cell := Vector2i((pos - rect.position) / (rect.size / Vector2(e.grid)))
	return cell.y * e.grid.x + cell.x


## O elemento desenhado neste ponto?
func is_over(element_name: String, pos: Vector2) -> bool:
	return (_hit.get(element_name, Rect2()) as Rect2).has_point(pos)


## Acrescenta um elemento que a tela original nao tem.
func add_element(parent_name: String, e: ScreenData.Element) -> void:
	element(parent_name).children.append(e)
	_register(e)


## Tira botoes do menu: os debaixo sobem para o lugar deles e os numeros continuam em ordem.
## Devolve quantos pixels o menu encolheu.
func remove_buttons(names: Array[String]) -> float:
	var parent := _parent_of(layout.root, names[0])
	var column: Array[ScreenData.Element] = parent.children.filter(
			func(e: ScreenData.Element) -> bool: return e.type == ScreenData.Type.BUTTON)
	column.sort_custom(func(a: ScreenData.Element, b: ScreenData.Element) -> bool:
		return a.rect.position.y < b.rect.position.y)
	var tops := column.map(func(e: ScreenData.Element) -> float: return e.rect.position.y)
	var gone := {}
	for button in names:
		gone[element(button).id] = element(button)
	for e in column:
		for way in e.nav.size():
			while gone.has(e.nav[way]):
				e.nav[way] = (gone[e.nav[way]] as ScreenData.Element).nav[way]
	var row := 0
	for e in column:
		if gone.has(e.id):
			parent.children.erase(e)
			_by_name.erase(e.name)
			_by_id.erase(e.id)
			continue
		e.rect.position.y = tops[row]
		row += 1
		e.number = row
	return tops[-1] - tops[row - 1]


func _parent_of(e: ScreenData.Element, child_name: String) -> ScreenData.Element:
	for child in e.children:
		if child.name == child_name:
			return e
		var found := _parent_of(child, child_name)
		if found != null:
			return found
	return null


func set_focus(element_name: String) -> void:
	var e := element(element_name)
	if e != null and _can_focus(e):
		focus = e


func focus_first_button() -> void:
	for e: ScreenData.Element in _by_name.values():
		if e.type == ScreenData.Type.BUTTON:
			focus = e
			return


func focus_name() -> String:
	return focus.name if focus != null else ""


## Volta a entrar depois de fechada, para telas que ficam guardadas.
func reopen() -> void:
	if state == State.CLOSING or state == State.CLOSED:
		state = State.OPENING
		_time = 0.0


func close() -> void:
	if state != State.CLOSING and state != State.CLOSED:
		state = State.CLOSING
		_time = 0.0


## Anda na direcao pedida, pulando elementos desativados. Devolve true se algo mudou.
func navigate(nav: Nav, held := false) -> bool:
	_hold_steps = _hold_steps + 1 if held else 0
	if focus == null:
		return false
	if nav == Nav.LEFT or nav == Nav.RIGHT:
		var step := -1 if nav == Nav.LEFT else 1
		if focus.type == ScreenData.Type.SLIDER:
			var old: int = values.get(focus.name, 0)
			var limits: Vector2i = ranges.get(focus.name, PERCENT)
			values[focus.name] = clampi(old + step * int(1.0 + _hold_steps / 3.0), limits.x, limits.y)
			value_changed.emit(focus.name)
			return values[focus.name] != old
		if focus.type == ScreenData.Type.SELECTION_BOX:
			return _cycle(focus, step)
	var target: ScreenData.Element = _by_id.get(focus.nav[nav])
	for i in _by_id.size():
		if target == null or _can_focus(target):
			break
		target = _by_id.get(target.nav[nav])
	if target == null or target == focus or not _can_focus(target):
		return false
	focus = target
	_clock = 0.0
	focus_moved.emit()
	return true


func activate() -> void:
	if state == State.OPEN and focus != null and focus.type in [ScreenData.Type.BUTTON, ScreenData.Type.TEXT_BOX]:
		activated.emit(focus.name)


## Mouse e toque. Devolve true se a tela usou o evento.
func pointer(pos: Vector2, pressed := false) -> bool:
	if state != State.OPEN:
		return false
	for element_name: String in _hit:
		var e := element(element_name)
		var rect: Rect2 = _hit[element_name]
		if not rect.has_point(pos) or not _can_focus(e):
			continue
		if focus != e:
			focus = e
			_clock = 0.0
			focus_moved.emit()
		if pressed:
			match e.type:
				ScreenData.Type.BUTTON, ScreenData.Type.TEXT_BOX:
					activated.emit(e.name)
				ScreenData.Type.SELECTION_BOX:
					_cycle(e, -1 if pos.x < rect.get_center().x else 1)
		return true
	return false


## Segura o slider que estiver neste ponto; enquanto durar, chamar drag_slider().
func grab_slider(pos: Vector2) -> bool:
	if not pointer(pos) or focus.type != ScreenData.Type.SLIDER or not (_hit[focus.name] as Rect2).has_point(pos):
		return false
	drag_slider(pos)
	return true


func drag_slider(pos: Vector2) -> void:
	_drag_slider(pos)


func _process(delta: float) -> void:
	if rests and (state == State.CLOSED or not is_visible_in_tree()):
		return
	_time += delta
	_clock += delta
	if list != null:
		list.process(delta)
	for bar: String in _bars:
		_bars[bar] = _advance_bar(_bars[bar], values.get(bar, 0.0), delta)
	if state == State.OPENING and _time >= _length(layout.anims_in, false):
		state = State.OPEN
	elif state == State.CLOSING and _time >= _length(layout.anims_out, true):
		state = State.CLOSED
		closed.emit()
	if not rests or _needs_redraw():
		queue_redraw()


func _needs_redraw() -> bool:
	var now := [state, focus_name(), KeyArt.device, disabled, hidden_elements, texts, tints, scales, textures,
			values, options].hash()
	var changed := now != _drawn
	_drawn = now
	return changed or _sliding_text or state != State.OPEN and state != State.CLOSED \
			or list != null or not inserts.is_empty() or not _bars.is_empty()


func _draw() -> void:
	if _hud != null:
		_draw_native()
		return
	_hit.clear()
	_sliding_text = false
	for insert: CanvasItem in inserts.values():
		insert.modulate.a = 0.0  # ate o elemento dele ser desenhado
	_draw_element(layout.root, Vector2.ZERO, 1.0)


func _draw_native() -> void:
	var font := _ctx.loc.large_font
	if _hud_device != KeyArt.device:
		_hud_device = KeyArt.device
		_hud.set_font(font.native_table(), font.pages(), font.line_height, font.spacing)
	_hud.draw(get_canvas_item(), texts, tints, scales, hidden_elements, values, _bars)


func _register(e: ScreenData.Element) -> void:
	_by_name[e.name] = e
	if e.type in FOCUSABLE:
		_by_id[e.id] = e
	for child in e.children:
		_register(child)


func _can_focus(e: ScreenData.Element) -> bool:
	return e.type in FOCUSABLE and not disabled.has(e.name) and not hidden_elements.has(e.name)


func _cycle(e: ScreenData.Element, step: int) -> bool:
	var count: int = options.get(e.name, []).size()
	if count == 0:
		return false
	var old: int = values.get(e.name, 0)
	values[e.name] = posmod(old + step, count)
	value_changed.emit(e.name)
	return values[e.name] != old


func _drag_slider(pos: Vector2) -> void:
	var rect: Rect2 = _hit[focus.name]
	var limits: Vector2i = ranges.get(focus.name, PERCENT)
	var part := clampf((pos.x - rect.position.x - 31.0) / (rect.size.x - 62.0), 0.0, 1.0)
	values[focus.name] = roundi(lerpf(limits.x, limits.y, part))
	value_changed.emit(focus.name)


func _length(anims: Dictionary, out: bool) -> float:
	var longest := 0.0
	for element_name: String in anims:
		var e := element(element_name)
		if e != null:
			longest = maxf(longest, (e.delay_out if out else e.delay_in) + UIAnimation.DURATION)
	return longest


func _draw_element(e: ScreenData.Element, origin: Vector2, alpha: float) -> void:
	if hidden_elements.has(e.name):
		return
	var closing := state == State.CLOSING or state == State.CLOSED
	var anim: String = (layout.anims_out if closing else layout.anims_in).get(e.name, "")
	if not anim.is_empty():
		var sampled := UIAnimation.sample(anim,
				(_time - (e.delay_out if closing else e.delay_in)) / UIAnimation.DURATION)
		origin += sampled[0]
		alpha *= sampled[1]
	if alpha <= 0.0:
		return
	var rect := Rect2((origin + e.rect.position).floor(), e.rect.size)
	if e.type in FOCUSABLE or e.type in POINTABLE:
		_hit[e.name] = rect
	if inserts.has(e.name):
		inserts[e.name].position = rect.position
		inserts[e.name].modulate.a = alpha
	match e.type:
		ScreenData.Type.PANEL:
			for child in e.children:
				_draw_element(child, rect.position, alpha)
		ScreenData.Type.BUTTON:
			_draw_button(e, rect, alpha)
		ScreenData.Type.STATIC_TEXT:
			_draw_text(e, rect, alpha)
		ScreenData.Type.STATIC_ART:
			_draw_art(e, rect, alpha)
		ScreenData.Type.TITLED_PANEL:
			_draw_panel(e, rect, alpha)
		ScreenData.Type.SELECTION_BOX:
			_draw_selection_box(e, rect, alpha)
		ScreenData.Type.SLIDER:
			_draw_slider(e, rect, alpha)
		ScreenData.Type.TEXT_BOX:
			_draw_text_box(e, rect, alpha)
		ScreenData.Type.GRID_BOX:
			_draw_grid(e, rect, alpha)
		ScreenData.Type.LIST_BOX:
			if list != null:
				list.draw(self, rect, alpha)
		ScreenData.Type.PROGRESS_BAR:
			_draw_bar(e, rect, alpha)
		ScreenData.Type.REPLAY_BOX:
			pass  # quem desenha e o ReplayView posto em `inserts`


## (0x821DDF10)
func _draw_grid(e: ScreenData.Element, rect: Rect2, alpha: float) -> void:
	var cell := rect.size / Vector2(e.grid)
	draw_rect(rect, Color(LIGHT, alpha))
	for x in e.grid.x + 1:
		draw_rect(Rect2((rect.position + Vector2(x * cell.x, 0)).floor(), Vector2(1, rect.size.y)), Color(BODY, alpha))
	for y in e.grid.y + 1:
		draw_rect(Rect2((rect.position + Vector2(0, y * cell.y)).floor(), Vector2(rect.size.x, 1)), Color(BODY, alpha))
	var chosen := Vector2(grid_selected % e.grid.x, floori(float(grid_selected) / e.grid.x))
	draw_rect(Rect2(rect.position + chosen * cell, cell), Color(FOCUS, alpha))
	for i in cells.size():
		cells[i].position = rect.position + Vector2(i % e.grid.x, floori(float(i) / e.grid.x)) * cell
		cells[i].modulate.a = alpha


## O que a barra ganha espera um segundo em amarelo vivo e depois e alcancado (0x8220DA68).
func _advance_bar(bar: Array, value: float, delta: float) -> Array:
	if bar[0] >= value:
		return [value, bar[1]]
	var time: float = bar[1] + delta
	return [value, 0.0] if time >= GAIN_WAIT + GAIN_MOVE else [bar[0], time]


func _draw_bar(e: ScreenData.Element, rect: Rect2, alpha: float) -> void:
	var value: float = values.get(e.name, 0.0)
	if not _bars.has(e.name):
		_bars[e.name] = [0.0, 0.0]
	var bar: Array = _bars[e.name]
	var shown := minf(lerpf(bar[0], value, clampf((bar[1] - GAIN_WAIT) / GAIN_MOVE, 0.0, 1.0)), value)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * value, rect.size.y)), Color(GAIN, alpha))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * shown, rect.size.y)),
			Color(e.color, e.color.a * alpha))


func _text_of(e: ScreenData.Element) -> String:
	return texts.get(e.name, _ctx.loc.text(e.text_id))


func _draw_text(e: ScreenData.Element, rect: Rect2, alpha: float) -> void:
	var color: Color = tints.get(e.name, e.color)
	color.a *= alpha
	var text_scale: float = scales.get(e.name, 1.0)
	draw_set_transform(rect.position, 0, Vector2.ONE * text_scale)
	_ctx.loc.large_font.draw(self, _text_of(e), Rect2(Vector2.ZERO, rect.size / text_scale), color,
			e.align % 3, floori(e.align / 3.0), e.rect.size.x)
	draw_set_transform(Vector2.ZERO)


func _draw_art(e: ScreenData.Element, rect: Rect2, alpha: float) -> void:
	var color: Color = tints.get(e.name, e.color)
	color.a *= alpha
	var source: Variant = textures.get(e.name, e.texture)
	if source is String and source.is_empty():
		if e.rect.size.x >= SIZE.x:  # em telas mais largas que 16:9, cobre as laterais
			rect = rect.grow_individual(SIZE.x, SIZE.y if e.rect.size.y >= SIZE.y else 0.0, SIZE.x,
					SIZE.y)
		draw_rect(rect, color)
		return
	var tex: Texture2D = _ctx.texture(source) if source is String else source
	if tex == null:
		return
	if source is String and source.begins_with("res://"):
		rect = KeyArt.fit(tex, rect)
	var region := Rect2(Vector2.ZERO, tex.get_size())
	if e.flip_h:
		draw_set_transform(Vector2(rect.position.x + rect.end.x, 0), 0, Vector2(-1, 1))
	draw_texture_rect_region(tex, rect, region, color)
	if e.flip_h:
		draw_set_transform(Vector2.ZERO)


func _uv_rect(tex: Texture2D, dest: Rect2, uv0: Vector2, uv1: Vector2, color: Color) -> void:
	var size := tex.get_size()
	draw_texture_rect_region(tex, dest, Rect2(uv0 * size, (uv1 - uv0) * size), color)


func _draw_button(e: ScreenData.Element, rect: Rect2, alpha: float) -> void:
	var tint := Color(DISABLED if disabled.has(e.name) else Color.WHITE, alpha)
	var focused := e == focus
	var v := 0.5 if focused else 0.0
	var text_color := (BUTTON_TEXT_FOCUS if focused else BUTTON_TEXT) * tint
	var texture := _ctx.texture(UIContext.DIR + "ButtonTexture.png")
	if e.style == 2:
		_draw_column_button(e, rect, tint, focused)
		return
	_uv_rect(texture, Rect2(rect.position, Vector2(rect.size.x - 64, 64)),
			Vector2(0.00390625, v + 0.00390625), Vector2(0.49609375, v + 0.49609375), tint)
	_uv_rect(texture, Rect2(rect.end.x - 64, rect.position.y, 64, 64),
			Vector2(0.50390625, v + 0.00390625), Vector2(0.99609375, v + 0.49609375), tint)
	var font := _ctx.loc.large_font
	var text := _text_of(e)
	if e.style == 0:
		font.draw(self, text, Rect2(rect.position + Vector2(11, 10), Vector2.ZERO), text_color)
		return
	var cell := Vector2(e.icon % 10, floori(e.icon / 10.0))
	const CELL := Vector2(0.091796875, 0.0625)
	_uv_rect(_ctx.texture(UIContext.DIR + "ButtonIcons.png"),
			Rect2(rect.position + Vector2(4, 11), Vector2(46, 31)), cell * CELL + Vector2(0, v),
			(cell + Vector2.ONE) * CELL - Vector2.ONE * 0.001953125 + Vector2(0, v), tint)
	_ctx.loc.small_font.draw(self, ".%02d" % e.number,
			Rect2(rect.position + Vector2(48, 8), Vector2.ZERO),
			(BUTTON_TEXT_FOCUS if focused else NUMBER) * tint)
	_draw_fitted(text, rect.position.x + 83, rect.end.x - 50, rect.position.y + 10, 24, 5,
			text_color, focused)


## Texto que nao cabe: com foco ele desliza de um lado a outro; sem foco termina em "...".
func _draw_fitted(text: String, left: float, right: float, y: float, dots: float, gap: float,
		color: Color, focused: bool) -> void:
	var font := _ctx.loc.large_font
	var width := font.measure(text).x
	var shift := 0.0
	if width > right - left:
		if focused:
			_sliding_text = true
			right -= 5
			var overflow := width - (right - left)
			var speed := 2.0 if overflow < 50.0 else 1.0
			shift = (cos(_clock * speed) - 1.0) * overflow * 0.5
		else:
			right -= dots
			font.draw(self, "...", Rect2(right + gap, y, 0, 0), color)
	font.draw(self, text, Rect2(left + shift, y, 0, 0), color, 0, 0, BitmapFont.NO_WRAP,
			Vector2(left - 5, right + 5))


func _draw_column_button(e: ScreenData.Element, rect: Rect2, tint: Color, focused: bool) -> void:
	var tex := _ctx.texture(UIContext.DIR + "EpisodeColumnIcon.png")
	var u := 0.5 if focused else 0.0
	_uv_rect(tex, Rect2(rect.position, Vector2(55, 38)), Vector2(u, 0), Vector2(u + 0.5, 1), tint)
	_ctx.loc.large_font.draw(self, ".%02d" % e.number,
			Rect2(rect.position + Vector2(4, 4), Vector2.ZERO),
			(NUMBER if focused else BUTTON_TEXT) * tint)


func _draw_panel(e: ScreenData.Element, rect: Rect2, alpha: float) -> void:
	draw_titled_panel(rect, _text_of(e), Color(1, 1, 1, alpha))


func draw_titled_panel(rect: Rect2, title: String, tint: Color) -> void:
	var dark := DARK * tint
	draw_rect(Rect2(rect.position, rect.size - Vector2(32, 0)), dark)
	draw_rect(Rect2(rect.end.x - 32, rect.position.y + 31, 32, rect.size.y - 31), dark)
	draw_rect(Rect2(rect.position + Vector2(5, 37), rect.size - Vector2(10, 42)), BODY * tint)
	var top := _ctx.texture(UIContext.DIR + "PanelTop.png")
	_uv_rect(top, Rect2(rect.position, Vector2(32, 32)), Vector2.ZERO, Vector2(0.125, 1), tint)
	_uv_rect(top, Rect2(rect.end.x - 221, rect.position.y, 224, 32), Vector2(0.125, 0),
			Vector2.ONE, tint)
	_ctx.loc.large_font.draw(self, title, Rect2(rect.position + Vector2(41, 4), Vector2.ZERO),
			Color(LIGHT, tint.a))


func _draw_selection_box(e: ScreenData.Element, rect: Rect2, alpha: float) -> void:
	var focused := e == focus
	var is_disabled := disabled.has(e.name)
	var tint := Color(DISABLED if is_disabled else Color.WHITE, alpha)
	draw_rect(rect, (FOCUS if focused else DARK) * tint)
	var arrow := _ctx.texture("Textures/UI/SelectionBoxArrow.png")
	if arrow != null and not is_disabled:
		var y := rect.get_center().y - 10
		draw_texture_rect(arrow, Rect2(rect.position.x + 5, y, 20, 20), false, tint)
		draw_set_transform(Vector2(rect.end.x - 5, y), 0, Vector2(-1, 1))
		draw_texture_rect(arrow, Rect2(0, 0, 20, 20), false, tint)
		draw_set_transform(Vector2.ZERO)
	var list: Array = options.get(e.name, [])
	if list.is_empty():
		return
	var text: String = list[clampi(values.get(e.name, 0), 0, list.size() - 1)]
	var inner := rect.grow_individual(-25, 0, -25, 0)
	var font := _ctx.loc.large_font
	if font.measure(text).x <= inner.size.x:
		font.draw(self, text, inner, BODY * tint, 1, 1)
	else:
		_draw_fitted(text, inner.position.x, inner.end.x, rect.get_center().y - 12, 28, 8, BODY * tint,
				focused)


func _draw_slider(e: ScreenData.Element, rect: Rect2, alpha: float) -> void:
	var color := Color(FOCUS if e == focus else LIGHT, alpha)
	draw_rect(rect, Color(DARK, alpha))
	var value: int = values.get(e.name, 0)
	var limits: Vector2i = ranges.get(e.name, PERCENT)
	var fill := Rect2(rect.position + Vector2(3, 3),
			Vector2(floorf(inverse_lerp(limits.x, limits.y, value) * (rect.size.x - 62)), rect.size.y - 6))
	draw_rect(fill, color)
	var knob := Rect2(fill.end.x + 3, fill.position.y, 50, fill.size.y)
	draw_rect(knob, color)
	_ctx.loc.large_font.draw(self, str(value), knob, Color(BODY, alpha), 1, 1)


func _draw_text_box(e: ScreenData.Element, rect: Rect2, alpha: float) -> void:
	draw_rect(rect, Color(DARK, alpha))
	draw_rect(rect.grow(-3), Color(FOCUS if e == focus else LIGHT, alpha))
	var font := _ctx.loc.large_font
	var text: String = values.get(e.name, "")
	var inner := rect.grow_individual(-10, 0, -14, 0)
	var width := font.measure(text).x
	var y := rect.get_center().y - 12
	# texto comprido: o fim fica a vista, que e onde se escreve
	var x := minf(inner.position.x, inner.end.x - width)
	font.draw(self, text, Rect2(x, y, 0, 0), Color(BODY, alpha), 0, 0, BitmapFont.NO_WRAP,
			Vector2(inner.position.x, inner.end.x))
	if typing == e.name and fmod(_clock, 1.0) < 0.5:
		draw_rect(Rect2(x + width + 2, rect.position.y + 8, 3, rect.size.y - 16), Color(BODY, alpha))
