class_name UIContext
extends RefCounted
## O que todas as telas compartilham: dados, textos e texturas ja carregadas.

const DIR := "Textures/UserInterface/"

var data: GameData
var loc := Localization.new()
var help: HelpInfo
var _textures: Dictionary = {}
var _characters: Dictionary = {}


func _init(game_data: GameData) -> void:
	data = game_data
	loc.load_language(data, "English")
	loc.large_font.set_device_art(KeyArt.text_art())
	help = HelpInfo.parse(data.read("HelpInfo.txt").get_string_from_ascii())


## Aceita tambem os desenhos do projeto (res://), como as teclas.
func texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path) if path.begins_with("res://") else data.load_texture(path) if data.has(path) else null
	return _textures[path]


func character(path: String) -> Character:
	if not _characters.has(path):
		_characters[path] = Character.parse(data.read(path), texture)
	return _characters[path]


func open_screen(screen_name: String) -> UIScreen:
	var layout := ScreenData.parse(data.read("Screens/%s.nscr" % screen_name))
	if layout == null:
		push_error("Tela invalida: %s" % screen_name)
		return null
	return UIScreen.new(self, layout)
