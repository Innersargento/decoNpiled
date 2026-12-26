class_name Renderer
extends RefCounted
## Escolha entre OpenGL e Vulkan. O Godot so le isto ao abrir, antes de qualquer script: a escolha
## vai para PATH, o arquivo que application/config/project_settings_override aponta no projeto.

enum { OPENGL, VULKAN }  # os valores de Settings.RENDERER

const PATH := "user://renderer.cfg"
## So no R36S, para conversar com dev/r36s/decoNpiled.sh: a pessoa confirmou que ve a imagem em Vulkan,
## e o jogo pediu para ser aberto de novo. Sem a confirmacao, o lancador volta ao OpenGL.
const CONFIRMED := "user://renderer_ok"
const RESTART := "user://restart"
const METHODS := ["gl_compatibility", "mobile"]


## O que esta desenhando agora. Sem Vulkan no aparelho, o Godot volta sozinho ao OpenGL.
static func running() -> int:
	return OPENGL if RenderingServer.get_current_rendering_method() == METHODS[OPENGL] else VULKAN


## A escolha gravada; sem arquivo, OpenGL.
static func chosen() -> int:
	var file := ConfigFile.new()
	file.load(PATH)
	var method: String = file.get_value("rendering", "renderer/rendering_method", METHODS[OPENGL])
	return VULKAN if method == METHODS[VULKAN] else OPENGL


static func needs_confirmation() -> bool:
	return OS.has_feature(SmoothCanvas.HANDHELD) and chosen() == VULKAN and not FileAccess.file_exists(CONFIRMED)


static func confirm() -> void:
	_touch(CONFIRMED)


static func ask_launcher_to_restart() -> void:
	_touch(RESTART)


static func _touch(path: String) -> void:
	if FileAccess.open(path, FileAccess.WRITE) == null:
		push_error("%s nao criado: %s" % [path, error_string(FileAccess.get_open_error())])


## Vale a partir da proxima abertura.
static func save(choice: int) -> void:
	var file := ConfigFile.new()
	file.set_value("", "config_version", 5)
	for platform in ["", ".mobile"]:
		file.set_value("rendering", "renderer/rendering_method" + platform, METHODS[choice])
	for platform in ["", ".windows"]:  # no Windows poderia ser o Direct3D
		file.set_value("rendering", "rendering_device/driver" + platform, "vulkan")
	if running() != VULKAN and FileAccess.file_exists(CONFIRMED):  # em Vulkan, a imagem ja foi vista
		DirAccess.remove_absolute(CONFIRMED)
	var err := file.save(PATH)
	if err != OK:
		push_error("Renderizador nao salvo: %s" % error_string(err))
