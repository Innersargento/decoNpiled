class_name Settings
extends RefCounted
## Opcoes do jogador. As chaves sao os nomes dos elementos da tela Settings e da PerformanceScreen.

const PATH := "user://settings.cfg"
const RENDERER := "Renderer"
const DEFAULTS := {
	"SoundSlider": 100, "MusicSlider": 100, "NinjaSelect": 0, "SelectionBoxVibration": 1,
	"SelectionBoxGore": 1, RENDERER: Renderer.OPENGL,
	"PerfOverlay": 0, "PerfFps": 1, "PerfFrame": 1, "PerfLimit": 1, "PerfCpu": 1, "PerfGpu": 1,
	"PerfDraws": 0, "PerfMemory": 0, "PerfDevice": 0, "PerfGraph": 0,
}

var values: Dictionary = {}


func _init() -> void:
	var file := ConfigFile.new()
	file.load(PATH)  # sem arquivo, valem os padroes
	for key: String in DEFAULTS:
		values[key] = int(file.get_value("settings", key, DEFAULTS[key]))
	values[RENDERER] = Renderer.chosen()  # no R36S o lancador pode ter voltado ao OpenGL


func save(new_values: Dictionary) -> void:
	if new_values[RENDERER] != values[RENDERER]:
		Renderer.save(new_values[RENDERER])
	values = new_values.duplicate()
	var file := ConfigFile.new()
	for key: String in values:
		file.set_value("settings", key, values[key])
	var err := file.save(PATH)
	if err != OK:
		push_error("Configuracoes nao salvas: %s" % error_string(err))
