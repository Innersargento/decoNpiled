@abstract
class_name ListContent
extends RefCounted
## Conteudo de um elemento LIST_BOX. O UIScreen so conhece esta base; cada tela traz a sua lista.


func process(_delta: float) -> void:
	pass


@abstract func draw(canvas: UIScreen, rect: Rect2, alpha: float) -> void
