#pragma once
// O passo da simulacao inteiro: sim/simulation.gd, sim/ninja.gd e sim/objects/. O estado de verdade
// fica aqui; os objetos do GDScript viram um espelho, escrito so no que muda, para a vista, os sons
// e os efeitos. tests/test_native.gd compara os dois, campo a campo, a cada passo.
#include "common.h"
#include "world.h"

class NativeSim : public RefCounted {
	GDCLASS(NativeSim, RefCounted)
	friend class NativeView;  // desenha a partir deste estado

	// Um campo copiado para o GDScript quando muda.
	template <typename T>
	struct Mirror {
		T last{};
		bool known = false;
		void push(Object *to, const StringName &name, const T &value) {
			if (!known || !(last == value)) {
				known = true;
				last = value;
				to->set(name, value);
			}
		}
	};

	struct Body {
		Vector2 pos, prev_pos, velocity;
		double radius = 0.0;
		bool is_ninja = false;
	};

	struct Blow {
		int cause = 0;
		Vector2 at;
		double force = 0.0;
		Vector2 velocity;
		Vector2 touched;
	};

	struct Ninja : Body {
		int state = 0;
		int status = 0;
		int death = 0;
		int state_ticks = 0;
		int jump_ticks = 0;
		int gold = 0;
		Vector2 win_pos;
		bool facing_left = false;
		bool in_air = true;
		bool heavy = true;
		bool touching_wall = false;
		bool jump_held = false;
		bool jump_pressed = false;
		Vector2 wall_normal, floor_normal, accel;
		Vector2 jump_dir = Vector2(-0.0f, 1.0f);
		double angle = 0.0;
		double axis = 0.0;
		bool has_pending = false;
		bool has_blow = false;
		Blow pending, blow;
	};

	// Os campos de todos os tipos juntos; cada tipo usa os seus.
	struct Thing {
		Object *mirror = nullptr;
		Object *edges = nullptr;  // SimWorld.DoorEdges
		int type = 0;
		Vector2 pos;
		int state = 0;
		int counter = 0;
		bool active = true;
		bool deadly = false;

		Vector2 normal, home, prev, switch_pos, center, target, base, aim, missile, from_aim, to_aim, side_dir, shot_dir, dir_way;
		int side = 1;  // porta e guarda
		int door = -1;  // na NativeWorld
		int hint = 0;
		int mode = 0;
		int dir = 0;  // drone
		bool open = false, used = false, powered = false, moving = false, alternate = false, fired = false, closed = true;
		double travel = 0.0, offset = 0.0, charge = 60.0, speed = 0.0, accel = 4.0, shot_length = 0.0, length = 0.0;
		double angle = 0.0, spin = 0.0;
		int prefire_ticks = 45, fire_ticks = 120, cooldown_ticks = 60;

		struct {
			Mirror<Vector2> pos, prev, target, aim, missile, from_aim, to_aim, dir_way, shot_dir;
			Mirror<int> state, counter, side, dir;
			Mirror<bool> active, open, used, powered, moving, alternate, fired, closed;
			Mirror<double> travel, offset, charge, speed, accel, shot_length, length, angle;
		} seen;
	};

	struct {
		Mirror<Vector2> pos, prev_pos, velocity, win_pos, wall_normal, floor_normal, jump_dir;
		Mirror<int> state, status, death, state_ticks, gold;
		Mirror<bool> facing_left, in_air, heavy, touching_wall;
		Mirror<double> angle;
	} seen;

	Ref<NativeWorld> world;
	PackedByteArray tiles;
	int width = 0;
	int height = 0;
	Object *sim = nullptr;  // Simulation
	Object *ninja_mirror = nullptr;
	Ref<RefCounted> blow_mirror;
	bool blow_shown = false;

	Ninja ninja;
	std::vector<Thing> things;
	std::vector<int> ticking, deadly;
	std::unordered_map<int64_t, std::vector<int>> near;
	Array events;
	int gold_taken = 0;
	bool exploded = false;

	int tile_at(int x, int y) const;
	double ray(Vector2 from, Vector2 dir, double max_length = 60.0) const;
	bool passable(int cx, int cy, int side) const;
	void event(const char *name, Vector2 at);
	void kill(int cause, Vector2 at, double force, Vector2 velocity, Vector2 touched);
	void push(Body &who, Vector2 normal, double depth, Vector2 velocity);
	void launch(Body &who, Vector2 velocity);
	void set_door(Thing &t, bool closed);
	bool sees_ninja(Vector2 from) const;
	double shoot(Vector2 from, Vector2 dir, int cause);

	void ninja_tick();
	void integrate();
	void move_sideways();
	void update_state();
	bool ground_jump();
	void jump(Vector2 dir);
	void land();
	void skid();
	void touch_wall(Vector2 normal);
	void collide_world();

	void tick(int index);
	void collide(int index, Body &who);
	void tick_guard(Thing &t);
	void guard_advance(Thing &t);
	void tick_thwump(Thing &t);
	void tick_gauss(Thing &t);
	void tick_homing(Thing &t);
	void tick_zap(Thing &t);
	bool chase(Thing &t);
	void tick_shooter(Thing &t);
	void choose(Thing &t);
	bool move(Thing &t);
	bool sees(const Thing &t) const;

	void publish_ninja();
	void publish(Thing &t);

protected:
	static void _bind_methods();

public:
	// `new_sim`: a Simulation ja montada; `blow`: um Ninja.Blow para mostrar as pancadas.
	void setup(Object *new_sim, const Ref<RefCounted> &blow);
	void explode();
	void kill_ninja(int cause, Vector2 at, double force, Vector2 velocity, Vector2 touched);
	void step(double axis, bool jump);
};
