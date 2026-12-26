class_name Renderer
extends RefCounted
## Escolha entre OpenGL e Vulkan. O Godot so le isto ao abrir, antes de qualquer script: a escolha
## vai para PATH, o arquivo que application/config/project_settings_override aponta no projeto.

enum { OPENGL, VULKAN }  # os valores de Settings.RENDERER

const PATH := "user://renderer.cfg"
const METHODS := ["gl_compatibility", "mobile"]


## No R36S so ha OpenGL ES, pedido na linha de comando.
static func can_choose() -> bool:
	return not OS.has_feature(SmoothCanvas.HANDHELD)


## O que esta desenhando agora. Sem Vulkan no aparelho, o Godot volta sozinho ao OpenGL.
static func running() -> int:
	return OPENGL if RenderingServer.get_current_rendering_method() == METHODS[OPENGL] else VULKAN


## Vale a partir da proxima abertura.
static func save(choice: int) -> void:
	var file := ConfigFile.new()
	file.set_value("", "config_version", 5)
	for platform in ["", ".mobile"]:
		file.set_value("rendering", "renderer/rendering_method" + platform, METHODS[choice])
	for platform in ["", ".windows"]:  # no Windows poderia ser o Direct3D
		file.set_value("rendering", "rendering_device/driver" + platform, "vulkan")
	var err := file.save(PATH)
	if err != OK:
		push_error("Renderizador nao salvo: %s" % error_string(err))
