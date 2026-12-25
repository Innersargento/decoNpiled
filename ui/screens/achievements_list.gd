class_name AchievementsList
extends ListContent
## Duas colunas: desenho, nome, o que fazer e, nas que contam alguma coisa, quanto falta.

const COLUMNS := 2
const ROW := 94.0
const GAP := 6.0
const ART := Rect2(10, 12, 64, 64)
const TEXT_X := 86.0
const LOCKED_ALPHA := 0.35
const TEXT := Color8(0xC8, 0xC0, 0xB9)

var _app: App


func _init(app: App) -> void:
	_app = app


func draw(canvas: UIScreen, rect: Rect2, alpha: float) -> void:
	var entries := _app.achievements.entries
	var size := Vector2((rect.size.x - GAP) / COLUMNS, ROW - GAP)
	var rows := ceili(entries.size() / float(COLUMNS))
	for i in entries.size():
		var at := rect.position + Vector2(i / rows * (size.x + GAP), i % rows * ROW)
		_draw_entry(canvas, entries[i], Rect2(at, size), alpha)


func _draw_entry(canvas: UIScreen, entry: Achievements.Entry, cell: Rect2, alpha: float) -> void:
	var done := _app.achievements.has(entry.id)
	var part := 1.0 if done else LOCKED_ALPHA
	canvas.draw_rect(cell, Color(UIScreen.DARK, alpha * (1.0 if done else 0.5)))
	if done:
		canvas.draw_rect(Rect2(cell.position, Vector2(4, cell.size.y)), Color(UIScreen.FOCUS, alpha))
	var art := _app.ctx.texture(Achievements.ART % entry.id)
	if art != null:
		canvas.draw_texture_rect(art, Rect2(cell.position + ART.position, ART.size), false,
				Color(1, 1, 1, alpha * part))
	var small := _app.ctx.loc.small_font
	var width := cell.size.x - TEXT_X - 12.0
	var line := Rect2(cell.position + Vector2(TEXT_X, 6), Vector2(width, 24))
	_app.ctx.loc.large_font.draw(canvas, entry.name, line, Color(UIScreen.FOCUS if done else UIScreen.LIGHT, alpha))
	small.draw(canvas, "%dG" % entry.points, line, Color(TEXT if done else UIScreen.LIGHT, alpha), BitmapFont.Align.END)
	line.position.y += 32.0
	small.draw(canvas, entry.description, line, Color(TEXT if done else UIScreen.LIGHT, alpha),
			BitmapFont.Align.BEGIN, BitmapFont.Align.BEGIN, width)
	var progress := _app.achievements.progress(entry.id, _app.campaign)
	if not done and not progress.is_empty():
		small.draw(canvas, "%d / %d" % progress, Rect2(line.position, Vector2(width, cell.end.y - line.position.y - 6)),
				Color(UIScreen.LIGHT, alpha), BitmapFont.Align.END, BitmapFont.Align.END)
