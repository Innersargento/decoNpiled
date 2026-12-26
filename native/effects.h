#pragma once
#include "common.h"

// Efeitos visuais: render/effects/ (effect_file, effect_emitters, effect_mesh e visual_effect).
struct Emitter;
struct EffectPoint;
struct LiveEffect;
struct EffectData;

class NativeEffects : public RefCounted {
	GDCLASS(NativeEffects, RefCounted)

	std::vector<std::shared_ptr<EffectData>> files;
	std::vector<std::unique_ptr<LiveEffect>> live;
	int handles = 0;

	LiveEffect *find(int handle) const;

protected:
	static void _bind_methods();

public:
	NativeEffects();
	~NativeEffects();

	int add_file(const PackedByteArray &bytes, const Ref<Texture2D> &texture);
	int play(int file, Transform2D from, Transform2D to);
	void move(int handle, Transform2D from, Transform2D to);
	void stop(int handle);
	int count(int file) const;
	void clear();
	void tick();
	void draw(RID canvas, int blend);
	// Para os testes: [pontos, cores, recortes, indices] de cada mistura, ou vazio se ja acabou.
	Array batches(int handle);
	static void set_seed(int64_t seed);
};
