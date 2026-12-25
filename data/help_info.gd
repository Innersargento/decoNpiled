class_name HelpInfo
extends RefCounted
## Textos da barra inferior (HelpInfo.txt): tela -> elemento -> { posicao: [tecla, id do texto] }.

var _screens: Dictionary = {}


static func parse(text: String) -> HelpInfo:
	var info := HelpInfo.new()
	var depth := 0
	var screen := ""
	var element := ""
	for raw in text.split("\n"):
		var line := raw.get_slice("--", 0).strip_edges()
		var words := line.split(" ", false)
		if words.is_empty():
			continue
		if line == "{":
			depth += 1
		elif line == "}":
			depth -= 1
		elif depth == 1:
			screen = line
			info._screens[screen] = {}
		elif words.size() == 3 and words[0] in ["txt", "key"]:
			var slot: Array = info._screens[screen][element].get_or_add(words[1].to_int(), ["", -1])
			if words[0] == "key":
				slot[0] = words[2]
			else:
				slot[1] = words[2].to_int()
		elif depth == 2:
			element = line
			info._screens[screen][element] = {}
	return info


## Entrada do elemento em foco, ou a entrada "-" que vale para a tela toda.
func lookup(screen: String, element: String) -> Dictionary:
	var elements: Dictionary = _screens.get(screen, {})
	return elements.get(element, elements.get("-", {}))
