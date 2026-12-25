class_name Localization
extends RefCounted
## Textos originais (Loc/<idioma>/localize.dat). Os ids 1 a 4 descrevem as duas fontes.

var small_font: BitmapFont
var large_font: BitmapFont
var _strings: Dictionary = {}


func load_language(data: GameData, language: String) -> bool:
	var dir := "Loc/%s/" % language
	var text := data.read(dir + "localize.dat").get_string_from_utf16()
	for line in text.split("\n"):
		if line.begins_with("#") or not line.left(5).is_valid_int():
			continue
		var start := line.find("\"")
		var end := line.find("\"\t", start + 1)
		if end < 0:
			end = line.rfind("\"")
		if start >= 0 and end > start:
			_strings[line.left(5).to_int()] = _unescape(line.substr(start + 1, end - start - 1))
	small_font = _load_font(data, dir, 1)
	large_font = _load_font(data, dir, 3)
	return small_font != null and large_font != null


func has_text(id: int) -> bool:
	return _strings.has(id)


func text(id: int) -> String:
	return _strings.get(id, "")


func _load_font(data: GameData, dir: String, id: int) -> BitmapFont:
	var params := text(id + 1).split(",")
	if params.size() != 2:
		return null
	var path := "%s%s_s%s" % [dir, text(id), params[0]]
	return BitmapFont.load_font(data, path, params[0].to_int(), params[1].to_float())


static func _unescape(raw: String) -> String:
	var out := raw.replace("\\n", "\n")
	var at := out.find("\\x")
	while at >= 0:  # \xFF00 a \xFF09: desenhos dos botoes do controle
		out = out.left(at) + char(out.substr(at + 2, 4).hex_to_int()) + out.substr(at + 6)
		at = out.find("\\x", at + 1)
	return out
