class_name PressButtonScreen
extends ScreenController
## Abertura: qualquer confirmacao leva ao menu principal.


func process(_delta: float) -> void:
	if KeyArt.device == KeyArt.Device.TOUCH:
		screen.texts["PressTxt"] = "TOUCH TO START"
	else:
		screen.texts.erase("PressTxt")


func accept() -> void:
	close()
	app.open_main_menu()


func cancel() -> void:
	app.quit()


func click(_pos: Vector2) -> bool:
	app.accept(self)
	return true


func key(pressed: String) -> void:
	if pressed == "START":
		app.accept(self)
