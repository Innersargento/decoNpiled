class_name CategoryList
extends ListContent
## Linhas de texto com uma barra amarela na escolhida (0x82219330).

const ROW := 40.0
const TEXT_OFFSET := Vector2(16, -4)
const BAR := Color8(0xFF, 0xD0, 0x00)
const TEXT := Color8(0xA0, 0x97, 0x90)
const TEXT_SELECTED := Color8(0x66, 0x5D, 0x58)

var selected := 0
var _ctx: UIContext
var _rows: PackedStringArray
var _rect: Rect2


func _init(ctx: UIContext, rows: PackedStringArray, index: int) -> void:
	_ctx = ctx
	_rows = rows
	selected = index


func row_at(pos: Vector2) -> int:
	var row := floori((pos.y - _rect.position.y) / ROW)
	return row if _rect.has_point(pos) and row < _rows.size() else -1


func draw(canvas: UIScreen, rect: Rect2, alpha: float) -> void:
	_rect = rect
	for i in _rows.size():
		var row := Rect2(rect.position + Vector2(0, i * ROW), Vector2(rect.size.x, ROW))
		if i == selected:
			canvas.draw_rect(row, Color(BAR, alpha))
		row.position += TEXT_OFFSET
		_ctx.loc.large_font.draw(canvas, _rows[i], row, Color(TEXT_SELECTED if i == selected else TEXT, alpha),
				BitmapFont.Align.BEGIN, BitmapFont.Align.CENTER)
