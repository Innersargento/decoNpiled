class_name AchievementsScreen
extends ScreenController
## Lista das conquistas. O original abria a do proprio Xbox 360; esta ocupa o painel dos placares
## (Leaderboards.nscr), que nao sao usados.

const LAYOUT := "Leaderboards"
const UNUSED: Array[String] = ["InfoTxt", "TitleTxt", "ColumnTxt1", "ColumnTxt2", "ColumnTxt3",
	"FilterTxt", "FilterTypeTxt", "DarkenBackground", "PanelEpisodeSelection"]
const LIST := Rect2(145, 82, 1000, 470)


func hint() -> Dictionary:
	return {4: ["B", 22]}


func accept() -> void:
	pass


func _setup() -> void:
	for part in UNUSED:
		screen.hidden_elements[part] = true
	screen.texts["RenderablePanel1"] = _text(1003).to_upper()
	screen.element("BoardList").rect = LIST
	screen.list = AchievementsList.new(app)
	var all := app.achievements
	var done := all.entries.filter(func(e: Achievements.Entry) -> bool: return all.has(e.id)).size()
	screen.texts["CountTxt"] = "%d / %d   %dG" % [done, all.entries.size(), all.points()]
