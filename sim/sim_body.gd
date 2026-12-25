@abstract
class_name SimBody
extends RefCounted
## O que os objetos da fase podem tocar: o ninja vivo ou cada ponto do corpo dele depois da morte.

var pos: Vector2
var prev_pos: Vector2
var velocity := Vector2.ZERO
var radius: float


## Contato com um objeto solido.
@abstract func push(normal: Vector2, depth: float, new_velocity: Vector2) -> void


@abstract func launch(new_velocity: Vector2) -> void
