#pragma once
// O desenho dos objetos da fase: render/sim_view.gd (_draw_layer, _draw_object, _look e _turn).
// Le o estado direto da NativeSim, sem passar pelo GDScript.
#include "character.h"
#include "sim.h"

class NativeView : public RefCounted {
	GDCLASS(NativeView, RefCounted)

	Ref<NativeSim> sim;
	Callable load_character;  // nome -> NativeCharacter
	std::unordered_map<std::string, Ref<NativeCharacter>> characters;
	std::vector<double> angles;  // suavizado, por objeto
	std::vector<char> turned;  // o objeto ja tem angulo
	NativeCharacter::Batch batch;
	RID canvas;

	NativeCharacter *character(const char *name);
	void show(const char *name, const Transform2D &at, const char *anim, double value = 0.0);
	double turn(int index, Vector2 way);
	void draw_object(int index);

protected:
	static void _bind_methods();

public:
	void setup(const Ref<NativeSim> &new_sim, const Callable &new_load_character);
	// `count` objetos seguidos a partir de `from`; `area` vazia: todos.
	void draw(const RID &new_canvas, int from, int count, bool still, const Rect2 &area);
	// Numero que muda quando o desenho de objetos parados muda.
	int64_t look(int from, int count) const;
};
