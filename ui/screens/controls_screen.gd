class_name ControlsScreen
extends InfoScreen
## A figura do controle, como no original, ou a lista dos comandos para quem joga no teclado ou no toque.

## Texto original de cada comando e as teclas dele, na ordem de InputActions.
const ROWS := [
	["MoveTxt", ["Left", "Right", "A", "D"]], ["JumpTxt", ["SpaceKey", "Shift", "Z", "Up", "W"]],
	["RestartTxt", ["R"]], ["PauseTxt", ["Esc"]], ["CameraTxt", ["C"]],
]
## No toque: os mesmos textos e os botoes da tela.
const TOUCH_ROWS := [
	["MoveTxt", ["Left", "Right"]], ["JumpTxt", ["Jump"]], ["RestartTxt", ["Restart"]], ["PauseTxt", ["Pause"]],
	["CameraTxt", ["Camera"]],
]
const PAD_ONLY := ["StaticArt1", "MoveTxt", "JumpTxt", "JumpTxt2", "RestartTxt", "PauseTxt", "CameraTxt"]
const TOP := 105.0
const ROW_HEIGHT := 76.0
const LABEL_END := 350.0
const KEYS_START := 390.0
const KEY_HEIGHT := 48.0
const GAP := 14.0

var _keys := Node2D.new()
var _drawn := KeyArt.Device.PAD


func process(_delta: float) -> void:
	_update()


func hint() -> Dictionary:
	if KeyArt.device == KeyArt.Device.TOUCH:
		return {3: ["EDIT", "Change buttons"], 4: ["B", 22]}
	return super()


func key(pressed: String) -> void:
	if pressed == "EDIT":
		app.edit_touch_buttons()


func _setup() -> void:
	_keys.draw.connect(_draw_keys)
	screen.insert("RenderablePanel1", _keys)
	_update()


func _update() -> void:
	var pad := KeyArt.device == KeyArt.Device.PAD
	_keys.visible = not pad
	if _drawn != KeyArt.device:
		_drawn = KeyArt.device
		_keys.queue_redraw()
	for element_name: String in PAD_ONLY:
		if pad:
			screen.hidden_elements.erase(element_name)
		else:
			screen.hidden_elements[element_name] = true


func _draw_keys() -> void:
	var font := app.ctx.loc.large_font
	var folder: String = KeyArt.FOLDERS.get(KeyArt.device, KeyArt.DIR)
	var rows: Array = TOUCH_ROWS if KeyArt.device == KeyArt.Device.TOUCH else ROWS
	for i in rows.size():
		var label := screen.element(rows[i][0])
		var middle := TOP + i * ROW_HEIGHT
		# o texto da camera explica o analogico entre parenteses
		var text := _text(label.text_id).get_slice("(", 0).strip_edges()
		font.draw(_keys, text, Rect2(LABEL_END - 300, middle - 20, 300, 40), label.color,
				BitmapFont.Align.END, BitmapFont.Align.CENTER)
		var x := KEYS_START
		for key_name: String in rows[i][1]:
			var tex := app.ctx.texture(folder + key_name + ".png")
			var size := tex.get_size() * KEY_HEIGHT / tex.get_height()
			_keys.draw_texture_rect(tex, Rect2(Vector2(x, middle - KEY_HEIGHT * 0.5), size), false)
			x += size.x + GAP
