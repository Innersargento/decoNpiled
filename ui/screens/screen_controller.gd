class_name ScreenController
extends RefCounted
## Comportamento de uma tela da pilha. O UIScreen desenha e navega; aqui fica o que cada
## botao faz. As telas sem regra propria usam esta base direto.

## Sons de menu, na ordem em que o original os declara (0x822214D8 a 0x82221958).
const SOUND_MOVE := "UI Move Up Down"
const SOUND_CHANGE := "UI LevelSelect Move Up Down"
const SOUND_CLICK := "UI Click"
const SOUND_FORWARD := "UI Forward"
const SOUND_BACK := "UI Back"
const SOUND_POPUP := "UI DialogPopup"
const SOUND_SUCCESS := "UI DialogSuccess"

var app: App
var screen: UIScreen


func attach(new_app: App, new_screen: UIScreen) -> void:
	app = new_app
	screen = new_screen
	screen.focus_first_button()
	screen.activated.connect(_on_activated)
	screen.focus_moved.connect(_play.bind(SOUND_MOVE))
	screen.value_changed.connect(_on_value_changed)
	_setup()


func accept() -> void:
	screen.activate()


func cancel() -> void:
	_play(SOUND_BACK)
	close()


func navigate(nav: UIScreen.Nav, held: bool) -> void:
	screen.navigate(nav, held)


## O ponteiro passou por aqui: a tela destaca o que ha embaixo dele.
func hover(pos: Vector2) -> void:
	screen.pointer(pos)


## Arrastar o conteudo com o dedo; `nav` e para onde a escolha anda.
func swipe(_nav: UIScreen.Nav) -> void:
	pass


## Clique ou toque na tela. Devolve true se a tela tratou por conta propria.
func click(_pos: Vector2) -> bool:
	return false


## Botoes extras do controle: "LT", "RT" e "START".
func key(_key: String) -> void:
	pass


## Barra de ajuda desta tela, no formato de HintBar.
func hint() -> Dictionary:
	return app.ctx.help.lookup(screen.layout.name, screen.focus_name())


## Tecla do teclado, antes dos comandos do menu. Devolve true se a tela a usou para escrever.
func typed(_event: InputEventKey) -> bool:
	return false


func process(_delta: float) -> void:
	pass


func close() -> void:
	app.close(self)


func _setup() -> void:
	pass


func _on_activated(_button: String) -> void:
	pass


func _on_value_changed(element: String) -> void:
	if screen.element(element).type == ScreenData.Type.SELECTION_BOX:
		_play(SOUND_CHANGE)


func _play(sound: String) -> void:
	app.sounds.play(sound)


func _text(id: int) -> String:
	return app.ctx.loc.text(id)

