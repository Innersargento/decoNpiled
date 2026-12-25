class_name UIAnimation
extends RefCounted
## Animacoes de menu do executavel original: chaves lineares, 0,3 s de duracao.

const DURATION := 0.3
const FAR := 1280.0
const DIRECTIONS := {
	"Left": Vector2(-1, 0), "TopLeft": Vector2(-1, -1), "Top": Vector2(0, -1),
	"TopRight": Vector2(1, -1), "Right": Vector2(1, 0), "BottomRight": Vector2(1, 1),
	"Bottom": Vector2(0, 1), "BottomLeft": Vector2(-1, 1),
}
const IN_KEYS := [[0.0, 1.0], [0.8, 0.01], [0.9, 0.003], [1.0, 0.0]]
const OUT_KEYS := [[0.0, 0.0], [0.1, 0.01], [0.2, 0.003], [1.0, 1.0]]
const SLIDE_IN_KEYS := [[0.0, -1280.0], [0.8, -80.0], [0.9, -20.0], [1.0, 0.0]]
const SLIDE_OUT_KEYS := [[0.0, 0.0], [0.1, 20.0], [0.2, 80.0], [1.0, 1280.0]]
const OUT_ALPHA := [[0.0, 1.0], [0.9, 1.0], [1.0, 0.0]]


## Devolve [deslocamento, opacidade] da animacao no instante t (0 a 1).
static func sample(anim: String, t: float) -> Array:
	t = clampf(t, 0.0, 1.0)
	if anim.begins_with("SlideInFrom"):
		var dir: Vector2 = DIRECTIONS.get(anim.trim_prefix("SlideInFrom"), Vector2.ZERO)
		return [dir * FAR * _key(IN_KEYS, t), 1.0]
	if anim.begins_with("SlideOutTo"):
		var dir: Vector2 = DIRECTIONS.get(anim.trim_prefix("SlideOutTo"), Vector2.ZERO)
		return [dir * FAR * _key(OUT_KEYS, t), _key(OUT_ALPHA, t)]
	match anim:
		"SlideIn":
			return [Vector2(_key(SLIDE_IN_KEYS, t), 0), 1.0]
		"SlideOut":
			return [Vector2(_key(SLIDE_OUT_KEYS, t), 0), _key(OUT_ALPHA, t)]
		"FadeIn":
			return [Vector2.ZERO, t]
		"FadeOut":
			return [Vector2.ZERO, 1.0 - t]
	return [Vector2.ZERO, 1.0]


static func _key(keys: Array, t: float) -> float:
	for i in range(1, keys.size()):
		if t <= keys[i][0]:
			return lerpf(keys[i - 1][1], keys[i][1],
					inverse_lerp(keys[i - 1][0], keys[i][0], t))
	return keys[-1][1]
