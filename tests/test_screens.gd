extends SceneTree
## Le todas as telas, as fontes e a ajuda originais e confere textos, texturas e navegacao.
## Uso: godot --headless --path godot --script res://tests/test_screens.gd

var _failures := 0


func _init() -> void:
	var data := GameData.new()
	if data.open() != OK:
		printerr("Dados do jogo nao encontrados")
		quit(1)
		return
	var ctx := UIContext.new(data)
	_check(ctx.loc.large_font != null and ctx.loc.small_font != null, "fontes")
	_check(ctx.loc.text(1000) == "SINGLE PLAYER", "texto 1000")
	_check(ctx.help.lookup("MainMenu", "SPBtn").get(0, ["", -1])[1] == 10000, "ajuda do SPBtn")
	var screens := data.list(".nscr")
	var elements := 0
	for path in screens:
		var layout := ScreenData.parse(data.read(path))
		_check(layout != null, path)
		if layout == null:
			continue
		var pending: Array[ScreenData.Element] = [layout.root]
		while not pending.is_empty():
			var e: ScreenData.Element = pending.pop_back()
			elements += 1
			pending.append_array(e.children)
			if e.text_id >= 0 and not ctx.loc.has_text(e.text_id):
				print("aviso: %s/%s usa o texto inexistente %d" % [layout.name, e.name, e.text_id])
			if not e.texture.is_empty() and not data.has(e.texture):
				print("aviso: %s/%s usa a textura inexistente %s" % [layout.name, e.name, e.texture])
	_test_wrap(ctx.loc.large_font)
	_test_navigation(ctx)
	print("%d telas, %d elementos, %d falhas" % [screens.size(), elements, _failures])
	quit(1 if _failures > 0 or screens.is_empty() else 0)


func _test_wrap(font: BitmapFont) -> void:
	var one := font.measure("AAAA BBBB")
	var two := font.measure("AAAA BBBB", one.x - 10)
	_check(two.y == one.y + font.line_height, "quebra de linha")
	_check(two.x < one.x, "largura apos a quebra")
	_check(font.measure("AAAA BBBB ", one.x + 1).y == two.y, "o espaco depois da palavra tambem precisa caber")
	_check(font.measure("AAAAAAAA", font.measure("AAAAA").x).y == two.y, "palavra maior que a linha")


func _test_navigation(ctx: UIContext) -> void:
	var menu := ctx.open_screen("MainMenu")
	menu.set_focus("SPBtn")
	for button in ["MPBtn", "UserContentBtn"]:
		menu.disabled[button] = true
	menu.navigate(UIScreen.Nav.DOWN)
	_check(menu.focus_name() == "LeaderboardBtn", "pular botoes desativados")
	var before := menu.element("QuitBtn").rect.position.y
	var shrink := menu.remove_buttons(["LeaderboardBtn", "AchievementsBtn", "ContentBtn"])
	_check(menu.element("LeaderboardBtn") == null and is_equal_approx(menu.element("QuitBtn").rect.position.y, before - shrink) \
			and menu.element("QuitBtn").number == 5, "tirar botoes")
	menu.set_focus("SPBtn")
	menu.navigate(UIScreen.Nav.DOWN)
	_check(menu.focus_name() == "HelpBtn", "navegar sem os botoes tirados")
	menu.navigate(UIScreen.Nav.UP)
	menu.navigate(UIScreen.Nav.UP)
	_check(menu.focus_name() == "QuitBtn", "dar a volta no menu")
	menu.free()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FALHOU: ", what)
