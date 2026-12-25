class_name ImportScreen
extends CanvasLayer
## Primeira abertura: pede a copia XBLA do jogo. Ainda nao ha fontes nem telas do original,
## entao usa as do Godot com as cores dos menus.

signal imported

const TITLE := "decoNpiled"
const HELP := """To play, you need your own copy of N+ from Xbox Live Arcade.
Choose the package file, or a .zip with it inside.
The game files are extracted only once, on this device."""
const WORKING := "Extracting the game files..."
const WIDTH := 860.0

var _status := Label.new()
var _button := Button.new()
var _dialog := FileDialog.new()


func _ready() -> void:
	var back := ColorRect.new()
	back.color = UIScreen.DARK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = WIDTH
	column.add_theme_constant_override("separation", 36)
	center.add_child(column)
	column.add_child(_line(Label.new(), TITLE, 64, UIScreen.FOCUS))
	column.add_child(_line(Label.new(), HELP, 26, UIScreen.LIGHT))
	_button.text = "Choose file"
	_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_button.custom_minimum_size = Vector2(320, 76)
	_button.add_theme_font_size_override("font_size", 30)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = UIScreen.BODY if state == "disabled" else UIScreen.FOCUS
		_button.add_theme_stylebox_override(state, box)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_button.add_theme_color_override(state, UIScreen.DARK)
	_button.pressed.connect(_dialog.popup_centered_ratio.bind(0.8))
	column.add_child(_button)
	column.add_child(_line(_status, "", 26, Color.WHITE))
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.use_native_dialog = true
	_dialog.file_selected.connect(import)
	add_child(_dialog)
	get_window().files_dropped.connect(_on_files_dropped)
	_button.grab_focus()


func import(path: String) -> void:
	if _button.disabled:
		return
	_button.disabled = true
	_status.text = WORKING
	for i in 2:  # para o aviso aparecer antes do trabalho
		await get_tree().process_frame
	_status.text = GameImporter.import_file(path)
	_button.disabled = false
	if _status.text.is_empty():
		imported.emit()
	else:
		_button.grab_focus()


func _on_files_dropped(files: PackedStringArray) -> void:
	import(files[0])


func _line(label: Label, text: String, size: int, color: Color) -> Label:
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
