class_name Costumes
extends RefCounted
## Trajes do ninja. O indice 0 e o classico, fixo no executavel (0x8274E70C); os demais
## vem de Costumes.txt.

const PARTS := ["headband", "outfit", "vest"]
const CLASSIC := {"name": 1309, "headband_r": 255, "vest_r": 160, "vest_g": 160, "vest_b": 160}

var _list: Array[Dictionary] = [CLASSIC]


static func parse(text: String) -> Costumes:
	var out := Costumes.new()
	for line in text.split("\n"):
		line = line.strip_edges()
		if line == "{":
			out._list.append({})
		elif line.contains("=") and out._list.size() > 1:
			out._list.back()[line.get_slice("=", 0)] = line.get_slice("=", 1).to_int()
	return out


## Ids dos nomes no arquivo de textos.
func name_ids() -> Array[int]:
	var out: Array[int] = []
	for costume in _list:
		out.append(costume.get("name", -1))
	return out


## Cores de faixa, roupa e colete, na ordem que o personagem espera.
func colors(index: int) -> Array[Color]:
	var costume := _list[clampi(index, 0, _list.size() - 1)]
	var out: Array[Color] = []
	for part: String in PARTS:
		out.append(Color8(costume.get(part + "_r", 0), costume.get(part + "_g", 0),
				costume.get(part + "_b", 0)))
	return out
