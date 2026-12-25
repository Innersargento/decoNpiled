class_name KeyArt
## Desenhos dos botoes conforme o que a pessoa usou por ultimo: os do controle, como no original,
## as teclas de ui/keys (dev/make_key_art.py) ou os botoes de toque de ui/touch/art
## (dev/make_touch_art.py).

enum Device { PAD, KEYBOARD, TOUCH }

const PAD := "Textures/UI/%s.png"
const DIR := "res://ui/keys/"
const TOUCH_DIR := "res://ui/touch/art/"
const EDITOR := {  # comandos do editor que tem tecla propria no teclado
	"EditorPlace": "AButton", "EditorErase": "BButton", "EditorUndo": "XButton", "EditorTest": "YButton",
	"EditorObjects": "LTrigger", "EditorOptions": "RTrigger", "EditorTurn": "RBumper", "EditItem": "YButton",
}
const FOLDERS := {Device.KEYBOARD: DIR, Device.TOUCH: TOUCH_DIR}
const STICK_MOVED := 0.5  # menos que isso pode ser folga do analogico
const SYSTEM_KEYS := [KEY_BACK, KEY_VOLUMEUP, KEY_VOLUMEDOWN, KEY_VOLUMEMUTE]  # nao sao de um teclado

## Nas dicas e nos menus.
const MENU := {
	Device.KEYBOARD: {
		"AButton": "Enter", "BButton": "Esc", "XButton": "R", "YButton": "Y", "LTrigger": "PageUp",
		"RTrigger": "PageDown", "LStick": "Arrows", "LStickArrows": "Arrows", "LStickArrowsUpDown": "ArrowsUpDown",
		"EditorPlace": "Enter", "EditorErase": "Del", "EditorUndo": "Z", "EditorTest": "T", "EditorObjects": "Tab",
		"EditorOptions": "F", "EditorTurn": "E", "EditItem": "Y",
	},
	Device.TOUCH: {
		"AButton": "Ok", "BButton": "Back", "XButton": "Restart", "YButton": "Play", "LTrigger": "Left",
		"RTrigger": "Right", "LStick": "Arrows", "EditItem": "Edit",
	},
}
## Nas partidas gravadas.
const PLAY := {
	Device.KEYBOARD: {
		"AButton": "Space", "AButtonPressed": "SpacePressed", "LStick": "Arrows", "LStickMiddle": "Arrows",
		"LStickLeft": "ArrowsLeft", "LStickRight": "ArrowsRight",
	},
	Device.TOUCH: {
		"AButton": "Jump", "AButtonPressed": "JumpPressed", "LStick": "Arrows", "LStickMiddle": "Arrows",
		"LStickLeft": "ArrowsLeft", "LStickRight": "ArrowsRight",
	},
}
## Botoes escritos no meio dos textos. O analogico direito (0xFF07) nao tem equivalente.
const TEXT := {
	Device.KEYBOARD: {
		0xFF00: "Space", 0xFF01: "Esc", 0xFF02: "R", 0xFF03: "Y", 0xFF04: "PageDown", 0xFF05: "PageUp",
		0xFF06: "Arrows", 0xFF08: "Enter",
	},
	Device.TOUCH: {
		0xFF00: "Jump", 0xFF01: "Back", 0xFF02: "Restart", 0xFF03: "Play", 0xFF04: "Right", 0xFF05: "Left",
		0xFF06: "Arrows", 0xFF08: "Ok",
	},
}

static var device := Device.PAD
static var typing := false  # o teclado do celular tambem manda teclas


## Antes de qualquer comando: toque no celular; no PC, teclado se nao houver controle ligado.
static func detect() -> void:
	if OS.has_feature("mobile"):
		device = Device.TOUCH
	else:
		device = Device.KEYBOARD if Input.get_connected_joypads().is_empty() else Device.PAD


static func notice(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		device = Device.TOUCH
	elif event is InputEventKey and event.pressed and not typing and not event.keycode in SYSTEM_KEYS:
		device = Device.KEYBOARD
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > STICK_MOVED):
		device = Device.PAD


## `button`: nome do desenho original, como "AButton".
static func path(button: String, playing := false) -> String:
	var names: Dictionary = (PLAY if playing else MENU).get(device, {})
	return FOLDERS[device] + names[button] + ".png" if names.has(button) else PAD % EDITOR.get(button, button)


## aparelho -> codigo -> textura
static func text_art() -> Dictionary:
	var art := {}
	for which: Device in TEXT:
		art[which] = {}
		for code: int in TEXT[which]:
			art[which][code] = load(FOLDERS[which] + "text/%s.png" % TEXT[which][code])
	return art


## Um desenho largo passa um pouco do quadrado do botao, para continuar legivel.
static func fit(tex: Texture2D, rect: Rect2) -> Rect2:
	var size := tex.get_size()
	if size.x <= size.y:
		return rect
	var width := rect.size.x * 1.5
	var drawn := Vector2(width, width * size.y / size.x)
	return Rect2((rect.get_center() - drawn * 0.5).floor(), drawn)
