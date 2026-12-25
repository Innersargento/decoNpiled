class_name EpisodeList
extends ListContent
## Lista de episodios de SelectChapterScreen. Medidas de 0x8217A300, tempos de 0x82214E60 e
## rolagem de 0x82209C70: o episodio atual fica sempre na terceira posicao.

const ROW := 80.0
const ART := Rect2(0, 10, 0, 70)  # a largura e a da lista
const GROW := Vector2(208, 140)
const THUMB := Vector2(190, 142)
const THUMB_TOP := 60.0
const EXPAND_TIME := 0.3
const THUMB_INTERVAL := 1.0 / 60.0  # aberto o painel, as miniaturas surgem uma a uma (0x82179B08)
const THUMB_EMPTY := Color8(0xD1, 0xCD, 0xCD)
const ROWS_ABOVE := 2
const SCROLL_PART := 0.1  # da distancia que falta, a cada passo de 1/60 s
const SCROLL_MIN := 5.0
const CHOSEN_BORDER := 5.0

var rows: Array[Campaign.Episode] = []
var selected := 0
var chosen_level := -1  # no editor se escolhe tambem a fase
var covered_level := -1  # fase cuja miniatura esta fora do lugar, na transicao

var _ctx: UIContext
var _campaign: Campaign
var _expansion: PackedFloat32Array
var _open_for := 0.0  # segundos desde que o painel atual terminou de abrir
var _scroll := 0.0
var _hit: Array[Rect2] = []  # vazio nas linhas que nao aparecem
var _levels: Dictionary = {}  # caminho/indice -> [LevelData, ArrayMesh]
var _atlas: Texture2D


func _init(ctx: UIContext, campaign: Campaign) -> void:
	_ctx = ctx
	_campaign = campaign
	_atlas = ctx.texture("Textures/TileTexture.dds")


func show_rows(new_rows: Array[Campaign.Episode], index := 0) -> void:
	rows = new_rows
	_expansion.resize(rows.size())
	_expansion.fill(0.0)
	select(clampi(index, 0, maxi(rows.size() - 1, 0)))


func select(index: int) -> void:
	selected = index
	_open_for = 0.0


## Leva a lista direto ao lugar, sem rolar.
func jump() -> void:
	_scroll = _scroll_target()


## Verdadeiro quando nada mais se move.
func settled() -> bool:
	return rows.is_empty() or _expansion[selected] == 1.0 and _scroll == _scroll_target()


## Onde a fase aparece dentro da miniatura, com a lista parada.
func level_rect(index: int, level_size: Vector2, list_rect: Rect2) -> Rect2:
	var top := list_rect.position.y + ROWS_ABOVE * ROW
	var art := Rect2(list_rect.position.x - GROW.x * 0.5, top + ART.position.y,
			list_rect.size.x + GROW.x, ART.size.y + GROW.y)
	return _fit_level(_thumb_rect(art, index), level_size)


func current() -> Campaign.Episode:
	return rows[selected]


## Miniatura do episodio aberto neste ponto, ou -1.
func level_at(pos: Vector2) -> int:
	if selected < _hit.size():
		for i in Campaign.LEVELS:
			if _thumb_rect(_hit[selected], i).has_point(pos):
				return i
	return -1


func load_level(episode: Campaign.Episode, index: int) -> LevelData:
	var key := "%s/%d" % [episode.path, index]
	if not _levels.has(key):
		var data := _campaign.load_level(episode, index)
		_levels[key] = [data, LevelView.build_mesh(data) if data != null else null]
	return _levels[key][0]


func row_at(pos: Vector2) -> int:
	for i in _hit.size():
		if _hit[i].has_point(pos):
			return i
	return -1


func process(delta: float) -> void:
	for i in rows.size():
		_expansion[i] = move_toward(_expansion[i], 1.0 if i == selected else 0.0, delta / EXPAND_TIME)
	if not rows.is_empty() and _expansion[selected] == 1.0:
		_open_for += delta
	var target := _scroll_target()
	_scroll = move_toward(_scroll, target, maxf(absf(target - _scroll) * SCROLL_PART, SCROLL_MIN) * delta * 60.0)


func _scroll_target() -> float:
	return (selected - ROWS_ABOVE) * ROW


func draw(canvas: UIScreen, rect: Rect2, alpha: float) -> void:
	_hit.clear()
	var next := rect.position.y - _scroll
	for i in rows.size():
		var grow := GROW * _expansion[i]
		var y := next
		next += ROW + grow.y
		if y < rect.position.y or next >= rect.end.y:  # so linhas inteiras
			_hit.append(Rect2())
			continue
		var art := Rect2(rect.position.x - grow.x * 0.5, y + ART.position.y, rect.size.x + grow.x,
				ART.size.y + grow.y)
		_hit.append(art)
		_draw_row(canvas, rows[i], art, i == selected, alpha)


func _draw_row(canvas: UIScreen, episode: Campaign.Episode, art: Rect2, is_selected: bool, alpha: float) -> void:
	var unlocked := _campaign.is_unlocked(episode)
	canvas.draw_titled_panel(art, episode.name if unlocked else _ctx.loc.text(1108),
			Color(1, 1, 1, alpha))
	var best := _campaign.best_time(episode)
	if best >= 0.0:
		_ctx.loc.large_font.draw(canvas, _ctx.loc.text(1054) % best,
				Rect2(art.position.x + 280, art.position.y + 4, art.size.x - 340, 0),
				Color(UIScreen.LIGHT, alpha), 2)
	if not is_selected:
		return
	for i in Campaign.LEVELS:
		if _open_for > i * THUMB_INTERVAL and i != covered_level:
			_draw_thumb(canvas, episode, i, _thumb_rect(art, i), alpha)


func _thumb_rect(art: Rect2, index: int) -> Rect2:
	var gap := (art.size.x - 30.0 - THUMB.x * Campaign.LEVELS) / (Campaign.LEVELS + 1)
	return Rect2(Vector2(art.position.x + 15.0 + gap + (THUMB.x + gap) * index,
			art.position.y - ART.position.y + THUMB_TOP), THUMB)


func _fit_level(rect: Rect2, size: Vector2) -> Rect2:
	var fitted := size * minf(rect.size.x / size.x, rect.size.y / size.y)
	return Rect2(rect.position + (rect.size - fitted) * 0.5, fitted)


func _draw_thumb(canvas: UIScreen, episode: Campaign.Episode, index: int, rect: Rect2, alpha: float) -> void:
	if index == chosen_level:
		canvas.draw_rect(rect.grow(CHOSEN_BORDER), Color(UIScreen.FOCUS, alpha))
	var level := load_level(episode, index)
	if level == null:  # so nos episodios do jogador
		canvas.draw_rect(rect, Color(UIScreen.DARK, alpha))
		return
	var size := Vector2(level.width, level.height)
	var inner := _fit_level(rect, size)
	var unit := inner.size.x / size.x
	canvas.draw_rect(rect, Color(LevelView.COLOR_OUTSIDE, alpha))
	canvas.draw_rect(inner, Color(THUMB_EMPTY, alpha))
	var matrix := Transform2D(0.0, Vector2(unit, -unit), 0.0, inner.position + Vector2(0.0, inner.size.y))
	canvas.draw_mesh(_levels["%s/%d" % [episode.path, index]][1], _atlas, matrix, Color(LevelView.COLOR_OUTSIDE, alpha))
