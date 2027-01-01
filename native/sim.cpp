#include "sim.h"

// Como em common.h: escalares em double, vetores e as contas entre eles em float. A ordem das
// operacoes e a do GDScript, porque o arredondamento decide contatos.

namespace {

constexpr double PI_D = 3.14159265358979323846;
constexpr float FDT = float(DT);

// LevelData.ObjectType
enum Type {
	GOLD = 0, MINE = 1, LAUNCH_PAD = 2, BOUNCE_BLOCK = 3, FLOOR_GUARD = 4, ONE_WAY = 5, THWUMP = 6,
	GAUSS_TURRET = 7, ZAP_DRONE = 8, ZAP_CHASER = 9, LASER_DRONE = 10, CHAIN_GUN_DRONE = 11,
	HOMING_TURRET = 13, EXIT_DOOR = 14, NORMAL_DOOR = 16, LOCKED_DOOR = 17, TRAP_DOOR = 19,
	HINT_SWITCH = 21, LASER_DOOR = 22, ROTATING_TURRET = 23, FORCE_FIELD_DRONE = 24,
};

// Ninja.State, Status e Death
enum { AIR, JUMP, RUN, SKID, STAND, WALL };
enum { ALIVE, DEAD, WON };
enum { ELECTRIC = 1, EXPLOSION, CHAIN_GUN, GAUSS, IMPACT, LASER };

constexpr double RADIUS = 0.41666666;
constexpr double MAX_SPEED = 8.3333;
constexpr double AIR_ACCEL = 6.66667;
constexpr double GROUND_ACCEL = 10.0;
constexpr double GRAVITY = 10.0;
constexpr double GRAVITY_JUMPING = 1.66667;
constexpr double DRAG = 0.4;
constexpr double WALL_FRICTION = 5.2;
constexpr double SKID_FRICTION = 3.2;
constexpr double STAND_FRICTION = 6.0;
constexpr double JUMP_SPEED = 1.66667;
constexpr double JUMP_EXTRA = 3.3333;
constexpr int JUMP_FRAMES = 45;
constexpr double STAND_SPEED = 0.1666;
constexpr double IMPACT_SPEED = 12.0;
constexpr double SKIN = 0.01;
constexpr double WALL_PROBE = 0.05;
constexpr double MAX_RAY = 60.0;
constexpr double FIXED_REACH = 1.0;
constexpr double DEAD_MARGIN = 3.0;

// SimWorld.DIRS: cima, direita, baixo, esquerda
const Vector2 DIRS[4] = { Vector2(-0.0f, 1.0f), Vector2(1.0f, 0.0f), Vector2(-0.0f, -1.0f), Vector2(-1.0f, 0.0f) };

bool is_fixed(int type) { return type == GOLD || type == MINE || type == ONE_WAY; }

bool touches(const Vector2 &who, double who_radius, Vector2 center, double radius) {
	double reach = radius + who_radius;
	return double(center.distance_squared_to(who)) < reach * reach;
}

Vector2 closest_on_segment(Vector2 point, Vector2 a, Vector2 b) {
	Vector2 p = point - a;
	Vector2 n = b - a;
	float l2 = n.length_squared();
	if (l2 < 1e-20f) {
		return a;
	}
	float d = n.dot(p) / l2;
	if (d <= 0.0f) {
		return a;
	}
	return d >= 1.0f ? b : a + n * d;
}

double signd(double v) { return v > 0.0 ? 1.0 : (v < 0.0 ? -1.0 : 0.0); }

}  // namespace

int NativeSim::tile_at(int x, int y) const {
	if (x <= 0 || y <= 0 || x >= width - 1 || y >= height - 1) {
		return 1;
	}
	return tiles[y * width + x];
}

double NativeSim::ray(Vector2 from, Vector2 dir, double max_length) const {
	return world->ray(from, dir, max_length, false);
}

bool NativeSim::passable(int cx, int cy, int side) const {
	int nx = cx + int(DIRS[side].x), ny = cy + int(DIRS[side].y);
	if ((tile_at(nx, ny) & 0xF) != 0) {
		return false;
	}
	for (const Thing &t : things) {
		if (t.door < 0 || !t.closed) {
			continue;
		}
		int dx = int(std::floor(t.pos.x + 0.1f)), dy = int(std::floor(t.pos.y + 0.1f));
		if ((dx == cx && dy == cy && t.side == side) || (dx == nx && dy == ny && t.side == (side + 2) % 4)) {
			return false;
		}
	}
	return true;
}

void NativeSim::event(const char *name, Vector2 at) {
	Array out;
	out.push_back(String(name));
	out.push_back(at);
	events.push_back(out);
}

void NativeSim::kill(int cause, Vector2 at, double force, Vector2 velocity, Vector2 touched) {
	if (ninja.status == WON || ninja.has_pending) {
		return;
	}
	ninja.has_pending = true;
	ninja.pending = { cause, at, force, velocity, touched };
}

void NativeSim::push(Body &who, Vector2 normal, double depth, Vector2 velocity) {
	who.pos += normal * float(depth);
	if (!who.is_ninja) {  // NinjaBody.Point
		launch(who, velocity);
		return;
	}
	who.velocity = velocity;
	if (std::fabs(double(normal.y)) < 0.01) {
		touch_wall(normal);
	} else if (normal.y > 0.0f) {
		ninja.in_air = false;
		ninja.floor_normal += normal;
	}
}

void NativeSim::launch(Body &who, Vector2 velocity) {
	who.velocity = velocity;
	if (!who.is_ninja) {
		who.prev_pos = who.pos - who.velocity * FDT;
		return;
	}
	who.pos += who.velocity * FDT;
	ninja.heavy = true;
	ninja.state = AIR;
}

void NativeSim::set_door(Thing &t, bool closed) {
	t.closed = closed;
	world->set_closed(t.door, closed);
}

bool NativeSim::sees_ninja(Vector2 from) const {
	if (ninja.status != ALIVE) {
		return false;
	}
	double length = from.distance_to(ninja.pos);
	return length < 1e-6 || world->ray(from, (ninja.pos - from) / float(length), length, true) == INFINITY;
}

double NativeSim::shoot(Vector2 from, Vector2 dir, int cause) {
	double reach = MIN(ray(from, dir), MAX_RAY);
	if (ninja.status == ALIVE) {
		Vector2 offset = ninja.pos - from;
		double along = offset.dot(dir);
		double aside = std::fabs(double(offset.cross(dir)));
		if (along > 0.0 && aside < RADIUS && along - std::sqrt(RADIUS * RADIUS - aside * aside) <= reach) {
			Vector2 at = from + dir * float(along - std::sqrt(RADIUS * RADIUS - aside * aside));
			double speed = cause == CHAIN_GUN ? 6.0 : (cause == GAUSS ? 9.0 : 3.0);
			kill(cause, at, 0.0, dir * float(speed), ninja.pos);
		}
	}
	return reach;
}

// ---- Ninja ----

void NativeSim::ninja_tick() {
	ninja.has_blow = ninja.has_pending;
	ninja.blow = ninja.pending;
	ninja.has_pending = false;
	if (ninja.has_blow && ninja.status == ALIVE) {
		ninja.status = DEAD;
		ninja.death = ninja.blow.cause;
	}
	if (ninja.status != ALIVE) {
		return;
	}
	integrate();
	if (ninja.floor_normal != Vector2()) {
		ninja.floor_normal = ninja.floor_normal.normalized();
	}
	move_sideways();
	if (double(ninja.velocity.x) > 0.1) {
		ninja.facing_left = false;
	} else if (double(ninja.velocity.x) < -0.1) {
		ninja.facing_left = true;
	}
	int old = ninja.state;
	update_state();
	ninja.state_ticks = ninja.state == old ? ninja.state_ticks + 1 : 0;
	ninja.touching_wall = false;
	ninja.in_air = true;
	ninja.floor_normal = Vector2();
	ninja.jump_pressed = false;
}

void NativeSim::integrate() {
	Ninja &n = ninja;
	n.prev_pos = n.pos;
	if (std::fabs(double(n.velocity.x)) < 0.001) {
		n.velocity.x = 0.0f;
	}
	if (std::fabs(double(n.accel.x)) < 0.001) {
		n.accel.x = 0.0f;
	}
	n.velocity += n.accel * FDT;
	n.pos += n.velocity * FDT;
	n.pos.y = float(MAX(double(n.pos.y), 0.0));
	n.accel = Vector2(0.0f, float(-(n.heavy ? GRAVITY : GRAVITY_JUMPING))) - n.velocity * float(DRAG);
}

void NativeSim::move_sideways() {
	Ninja &n = ninja;
	if (n.axis == 0.0) {
		return;
	}
	if (n.state == WALL && double(n.wall_normal.x) * n.axis <= 0.0) {
		return;
	}
	Vector2 dir(1.0f, 0.0f);
	if (!n.in_air && std::fabs(double(n.floor_normal.y)) >= 0.95 * std::fabs(double(n.floor_normal.x))) {
		dir = Vector2(n.floor_normal.y, -n.floor_normal.x);
	}
	if (std::fabs(double(n.velocity.dot(dir))) < MAX_SPEED) {
		n.accel += dir * float(n.axis) * float(n.in_air ? AIR_ACCEL : GROUND_ACCEL);
	}
}

void NativeSim::update_state() {
	Ninja &s = ninja;
	Vector2 n = s.floor_normal;
	double along = double(s.velocity.x) * double(n.y) - double(s.velocity.y) * double(n.x);
	switch (s.state) {
		case AIR:
			if (!s.in_air) {
				land();
			} else if (s.touching_wall) {
				if (s.jump_pressed) {
					jump(Vector2(float(double(s.wall_normal.x) * 1.5), float(double(s.wall_normal.y) + 0.7)));
				} else if (s.velocity.y < 0.0f && double(s.wall_normal.x) * s.axis < 0.0) {
					s.heavy = true;
					s.state = WALL;
				}
			}
			break;
		case JUMP:
			if (!s.in_air && s.velocity.y <= 0.0f) {
				land();
			} else {
				s.jump_ticks += 1;
				if (!s.jump_held || s.jump_ticks > JUMP_FRAMES) {
					s.heavy = true;
					s.state = AIR;
				}
			}
			break;
		case RUN:
			if (s.in_air) {
				s.heavy = true;
				s.state = AIR;
			} else if (!ground_jump()) {
				if (std::fabs(along) * double(s.velocity.x) * s.axis <= 0.0) {
					skid();
				} else if (s.axis * double(n.x) < 0.0 && std::fabs(double(s.velocity.x)) < MAX_SPEED) {
					double slope = std::fabs(double(n.y)) * 0.5;
					s.accel.x = float(double(s.accel.x)
							+ GROUND_ACCEL * slope * (n.x < 0.0f ? double(n.y) : -double(n.y)));
					s.accel.y = float(double(s.accel.y) + GROUND_ACCEL * std::fabs(double(n.x)) * slope);
				}
			}
			break;
		case SKID:
			if (s.in_air) {
				s.heavy = true;
				s.state = AIR;
			} else if (!ground_jump()) {
				if (double(s.velocity.x) * std::fabs(along) * s.axis > 0.0) {
					s.heavy = true;
					s.state = RUN;
				} else if (std::fabs(along) < STAND_SPEED) {
					s.heavy = true;
					s.state = STAND;
				} else {
					s.accel += Vector2(-n.y, n.x) * float(SKID_FRICTION) * s.velocity.x;
				}
			}
			break;
		case STAND:
			if (s.in_air) {
				s.heavy = true;
				s.state = AIR;
			} else if (!ground_jump()) {
				if (s.axis != 0.0) {
					s.heavy = true;
					s.state = RUN;
				} else if (std::fabs(along) >= STAND_SPEED) {
					skid();
				} else {
					s.accel -= s.velocity * float(STAND_FRICTION);
				}
			}
			break;
		case WALL:
			s.facing_left = s.wall_normal.x > 0.0f;
			if (!s.in_air) {
				land();
			} else if (!s.touching_wall) {
				s.heavy = true;
				s.state = AIR;
			} else if (s.jump_pressed) {
				if (s.axis * double(s.wall_normal.x) < 0.0) {
					jump(Vector2(s.wall_normal.x, float(double(s.wall_normal.y) + 0.5)));
				} else {
					jump(Vector2(float(double(s.wall_normal.x) * 1.5), float(double(s.wall_normal.y) + 0.7)));
				}
			} else if (s.axis * double(s.wall_normal.x) > 0.0) {
				s.heavy = true;
				s.state = AIR;
			} else {
				s.accel.y = float(double(s.accel.y) - WALL_FRICTION * double(s.velocity.y));
			}
			break;
	}
}

bool NativeSim::ground_jump() {
	if (!ninja.jump_pressed) {
		return false;
	}
	jump(ninja.axis * double(ninja.floor_normal.x) < 0.0 ? Vector2(0.0f, 0.7f) : ninja.floor_normal);
	return true;
}

void NativeSim::jump(Vector2 dir) {
	Ninja &n = ninja;
	if (std::fabs(double(dir.x)) < 0.01) {
		dir.x = 0.0f;
	}
	if (std::fabs(double(dir.y)) < 0.01) {
		dir.y = 0.0f;
	}
	n.jump_dir = dir;
	n.heavy = false;
	if (double(n.velocity.x) * double(dir.x) < 0.0) {
		n.velocity.x = 0.0f;
	}
	if (double(n.velocity.y) * double(dir.y) < 0.0) {
		n.velocity.y = 0.0f;
	}
	n.velocity += Vector2(float(double(dir.x) * JUMP_SPEED), float(double(dir.y) * (JUMP_SPEED + JUMP_EXTRA)));
	n.angle = 0.0;
	n.jump_ticks = 0;
	n.state = JUMP;
	event("jump", Vector2());  // o lugar e posto no fim do passo
}

void NativeSim::land() {
	ninja.heavy = true;
	event("land", Vector2());
	if (ninja.axis * double(ninja.velocity.x) > 0.0) {
		ninja.state = RUN;
	} else {
		skid();
	}
}

void NativeSim::skid() {
	ninja.heavy = true;
	ninja.state = SKID;
}

void NativeSim::touch_wall(Vector2 normal) {
	ninja.touching_wall = true;
	ninja.wall_normal = normal;
}

void NativeSim::collide_world() {
	Ninja &s = ninja;
	if (s.status != ALIVE) {
		return;
	}
	for (int i = 0; i < 2; i++) {
		if (!world->deepest_contact(s.pos, RADIUS, s.velocity)) {
			break;
		}
		double depth = world->contact_depth();
		Vector2 n = world->contact_normal();
		if (depth > RADIUS * 0.8) {
			kill(EXPLOSION, s.pos, 3.0, Vector2(), s.pos);  // esmagado
			continue;
		}
		s.pos += n * float(depth - SKIN * (n.y < 0.0f ? -1.0 : 1.0));
		double into = s.velocity.dot(n);
		if (std::fabs(into) > IMPACT_SPEED) {
			kill(IMPACT, Vector2(-1000.0f, -1000.0f), 0.0, s.velocity, s.pos);
			continue;
		}
		s.velocity -= n * float(into);
		if (std::fabs(double(n.y)) < 0.01) {
			touch_wall(n);
		} else if (n.y > 0.0f) {
			s.in_air = false;
			s.floor_normal += n;
		}
	}
	if (s.in_air && !s.touching_wall) {
		double reach = RADIUS + WALL_PROBE;
		if (ray(s.pos, Vector2(-1.0f, 0.0f), reach) != INFINITY) {
			touch_wall(Vector2(1.0f, 0.0f));
		} else if (ray(s.pos, Vector2(1.0f, 0.0f), reach) != INFINITY) {
			touch_wall(Vector2(-1.0f, 0.0f));
		}
	}
	double target = s.in_air ? 0.0 : double(s.floor_normal.angle()) - PI_D * 0.5;
	s.angle += (target - s.angle) * DT * 16.0;
}

// ---- Objetos: movimento ----

void NativeSim::tick(int index) {
	Thing &t = things[index];
	switch (t.type) {
		case GOLD:
			t.counter += t.active ? 0 : 1;
			break;
		case LAUNCH_PAD:
			t.counter += 1;
			break;
		case BOUNCE_BLOCK: {
			Vector2 next = t.pos + (t.pos - t.prev) * 0.999f;
			t.prev = t.pos;
			t.pos = next + (t.home - next) * 2.0f * FDT;
		} break;
		case EXIT_DOOR:
			t.counter += t.open ? 1 : 0;
			break;
		case NORMAL_DOOR:
		case LOCKED_DOOR:
		case TRAP_DOOR:
			t.counter += 1;
			if (t.type == NORMAL_DOOR && !t.closed && t.counter > 7) {
				set_door(t, true);
				t.counter = 0;
				event("door_close", t.center);
			}
			break;
		case HINT_SWITCH:
			t.counter += 1;
			t.active = t.counter > 420;
			break;
		case LASER_DOOR:
			t.counter += 1;
			if (t.counter >= 120) {
				t.powered = !t.powered;
				t.counter = 0;
			}
			break;
		case FLOOR_GUARD:
			tick_guard(t);
			break;
		case THWUMP:
			tick_thwump(t);
			break;
		case GAUSS_TURRET:
			tick_gauss(t);
			break;
		case HOMING_TURRET:
			tick_homing(t);
			break;
		case ROTATING_TURRET:
			t.angle = Math::wrapf(t.angle + t.spin, -PI_D, PI_D);
			t.length = shoot(t.pos, Vector2(0.0f, 1.0f).rotated(float(t.angle)), LASER);
			break;
		case ZAP_DRONE:
		case ZAP_CHASER:
			tick_zap(t);
			break;
		case CHAIN_GUN_DRONE:
			t.fired = false;
			tick_shooter(t);
			break;
		case LASER_DRONE:
		case FORCE_FIELD_DRONE:
			tick_shooter(t);
			break;
	}
}

void NativeSim::tick_guard(Thing &t) {
	if (!t.moving) {
		if (ninja.status != ALIVE || std::fabs(double(t.pos.y) - double(ninja.pos.y)) >= 0.3) {
			return;
		}
		t.side = t.pos.x >= ninja.pos.x ? 3 : 1;
		if (ray(t.pos, DIRS[t.side]) >= std::fabs(double(t.pos.x) - double(ninja.pos.x))) {
			t.moving = true;
			guard_advance(t);
			if (t.moving) {
				event("guard", t.pos);
			}
		}
		return;
	}
	Vector2 dir = DIRS[t.side];
	double reach = ray(t.pos, dir);
	if (reach < std::fabs(double(t.target.x) - double(t.pos.x))) {
		t.target = t.pos + dir * float(reach - 0.5);  // uma porta fechou no caminho
	}
	double distance = std::fabs(double(t.target.x) - double(t.pos.x));
	if (distance > 8.57 * DT) {
		t.pos.x = float(double(t.pos.x) + double(dir.x) * 8.57 * DT);
		return;
	}
	t.pos.x = t.target.x;
	guard_advance(t);
}

void NativeSim::guard_advance(Thing &t) {
	// (formato e rotacao do tile: tem topo plano e solido?)
	static const int FLAT_TOP[16] = { 0, 0b1111, 0b0100, 0b0110, 0b0100, 0b0110, 0b0010, 0b0110, 0b0110, 0b0110, 0,
		0b0110, 0, 0b0110, 0b0010, 0b0010 };
	int cx = int(std::floor(t.pos.x)), cy = int(std::floor(t.pos.y));
	int step = t.side == 1 ? 1 : -1;
	double center = cx + 0.5;
	if ((center - double(t.pos.x)) * step > 0.001) {
		t.target = Vector2(float(center), t.pos.y);
		return;
	}
	int below = tile_at(cx + step, cy - 1);
	int flat = FLAT_TOP[below & 0xF];
	if (passable(cx, cy, t.side) && (flat & (0b1000 >> ((below >> 4) & 3))) != 0) {
		t.target = Vector2(float(center + step), t.pos.y);
	} else {
		t.moving = false;
	}
}

void NativeSim::tick_thwump(Thing &t) {
	enum { EXTENDING, RETRACTING, IDLE };
	t.travel = MAX(MIN(ray(t.base, -t.normal), MAX_RAY) - 0.4, 0.0);
	switch (t.state) {
		case EXTENDING:
			t.offset += 7.14 * DT;
			if (t.offset >= t.travel) {
				t.offset = t.travel;
				t.state = RETRACTING;
			}
			break;
		case RETRACTING:
			t.offset -= 2.857 * DT;
			if (t.offset <= 0.0) {
				t.offset = 0.0;
				t.state = IDLE;
			}
			break;
		case IDLE:
			if (ninja.status == ALIVE && double(t.normal.dot(ninja.pos - t.base)) < 0.36) {
				Vector2 closest = closest_on_segment(ninja.pos, t.base, t.base - t.normal * float(t.travel));
				if (double(ninja.pos.distance_to(closest)) < RADIUS + 1.0) {
					t.state = EXTENDING;
				}
			}
			break;
	}
	t.pos = t.base - t.normal * float(t.offset);
}

void NativeSim::tick_gauss(Thing &t) {
	enum { LOOK, AIM, PREFIRE, COOLDOWN };
	auto set_state = [&t](int state) {
		t.state = state;
		t.counter = 0;
	};
	t.counter += 1;
	switch (t.state) {
		case LOOK:
			if (sees_ninja(t.pos)) {
				t.aim = t.pos;
				t.charge = 60.0;
				t.speed = 1.2;
				set_state(AIM);
			}
			break;
		case AIM:
			if (sees_ninja(t.pos)) {
				Vector2 target = ninja.pos + ninja.velocity * 0.1f;
				double distance = t.aim.distance_squared_to(target);
				t.aim -= (t.aim - target) * FDT * float(t.speed);
				if (distance > 64.0) {
					t.speed = 1.2;
				} else if (distance < 1.0) {
					t.charge -= 2.0;
				} else if (distance < 12.25) {
					t.speed = 2.0;
					t.charge -= 1.0;
				} else {
					t.speed = 1.4;
					t.charge -= 0.3333;
				}
				if (t.charge < 0.0) {
					t.charge = 60.0;
					set_state(PREFIRE);
				}
				if (t.state == PREFIRE) {
					event("gauss_ready", t.pos);
				}
			} else {
				set_state(LOOK);
			}
			break;
		case PREFIRE:
			if (t.counter > 15) {
				Vector2 dir = (t.aim - t.pos).normalized();
				t.shot_length = shoot(t.pos, dir, GAUSS);
				event("gauss", t.pos);
				set_state(COOLDOWN);
			}
			break;
		case COOLDOWN:
			if (t.counter > 15) {
				set_state(LOOK);
			}
			break;
	}
}

void NativeSim::tick_homing(Thing &t) {
	enum { LOOK, PREFIRE, FLYING };
	auto set_state = [&t](int state) {
		t.state = state;
		t.counter = 0;
	};
	t.counter += 1;
	switch (t.state) {
		case LOOK:
			if (sees_ninja(t.pos)) {
				set_state(PREFIRE);
			}
			break;
		case PREFIRE:
			if (t.counter > 15) {
				t.missile = t.pos;
				t.dir_way = (ninja.pos - t.pos).normalized();
				t.speed = 0.0;
				t.accel = 4.0;
				event("missile", t.pos);
				set_state(FLYING);
			}
			break;
		case FLYING: {
			if (t.speed < 5.71) {
				t.accel *= 1.066;
				t.speed += t.accel * DT;
			} else {
				t.speed = 5.71;
			}
			double step = t.speed * DT;
			if (ray(t.missile, t.dir_way, step) != INFINITY) {
				event("missile_explosion", t.missile);
				set_state(LOOK);
				return;
			}
			t.missile += t.dir_way * float(step);
			if (ninja.status == ALIVE) {
				Vector2 error = (ninja.pos + ninja.velocity * FDT - t.missile - t.dir_way * float(step)).normalized();
				Vector2 side(-t.dir_way.y, t.dir_way.x);
				t.dir_way = (t.dir_way + side * float(error.dot(side)) * 4.0f * FDT).normalized();
			}
		} break;
	}
}

void NativeSim::choose(Thing &t) {
	static const int TURNS[4][4] = { { 1, 0, 3, 2 }, { 3, 0, 1, 2 }, { 0, 1, 3, 2 }, { 0, 3, 1, 2 } };
	const int *order = TURNS[t.mode < 4 ? t.mode : (t.alternate ? 3 : 2)];
	int cx = int(std::floor(t.pos.x)), cy = int(std::floor(t.pos.y));
	for (int i = 0; i < 4; i++) {
		int next = (t.dir + order[i]) % 4;
		if (passable(cx, cy, next)) {
			if (next != t.dir) {
				t.alternate = !t.alternate;
			}
			t.dir = next;
			t.target = Vector2(float(cx), float(cy)) + Vector2(1, 1) * 0.5f + DIRS[t.dir];
			return;
		}
	}
	t.target = t.pos;
}

bool NativeSim::move(Thing &t) {
	double step = t.speed * DT;
	if (double(t.pos.distance_squared_to(t.target)) < step * step) {
		t.pos = t.target;
		return true;
	}
	t.pos += (t.target - t.pos).normalized() * float(step);
	return false;
}

void NativeSim::tick_zap(Thing &t) {
	enum { PATROL, CHASE };
	if (t.state == CHASE) {
		double reach = ray(t.pos, DIRS[t.dir]);
		if (reach < double(t.pos.distance_to(t.target))) {
			t.target = t.pos + DIRS[t.dir] * float(MAX(reach - 0.5, 0.0));
		}
	}
	if (!move(t)) {
		return;
	}
	if (t.state == CHASE) {
		t.state = PATROL;
		t.speed = 2.85;
		if (t.mode == 0 || t.mode == 1) {  // volta a acompanhar a parede
			t.dir = (t.dir + (t.mode == 0 ? 3 : 1)) % 4;
		}
	}
	if (t.type != ZAP_CHASER || !chase(t)) {
		choose(t);
	}
}

bool NativeSim::chase(Thing &t) {
	if (ninja.status != ALIVE) {
		return false;
	}
	Vector2 cell = t.pos.floor();
	int side = -1;
	if (double(ninja.pos.x) + RADIUS > double(cell.x) && double(ninja.pos.x) - RADIUS < double(cell.x) + 1.0) {
		side = ninja.pos.y > t.pos.y ? 0 : 2;
	} else if (double(ninja.pos.y) + RADIUS > double(cell.y) && double(ninja.pos.y) - RADIUS < double(cell.y) + 1.0) {
		side = ninja.pos.x > t.pos.x ? 1 : 3;
	}
	if (side < 0) {
		return false;
	}
	Vector2 way = DIRS[side];
	double reach = MIN(ray(t.pos, way), MAX_RAY);
	if (std::fabs(double((ninja.pos - t.pos).dot(way))) > reach || reach < 1.0) {
		return false;
	}
	t.dir = side;
	t.target = t.pos + way * float(reach - 0.5);
	t.speed = 5.7;
	t.state = 1;
	event("chase", t.pos);
	return true;
}

bool NativeSim::sees(const Thing &t) const {
	if (t.type == FORCE_FIELD_DRONE && !(double(t.pos.distance_squared_to(ninja.pos)) < 5.0 * 5.0)) {
		return false;
	}
	return sees_ninja(t.pos);
}

void NativeSim::tick_shooter(Thing &t) {
	enum { PATROL, PREFIRE, FIRE, COOLDOWN };
	auto set_state = [&t](int state) {
		t.state = state;
		t.counter = 0;
	};
	t.counter += 1;
	switch (t.state) {
		case PATROL:
			if (sees(t)) {
				t.aim = ninja.pos;
				set_state(PREFIRE);
				event(t.type == CHAIN_GUN_DRONE ? "gun_start"
								: (t.type == FORCE_FIELD_DRONE ? "force_ready" : "laser_charge"),
						t.pos);
			} else if (move(t)) {
				choose(t);
			}
			break;
		case PREFIRE:
			if (t.counter > t.prefire_ticks) {
				if (t.type == LASER_DRONE) {
					event("laser", t.pos);
				} else if (t.type == FORCE_FIELD_DRONE) {
					event("force", t.pos);
				} else {
					t.from_aim = ninja.pos;
					t.to_aim = ninja.pos + ninja.velocity * 0.3f;
				}
				set_state(FIRE);
			}
			break;
		case FIRE:
			if (t.type == LASER_DRONE) {
				t.length = shoot(t.pos, (t.aim - t.pos).normalized(), LASER);
			} else if (t.type == CHAIN_GUN_DRONE && t.counter % 9 == 0) {
				t.aim = t.from_aim.lerp(t.to_aim, float(double(t.counter) / t.fire_ticks));
				t.shot_dir = (t.aim - t.pos).normalized();
				t.length = shoot(t.pos, t.shot_dir, CHAIN_GUN);
				t.fired = true;
				event("bullet", t.pos);
			}
			if (t.counter > t.fire_ticks) {
				if (t.type == CHAIN_GUN_DRONE) {
					event("gun_stop", t.pos);
				}
				set_state(COOLDOWN);
			}
			break;
		case COOLDOWN:
			if (t.counter > t.cooldown_ticks) {
				set_state(PATROL);
			}
			break;
	}
}

// ---- Objetos: contato ----

void NativeSim::collide(int index, Body &who) {
	Thing &t = things[index];
	const Vector2 &at = who.pos;
	switch (t.type) {
		case GOLD:
			if (t.active && touches(at, who.radius, t.pos, 0.2)) {
				t.active = false;
				ninja.gold += 1;
				gold_taken += 1;
				ticking.push_back(index);
				event("gold", t.pos);
			}
			break;
		case MINE:
			if (t.active && touches(at, who.radius, t.pos, 0.1)) {
				t.active = false;
				event("explosion", t.pos);
				kill(EXPLOSION, t.pos, 4.0, Vector2(), who.pos);
			}
			break;
		case LAUNCH_PAD: {
			Vector2 offset = who.pos - t.pos;
			if (t.normal.dot(offset) < 0.0f || double(offset.length_squared()) >= 0.64
					|| t.normal.dot(offset - t.normal * float(who.radius)) > 0.0f) {
				return;
			}
			double lift = t.normal.y > 0.0f ? 1.0 + std::fabs(double(t.normal.y)) : 1.0;
			launch(who, Vector2(float(double(t.normal.x) * 8.5), float(double(t.normal.y) * 8.5 * lift)));
			t.counter = 0;
			event("launch", t.pos);
		} break;
		case BOUNCE_BLOCK: {
			Vector2 offset = who.pos - t.pos;
			Vector2 overlap = Vector2(1, 1) * float(who.radius + 0.4) - offset.abs();
			if (overlap.x <= 0.0f || overlap.y <= 0.0f) {
				return;
			}
			Vector2 normal(offset.x >= 0.0f ? 1.0f : -1.0f, 0.0f);
			double depth = overlap.x;
			if (overlap.y < overlap.x) {
				normal = Vector2(0.0f, offset.y >= 0.0f ? 1.0f : -1.0f);
				depth = overlap.y;
			}
			t.pos -= normal * 0.8f * float(depth);
			push(who, normal, 0.2 * depth, who.velocity + normal * 0.2f * float(depth) / FDT);
		} break;
		case ONE_WAY: {
			Vector2 offset = who.pos - t.pos;
			if (std::fabs(double(offset.x)) >= who.radius + 0.5 || std::fabs(double(offset.y)) >= who.radius + 0.5) {
				return;
			}
			double into = who.velocity.dot(t.normal);
			bool sideways = std::fabs(double(t.normal.x)) > 0.9;
			if (into > (sideways ? 0.02 : 0.0)) {
				return;
			}
			if (double(t.normal.dot(who.prev_pos - t.pos)) < who.radius - 0.05) {
				return;
			}
			double depth = who.radius - double(t.normal.dot(offset)) - (sideways ? 0.01 : 0.0);
			if (depth <= (sideways ? -0.05 : 0.0)) {
				return;
			}
			push(who, t.normal, depth, who.velocity - t.normal * float(into) * 0.95f);
		} break;
		case EXIT_DOOR:
			if (!t.open) {
				if (touches(at, who.radius, t.switch_pos, 0.4)) {
					t.open = true;
					event("exit_open", t.pos);
				}
			} else if (touches(at, who.radius, t.pos, 0.7)) {
				if (ninja.status == ALIVE) {
					ninja.status = WON;
					ninja.win_pos = t.pos;
				}
				event("win", t.pos);
			}
			break;
		case NORMAL_DOOR:
		case LOCKED_DOOR:
		case TRAP_DOOR:
			if (t.type == NORMAL_DOOR) {
				if (touches(at, who.radius, t.center, 0.42)) {
					if (t.closed) {
						event("door_open", t.center);
					}
					set_door(t, false);
					t.counter = 0;
				}
			} else if (!t.used && touches(at, who.radius, t.switch_pos, 0.4)) {
				t.used = true;
				t.counter = 0;
				set_door(t, t.type == TRAP_DOOR);
				event(t.closed ? "door_trap" : "door_unlock", t.center);
			}
			break;
		case HINT_SWITCH:
			if (t.active && touches(at, who.radius, t.pos, 0.1)) {
				t.active = false;
				t.counter = 0;
				event("hint", t.pos);
				Array(events[events.size() - 1]).push_back(t.hint);
			}
			break;
		case LASER_DOOR: {
			if (!t.powered || !who.is_ninja) {
				return;
			}
			// ends(): center -/+ side.orthogonal() * 0.5
			Vector2 across(t.side_dir.y, -t.side_dir.x);
			Vector2 closest = closest_on_segment(who.pos, t.center - across * 0.5f, t.center + across * 0.5f);
			if (double(closest.distance_squared_to(who.pos)) < who.radius * who.radius) {
				kill(ELECTRIC, t.center, 3.0, Vector2(), who.pos);
			}
		} break;
		case FLOOR_GUARD: {
			Vector2 center = t.pos - Vector2(0.0f, 0.2f);
			if (touches(at, who.radius, center, 0.3)) {
				kill(ELECTRIC, center, 4.0, Vector2(), who.pos);
			}
		} break;
		case THWUMP: {
			Vector2 side_dir(-t.normal.y, t.normal.x);
			Vector2 to_ninja = who.pos - t.pos;
			double front = to_ninja.dot(t.normal);
			double side = to_ninja.dot(side_dir);
			double half = who.radius + 0.4;
			if (std::fabs(front) >= half || std::fabs(side) >= half) {
				return;
			}
			if (std::fabs(side) > std::fabs(front)) {
				double side_speed = who.velocity.dot(side_dir);
				if (side_speed * side < 0.0) {
					push(who, side_dir * float(signd(side)), half - std::fabs(side),
							who.velocity - side_dir * float(side_speed));
				}
			} else if (front < 0.0) {
				kill(ELECTRIC, t.pos - t.normal * 0.4f, 4.0, Vector2(), who.pos);
			} else {
				double face = t.state == 0 ? -7.14 : (t.state == 1 ? 2.857 : 0.0);
				double into = who.velocity.dot(t.normal);
				if (into < face) {
					push(who, t.normal, half - front, who.velocity + t.normal * float(face - into));
				}
			}
		} break;
		case HOMING_TURRET:
			if (t.state == 2 && touches(at, who.radius, t.missile, 0.0)) {
				event("missile_explosion", t.missile);
				kill(EXPLOSION, t.missile, 4.0, Vector2(), who.pos);
				t.state = 0;
				t.counter = 0;
			}
			break;
		case ZAP_DRONE:
		case ZAP_CHASER:
			if (touches(at, who.radius, t.pos, 0.375)) {
				kill(ELECTRIC, t.pos, 8.0, Vector2(), who.pos);
			}
			break;
		case FORCE_FIELD_DRONE:
			if (t.state == 2 && who.is_ninja && who.pos != t.pos && sees(t)) {
				launch(ninja, (who.pos - t.pos).normalized() * 10.0f);
			}
			break;
	}
}

// ---- Passo e espelho ----

void NativeSim::setup(Object *new_sim, const Ref<RefCounted> &blow) {
	sim = new_sim;
	blow_mirror = blow;
	Object *sim_world = sim->get("world");
	world = Ref<NativeWorld>(Object::cast_to<NativeWorld>(sim_world->get("native")));
	Object *level = sim->get("level");
	width = level->get("width");
	height = level->get("height");
	tiles = level->get("tiles");
	ninja_mirror = sim->get("ninja");
	ninja = Ninja();
	ninja.is_ninja = true;
	ninja.radius = RADIUS;
	ninja.pos = ninja_mirror->get("pos");
	ninja.prev_pos = ninja_mirror->get("prev_pos");
	events = sim->get("events");

	Array objects = sim->get("objects");
	things.assign(objects.size(), Thing());
	ticking.clear();
	deadly.clear();
	near.clear();
	for (int i = 0; i < objects.size(); i++) {
		Thing &t = things[i];
		Object *o = objects[i];
		t.mirror = o;
		t.type = o->get("type");
		t.pos = o->get("pos");
		t.state = o->get("state");
		t.counter = o->get("counter");
		t.active = o->get("active");
		t.deadly = o->get("touches_dead");
		switch (t.type) {
			case LAUNCH_PAD:
			case ONE_WAY:
				t.normal = o->get("normal");
				break;
			case BOUNCE_BLOCK:
				t.home = o->get("home");
				t.prev = o->get("prev");
				break;
			case EXIT_DOOR:
				t.switch_pos = o->get("switch_pos");
				break;
			case NORMAL_DOOR:
			case LOCKED_DOOR:
			case TRAP_DOOR: {
				t.switch_pos = o->get("switch_pos");
				t.side = o->get("side");
				t.center = o->get("center");
				t.edges = o->get("edges");
				t.door = t.edges->get("index");
				t.closed = t.edges->get("closed");
			} break;
			case HINT_SWITCH:
				t.hint = o->get("hint");
				break;
			case LASER_DOOR:
				t.side_dir = o->get("side");
				t.center = o->get("center");
				t.powered = o->get("powered");
				break;
			case FLOOR_GUARD:
				t.side = o->get("side");
				break;
			case THWUMP:
				t.normal = o->get("normal");
				t.base = o->get("base");
				break;
			case GAUSS_TURRET:
				t.aim = o->get("aim");
				t.charge = o->get("charge");
				t.speed = o->get("speed");
				break;
			case HOMING_TURRET:
				t.dir_way = o->get("dir");
				break;
			case ROTATING_TURRET:
				t.angle = o->get("angle");
				t.spin = o->get("spin");
				break;
			case ZAP_DRONE:
			case ZAP_CHASER:
			case LASER_DRONE:
			case CHAIN_GUN_DRONE:
			case FORCE_FIELD_DRONE:
				t.mode = o->get("mode");
				t.dir = o->get("dir");
				t.target = o->get("target");
				t.speed = o->get("speed");
				t.alternate = o->get("alternate");
				if (t.type == CHAIN_GUN_DRONE) {
					t.shot_dir = o->get("shot_dir");
				}
				if (t.type >= LASER_DRONE) {
					t.prefire_ticks = o->get("prefire_ticks");
					t.fire_ticks = o->get("fire_ticks");
					t.cooldown_ticks = o->get("cooldown_ticks");
				}
				break;
		}
		if (!is_fixed(t.type)) {
			ticking.push_back(i);
		}
		if (t.deadly) {
			deadly.push_back(i);
		}
	}
}

void NativeSim::explode() {
	if (ninja.status != WON) {
		kill(EXPLOSION, ninja.pos, 4.0, Vector2(), ninja.pos);
		exploded = true;
	}
}

void NativeSim::kill_ninja(int cause, Vector2 at, double force, Vector2 velocity, Vector2 touched) {
	kill(cause, at, force, velocity, touched);
}

void NativeSim::step(double axis, bool jump_button) {
	events.clear();
	if (exploded) {
		event("explosion", ninja.pos);
		exploded = false;
	}
	gold_taken = 0;
	bool was_alive = ninja.status == ALIVE;
	ninja.jump_pressed = ninja.jump_pressed || (jump_button && !ninja.jump_held);
	ninja.jump_held = jump_button;
	ninja.axis = axis;
	int64_t ninja_events_from = events.size();
	ninja_tick();
	// os do ninja ("jump" e "land") so entram na lista no fim, como no GDScript
	Array own;
	while (events.size() > ninja_events_from) {
		own.push_back(events.pop_at(ninja_events_from));
	}
	if (was_alive && ninja.status == DEAD) {
		event("death", ninja.pos);
	}
	// o ouro apanhado neste passo so comeca a contar no proximo
	for (size_t i = 0; i < ticking.size(); i++) {
		tick(ticking[i]);
	}
	Array dead_points;
	std::vector<Body> points;
	std::vector<Object *> point_mirrors;
	if (ninja.status == ALIVE) {
		int cx = int(std::floor(ninja.pos.x)), cy = int(std::floor(ninja.pos.y));
		int64_t key = int64_t(cx) << 32 | uint32_t(cy);
		auto found = near.find(key);
		if (found == near.end()) {
			Rect2 area = Rect2(float(cx), float(cy), 1, 1).grow(FIXED_REACH + 1.0);
			std::vector<int> list;
			for (int i = 0; i < int(things.size()); i++) {
				if (!is_fixed(things[i].type) || area.has_point(things[i].pos)) {
					list.push_back(i);
				}
			}
			found = near.emplace(key, std::move(list)).first;
		}
		for (int i : found->second) {
			collide(i, ninja);
		}
	} else if (ninja.status == DEAD) {
		dead_points = sim->get("dead_points");
		for (int i = 0; i < dead_points.size(); i++) {
			Object *o = dead_points[i];
			Body body;
			body.pos = o->get("pos");
			body.prev_pos = o->get("prev_pos");
			body.velocity = o->get("velocity");
			body.radius = o->get("radius");
			points.push_back(body);
			point_mirrors.push_back(o);
		}
		if (!points.empty()) {
			Rect2 area(points[0].pos, Vector2());
			for (const Body &p : points) {
				area.expand_to(p.pos);
			}
			area = area.grow(DEAD_MARGIN);
			std::vector<Body> before = points;
			for (int i : deadly) {
				if (!is_fixed(things[i].type) || area.has_point(things[i].pos)) {
					for (Body &p : points) {
						collide(i, p);
					}
				}
			}
			for (size_t i = 0; i < points.size(); i++) {
				if (points[i].pos != before[i].pos || points[i].prev_pos != before[i].prev_pos
						|| points[i].velocity != before[i].velocity) {
					point_mirrors[i]->set("pos", points[i].pos);
					point_mirrors[i]->set("prev_pos", points[i].prev_pos);
					point_mirrors[i]->set("velocity", points[i].velocity);
				}
			}
		}
	}
	collide_world();
	for (int i = 0; i < own.size(); i++) {
		Array e = own[i];
		e[1] = ninja.pos;
		events.push_back(e);
	}
	sim->set("gold_taken", gold_taken);
	publish_ninja();
	for (int i : ticking) {
		publish(things[i]);
	}
	for (int i = 0; i < int(things.size()); i++) {  // os parados so mudam quando tocados
		if (is_fixed(things[i].type)) {
			publish(things[i]);
		}
	}
}

void NativeSim::publish_ninja() {
	Object *o = ninja_mirror;
	const Ninja &n = ninja;
	seen.pos.push(o, "pos", n.pos);
	seen.prev_pos.push(o, "prev_pos", n.prev_pos);
	seen.velocity.push(o, "velocity", n.velocity);
	seen.win_pos.push(o, "win_pos", n.win_pos);
	seen.wall_normal.push(o, "wall_normal", n.wall_normal);
	seen.floor_normal.push(o, "floor_normal", n.floor_normal);
	seen.jump_dir.push(o, "jump_dir", n.jump_dir);
	seen.state.push(o, "state", n.state);
	seen.status.push(o, "status", n.status);
	seen.death.push(o, "death", n.death);
	seen.state_ticks.push(o, "state_ticks", n.state_ticks);
	seen.gold.push(o, "gold", n.gold);
	seen.facing_left.push(o, "facing_left", n.facing_left);
	seen.in_air.push(o, "in_air", n.in_air);
	seen.heavy.push(o, "heavy", n.heavy);
	seen.touching_wall.push(o, "touching_wall", n.touching_wall);
	seen.angle.push(o, "angle", n.angle);
	if (n.has_blow) {
		blow_mirror->set("cause", n.blow.cause);
		blow_mirror->set("at", n.blow.at);
		blow_mirror->set("force", n.blow.force);
		blow_mirror->set("velocity", n.blow.velocity);
		blow_mirror->set("touched", n.blow.touched);
		o->set("blow", blow_mirror);
		blow_shown = true;
	} else if (blow_shown) {
		o->set("blow", Variant());
		blow_shown = false;
	}
}

void NativeSim::publish(Thing &t) {
	Object *o = t.mirror;
	t.seen.state.push(o, "state", t.state);
	t.seen.counter.push(o, "counter", t.counter);
	t.seen.active.push(o, "active", t.active);
	t.seen.pos.push(o, "pos", t.pos);
	switch (t.type) {
		case BOUNCE_BLOCK:
			t.seen.prev.push(o, "prev", t.prev);
			break;
		case EXIT_DOOR:
			t.seen.open.push(o, "open", t.open);
			break;
		case NORMAL_DOOR:
		case LOCKED_DOOR:
		case TRAP_DOOR:
			t.seen.used.push(o, "used", t.used);
			t.seen.closed.push(t.edges, "closed", t.closed);
			break;
		case LASER_DOOR:
			t.seen.powered.push(o, "powered", t.powered);
			break;
		case FLOOR_GUARD:
			t.seen.moving.push(o, "moving", t.moving);
			t.seen.side.push(o, "side", t.side);
			t.seen.target.push(o, "target", t.target);
			break;
		case THWUMP:
			t.seen.travel.push(o, "travel", t.travel);
			t.seen.offset.push(o, "offset", t.offset);
			break;
		case GAUSS_TURRET:
			t.seen.aim.push(o, "aim", t.aim);
			t.seen.charge.push(o, "charge", t.charge);
			t.seen.speed.push(o, "speed", t.speed);
			t.seen.shot_length.push(o, "shot_length", t.shot_length);
			break;
		case HOMING_TURRET:
			t.seen.missile.push(o, "missile", t.missile);
			t.seen.dir_way.push(o, "dir", t.dir_way);
			t.seen.speed.push(o, "speed", t.speed);
			t.seen.accel.push(o, "accel", t.accel);
			break;
		case ROTATING_TURRET:
			t.seen.angle.push(o, "angle", t.angle);
			t.seen.length.push(o, "length", t.length);
			break;
		case CHAIN_GUN_DRONE:
			t.seen.from_aim.push(o, "from_aim", t.from_aim);
			t.seen.to_aim.push(o, "to_aim", t.to_aim);
			t.seen.shot_dir.push(o, "shot_dir", t.shot_dir);
			t.seen.fired.push(o, "fired", t.fired);
			[[fallthrough]];
		case LASER_DRONE:
			t.seen.length.push(o, "length", t.length);
			[[fallthrough]];
		case FORCE_FIELD_DRONE:
			t.seen.aim.push(o, "aim", t.aim);
			[[fallthrough]];
		case ZAP_DRONE:
		case ZAP_CHASER:
			t.seen.dir.push(o, "dir", t.dir);
			t.seen.target.push(o, "target", t.target);
			t.seen.speed.push(o, "speed", t.speed);
			t.seen.alternate.push(o, "alternate", t.alternate);
			break;
	}
}

void NativeSim::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "sim", "blow"), &NativeSim::setup);
	ClassDB::bind_method(D_METHOD("explode"), &NativeSim::explode);
	ClassDB::bind_method(D_METHOD("kill_ninja", "cause", "at", "force", "velocity", "touched"), &NativeSim::kill_ninja);
	ClassDB::bind_method(D_METHOD("step", "axis", "jump"), &NativeSim::step);
}
