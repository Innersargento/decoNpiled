#pragma once
#include "common.h"

struct Pose {
	Transform2D transform;
	double length = 0.0;
	double alpha = 1.0;
	Vector2 scale = Vector2(1, 1);
	int layer = 0;
};

// Personagem animado: data/character.gd.
class NativeCharacter : public RefCounted {
	GDCLASS(NativeCharacter, RefCounted)

	struct Key {
		double time, length, angle, alpha = 1.0;
		int layer;
		Vector2 scale = Vector2(1, 1);
	};
	struct Clip {
		int mode;
		double speed;
		double duration = 0.0;
		std::vector<std::vector<Key>> tracks;
	};
	struct Shape {
		Transform2D transform;
		int bone;
		bool scale_x, scale_y;
		std::string texture_path;
		Ref<Texture2D> texture;
		PackedVector2Array points;
		PackedInt32Array indices;
		std::vector<uint32_t> colors;
		Rect2 area;
		PackedColorArray painted;
		std::vector<Color> painted_with;
		double painted_alpha = -1.0;
	};
	std::vector<Clip> clips;
	std::unordered_map<std::string, int> clip_ids;
	std::vector<Shape> shapes;
	std::vector<Pose> scratch;

	int clip_of(const String &name) const;
	static Pose sample(const std::vector<Key> &track, double time);
	static void paint(Shape &shape, const std::vector<Color> &colors, double alpha);

protected:
	static void _bind_methods();

public:
	// Poligonos ja transformados que ainda nao foram desenhados: o Godot faz uma chamada de desenho por
	// canvas_item_add_triangle_array, entao os seguidos vao juntos.
	struct Batch {
		PackedInt32Array indices;
		PackedVector2Array points;
		PackedColorArray painted;
		void flush(RID canvas);
	};

	std::vector<int> parents;

	// Como draw(), mas os poligonos ficam em `batch` ate o flush().
	void draw_into(Batch &batch, RID canvas, Transform2D base, const String &anim, double value);

	// `load_texture`: recebe o caminho e devolve a textura.
	bool parse(const PackedByteArray &bytes, const Callable &load_texture);
	double duration(const String &anim) const;
	double speed(const String &anim) const;
	void pose(const String &anim, double value, std::vector<Pose> &out) const;
	Rect2 bounds_of(const std::vector<Pose> &poses) const;
	void draw_poses(RID canvas, Transform2D base, const std::vector<Pose> &poses, const Array &colors);
	void add_poses(Batch &batch, RID canvas, Transform2D base, const std::vector<Pose> &poses, const Array &colors);
	void draw(RID canvas, Transform2D base, const String &anim, double value);
};

// Ossos com fisica do ninja: render/ninja_body.gd.
class NativeWorld;
class NativeBody : public RefCounted {
	GDCLASS(NativeBody, RefCounted)

	struct Point {
		Vector2 pos, prev;
		bool alive = true, reports = true;
		int links = 0;
		int serial = 0;  // muda quando o lugar passa a outro ponto
	};
	struct Link {
		int a, b, bone, parent;
		double length;
		bool detached = false;
	};
	struct Hit {
		int point;
		Vector2 pos, normal;
		double speed;
	};
	std::vector<Point> points;
	std::vector<Link> links;
	std::vector<int> by_bone;  // osso -> lugar em links, ou -1
	std::vector<Hit> hits;
	std::vector<Pose> poses, last, animated;
	Ref<NativeCharacter> character;
	int serials = 0;

	int link_of(int bone) const { return bone >= 0 ? by_bone[bone] : -1; }
	void reindex();
	int add_link(int bone, const Pose &pose, Vector2 push, Vector2 center);
	int add_moving_point(Vector2 pos, Vector2 push, Vector2 center);
	int add_point(Vector2 pos, Vector2 push);
	void detach(int index);
	void release(int index);
	void simulate(const NativeWorld &world);
	void solve(const Link &link);
	void collide(int index, const NativeWorld &world);

protected:
	static void _bind_methods();

public:
	void setup(const Ref<NativeCharacter> &new_character);
	void step(const Ref<NativeWorld> &world, Transform2D base, const String &anim, double value, Vector2 push, Vector2 center);
	void blast(Vector2 center, double force);
	PackedVector2Array focus_points(double seconds) const;
	// Pontos: [pos, prev, ...]; estado: [vivo, serie, ...].
	PackedVector2Array get_points() const;
	PackedInt32Array get_states() const;
	void set_point(int index, Vector2 pos, Vector2 prev);
	// Batidas deste passo: [ponto, velocidade] e [pos, normal].
	PackedFloat64Array hit_speeds() const;
	PackedVector2Array hit_places() const;
	PackedVector2Array origins() const;  // de cada osso, para os testes
	Rect2 bounds() const;
	void draw(RID canvas, const Array &colors);
};
