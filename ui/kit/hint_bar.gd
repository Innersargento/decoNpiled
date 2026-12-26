class_name HintBar
extends RefCounted
## Barra inferior de ajuda (HintScreen.nscr). Colunas alinhadas pela direita, como no original.
## Entrada: { posicao: [tecla, id do texto ou texto pronto, apagado (opcional)] }.

const SLOTS := ["Centre", "TopLeft", "BottomLeft", "TopRight", "BottomRight", "FarTopLeft",
	"FarBottomLeft", "ExtremeTopLeft", "ExtremeBottomLeft"]
const KEYS := {
	"A": "AButton", "B": "BButton", "X": "XButton", "Y": "YButton", "LT": "LTrigger",
	"RT": "RTrigger", "EDIT": "EditItem", "LS": "LStick", "LSLeft": "LStickArrows", "LSUp": "LStickArrowsUpDown",
	"PLACE": "EditorPlace", "ERASE": "EditorErase", "UNDO": "EditorUndo", "TEST": "EditorTest",
	"OBJECTS": "EditorObjects", "OPTIONS": "EditorOptions", "ROTATE": "EditorTurn",
}
## Colunas da direita para a esquerda: posicoes e folga somada a largura do texto.
const COLUMNS := [[3, 4, 46.0], [1, 2, 66.0], [5, 6, 66.0], [7, 8, 66.0]]
const ROW := 34.0
const ART := 36.0
const TOUCH_ROW := 48.0  # maior, para caber o dedo
const TOUCH_ART := 46.0
const DISABLED_ALPHA := 0.4  # o cinza dos botoes desativados some neste fundo

var screen: UIScreen
var _ctx: UIContext
var _shown: Dictionary = {"": ""}
var _device := KeyArt.Device.PAD


func _init(ctx: UIContext) -> void:
	_ctx = ctx
	screen = ctx.open_screen("HintScreen")
	screen.rests = true
	show({})


## Sobe ou desce a barra. O conteudo antigo continua nela enquanto desce.
func set_shown(shown: bool) -> void:
	if shown:
		screen.reopen()
	else:
		screen.close()


func show(entry: Dictionary) -> void:
	if entry == _shown and _device == KeyArt.device:
		return
	_shown = entry
	_device = KeyArt.device
	var touch := _device == KeyArt.Device.TOUCH
	var row := TOUCH_ROW if touch else ROW
	var art_size := Vector2.ONE * (TOUCH_ART if touch else ART)
	for i in SLOTS.size():
		var slot: Array = entry.get(i, ["", -1])
		if touch and str(slot[0]).begins_with("LS"):
			slot = ["", ""]  # no toque, a propria tela se arrasta
		screen.element(SLOTS[i] + "Txt").rect.size.y = row if touch else 32.0
		screen.texts[SLOTS[i] + "Txt"] = slot[1] if slot[1] is String else _ctx.loc.text(slot[1])
		for part: String in ["Txt", "Art"]:
			screen.tints.erase(SLOTS[i] + part)
			if slot.size() > 2 and slot[2]:
				screen.tints[SLOTS[i] + part] = Color(screen.element(SLOTS[i] + part).color, DISABLED_ALPHA)
		screen.hidden_elements.erase(SLOTS[i] + "Art")
		if KEYS.has(slot[0]):
			screen.textures[SLOTS[i] + "Art"] = KeyArt.path(KEYS[slot[0]])
		else:
			screen.hidden_elements[SLOTS[i] + "Art"] = true
	var x := 1216.0
	for column: Array in COLUMNS:
		var width := 0.0
		for i in 2:
			var text: String = screen.texts[SLOTS[column[i]] + "Txt"]
			if not text.is_empty():
				width = maxf(width, _ctx.loc.large_font.measure(text).x + column[2] + (art_size.x - ART))
		x -= width
		for i in 2:
			var slot_name: String = SLOTS[column[i]]
			screen.element(slot_name + "Art").rect.position = Vector2(x + 34 - art_size.x, 2 + row * i)
			screen.element(slot_name + "Art").rect.size = art_size
			screen.element(slot_name + "Txt").rect.position = Vector2(x + 46, 4 + row * i + (row - ROW) * 0.5)
	screen.element("CentreTxt").rect.size = Vector2(x - 170, 90)
	screen.queue_redraw()


## Tecla desenhada no ponto tocado, para que a barra funcione com mouse e toque.
func key_at(pos: Vector2) -> String:
	if screen.state != UIScreen.State.OPEN:
		return ""
	for i: int in _shown:
		var key: String = _shown[i][0]
		if i == 0 or key.is_empty() or (_shown[i].size() > 2 and _shown[i][2]):
			continue
		var panel := screen.element("Panel1").rect.position
		var art := screen.element(SLOTS[i] + "Art").rect
		var text := screen.element(SLOTS[i] + "Txt").rect
		var width: float = _ctx.loc.large_font.measure(screen.texts[SLOTS[i] + "Txt"]).x
		if Rect2(panel + art.position, Vector2(text.position.x + width - art.position.x, art.size.y)).has_point(pos):
			return key
	return ""
