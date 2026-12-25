class_name EffectRandom
## O gerador aleatorio original (0x8274E884), para os efeitos sairem iguais aos do jogo.

static var seed_value := 1


static func unit() -> float:
	seed_value = (seed_value * 0x343FD + 0x269EC3) & 0xFFFFFFFF
	return ((seed_value >> 16) & 0x7FFF) / 32767.0


## Entre -1 e 1.
static func both() -> float:
	return unit() * 2.0 - 1.0
