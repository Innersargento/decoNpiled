class_name InputActions
## Acoes da partida: teclado, direcional e analogico. Os menus usam as acoes ui_* do Godot,
## que de fabrica nao tem os botoes A e B do controle.

const KEYS := {
	"camera_mode": [KEY_C], "game_retry": [KEY_R], "game_replay": [KEY_Y],
	"game_left": [KEY_LEFT, KEY_A], "game_right": [KEY_RIGHT, KEY_D],
	"game_jump": [KEY_SPACE, KEY_Z, KEY_SHIFT, KEY_UP, KEY_W],
	"editor_place": [KEY_ENTER, KEY_SPACE], "editor_erase": [KEY_DELETE, KEY_BACKSPACE], "editor_undo": [KEY_Z],
	"editor_redo": [KEY_X], "editor_test": [KEY_T, KEY_Y], "editor_objects": [KEY_TAB], "editor_options": [KEY_F],
	"editor_turn_left": [KEY_Q], "editor_turn_right": [KEY_E], "editor_step_left": [KEY_LEFT],
	"editor_step_right": [KEY_RIGHT], "editor_step_up": [KEY_UP], "editor_step_down": [KEY_DOWN],
}
const JUMP_BUTTONS := [JOY_BUTTON_A, JOY_BUTTON_B]
const JUMP_TRIGGERS := [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]
const ANY_DEVICE := -1
const BUTTONS := {
	"ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B,
	"game_left": JOY_BUTTON_DPAD_LEFT, "game_right": JOY_BUTTON_DPAD_RIGHT, "camera_mode": JOY_BUTTON_RIGHT_STICK,
	"game_retry": JOY_BUTTON_X, "game_replay": JOY_BUTTON_Y,
	"editor_place": JOY_BUTTON_A, "editor_erase": JOY_BUTTON_B, "editor_undo": JOY_BUTTON_X, "editor_test": JOY_BUTTON_Y,
	"editor_turn_left": JOY_BUTTON_LEFT_SHOULDER, "editor_turn_right": JOY_BUTTON_RIGHT_SHOULDER,
	"editor_step_left": JOY_BUTTON_DPAD_LEFT, "editor_step_right": JOY_BUTTON_DPAD_RIGHT,
	"editor_step_up": JOY_BUTTON_DPAD_UP, "editor_step_down": JOY_BUTTON_DPAD_DOWN,
}
## acao -> [eixo, sentido]
const STICK := {
	"game_left": [JOY_AXIS_LEFT_X, -1.0], "game_right": [JOY_AXIS_LEFT_X, 1.0],
	"camera_left": [JOY_AXIS_RIGHT_X, -1.0], "camera_right": [JOY_AXIS_RIGHT_X, 1.0],
	"camera_up": [JOY_AXIS_RIGHT_Y, -1.0], "camera_down": [JOY_AXIS_RIGHT_Y, 1.0],
	"editor_move_left": [JOY_AXIS_LEFT_X, -1.0], "editor_move_right": [JOY_AXIS_LEFT_X, 1.0],
	"editor_move_up": [JOY_AXIS_LEFT_Y, -1.0], "editor_move_down": [JOY_AXIS_LEFT_Y, 1.0],
	"editor_objects": [JOY_AXIS_TRIGGER_LEFT, 1.0], "editor_options": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
}


static func register() -> void:
	for action: String in KEYS:
		for key: Key in KEYS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			_bind(action, event)
	for action: String in BUTTONS:
		_bind_button(action, BUTTONS[action])
	for button: JoyButton in JUMP_BUTTONS:
		_bind_button("game_jump", button)
	for action: String in STICK:
		_bind_axis(action, STICK[action][0], STICK[action][1])
	for trigger: JoyAxis in JUMP_TRIGGERS:
		_bind_axis("game_jump", trigger, 1.0)


static func _bind_button(action: String, index: JoyButton) -> void:
	var button := InputEventJoypadButton.new()
	button.button_index = index
	button.device = ANY_DEVICE
	_bind(action, button)


static func _bind_axis(action: String, axis: JoyAxis, value: float) -> void:
	var stick := InputEventJoypadMotion.new()
	stick.axis = axis
	stick.device = ANY_DEVICE
	stick.axis_value = value
	_bind(action, stick)


static func _bind(action: String, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		# o proprio analogico da camera ignora movimentos menores que 0,3 (LevelCamera)
		InputMap.add_action(action, 0.1 if action.begins_with("camera_") or action.begins_with("editor_move_") else 0.5)
	if not InputMap.action_has_event(action, event):
		InputMap.action_add_event(action, event)
