class_name ResultsList
extends ListContent
## Linha do jogador na tela de resultados. Medidas de 0x8215B788.

const ROW := 50.0
const BACK := Color8(0x40, 0x40, 0x40)
const NAME_X := 10.0
const BEST_X := 600.0

var _ctx: UIContext
var _player: String
var _best: String


func _init(ctx: UIContext, player: String, best: String) -> void:
	_ctx = ctx
	_player = player
	_best = best


func draw(canvas: UIScreen, rect: Rect2, alpha: float) -> void:
	canvas.draw_rect(Rect2(rect.position + Vector2(2, 2), Vector2(rect.size.x - 4, ROW - 4)), Color(BACK, alpha))
	for entry: Array in [[NAME_X, _player], [BEST_X, _best]]:
		_ctx.loc.large_font.draw(canvas, entry[1],
				Rect2(rect.position + Vector2(entry[0], 5), Vector2(rect.size.x - entry[0], ROW - 10)),
				Color(UIScreen.LIGHT, alpha), BitmapFont.Align.BEGIN, BitmapFont.Align.CENTER)
