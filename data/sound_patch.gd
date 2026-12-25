class_name SoundPatch
extends RefCounted
## Leitor de .ptch: texto com nome, "polifonia,frequencia,frequencia fixa" e um .ogg por linha,
## ate a primeira linha vazia. A frequencia e sempre 0 (a do arquivo) nos dados do jogo.

var name := ""
var polyphony := 1  # por arquivo
var files: Array[String] = []


static func parse(text: String) -> SoundPatch:
	var lines := text.replace("\r", "").split("\n")
	if lines.size() < 3:
		return null
	var out := SoundPatch.new()
	out.name = lines[0].strip_edges()
	out.polyphony = maxi(lines[1].get_slice(",", 0).to_int(), 1)
	for i in range(2, lines.size()):
		var file := lines[i].strip_edges()
		if file.is_empty():
			break
		out.files.append(file)
	return null if out.files.is_empty() else out
