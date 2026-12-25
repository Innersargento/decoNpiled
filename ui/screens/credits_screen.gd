class_name CreditsScreen
extends ScreenController

const ROW := 30.0
const SPEED := 40.0
const ROWS := 13
const LOGO_TIME := 8.0
const FIRST := 601  # ids das linhas nos textos
const LAST := 699

var _offset := ROW
var _line := 0
var _logo_time := 0.0


## Rolagem de 40 px/s; a primeira e a ultima linha esmaecem. No fim, os logos por 8 s.
func process(delta: float) -> void:
	if _line > LAST - FIRST + ROWS:
		_logo_time += delta
		var alpha := minf(_logo_time, LOGO_TIME - _logo_time)
		for art in ["StaticArtTelefilm1", "StaticArtTelefilm2"]:
			screen.hidden_elements.erase(art)
			screen.tints[art] = Color(1, 1, 1, clampf(alpha, 0, 1))
		if _logo_time > LOGO_TIME:
			for i in 2:
				screen.hidden_elements["StaticArtTelefilm%d" % (i + 1)] = true
			_logo_time = 0.0
			_line = 0
		return
	_offset -= SPEED * delta
	while _offset < 0.0:
		_offset += ROW
		_line += 1
	for i in ROWS:
		var row := screen.element("PanelCredits").children[i]
		var id := FIRST + _line + i - ROWS
		row.rect.position.y = i * ROW + _offset
		screen.texts[row.name] = _text(id) if id >= FIRST and id <= LAST else ""
		var alpha := 1.0
		if i == 0:
			alpha = _offset / ROW
		elif i == ROWS - 1:
			alpha = 1.0 - _offset / ROW
		screen.tints[row.name] = Color(UIScreen.LIGHT, alpha)


func _setup() -> void:
	for i in 2:
		screen.hidden_elements["StaticArtTelefilm%d" % (i + 1)] = true
	var panel := screen.element("PanelCredits")
	for i in ROWS:
		var row := ScreenData.Element.new()
		row.type = ScreenData.Type.STATIC_TEXT
		row.name = "CreditsRow%d" % i
		row.rect.size = Vector2(panel.rect.size.x, ROW)
		row.align = 4
		panel.children.append(row)
