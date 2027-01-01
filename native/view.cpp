#include "view.h"

#include <godot_cpp/variant/utility_functions.hpp>

namespace {

constexpr double PI_D = 3.14159265358979323846;
constexpr double TAU_D = 6.28318530717958647693;

enum Type {
	GOLD = 0, MINE = 1, LAUNCH_PAD = 2, BOUNCE_BLOCK = 3, FLOOR_GUARD = 4, ONE_WAY = 5, THWUMP = 6,
	GAUSS_TURRET = 7, ZAP_DRONE = 8, ZAP_CHASER = 9, LASER_DRONE = 10, CHAIN_GUN_DRONE = 11,
	HOMING_TURRET = 13, EXIT_DOOR = 14, NORMAL_DOOR = 16, LOCKED_DOOR = 17, TRAP_DOOR = 19,
	HINT_SWITCH = 21, LASER_DOOR = 22, ROTATING_TURRET = 23, FORCE_FIELD_DRONE = 24,
};

constexpr int PICKUP_TICKS = 30;
constexpr int LAUNCH_TICKS = 60;

const Vector2 DIRS[4] = { Vector2(-0.0f, 1.0f), Vector2(1.0f, 0.0f), Vector2(-0.0f, -1.0f), Vector2(-1.0f, 0.0f) };

// Os moveis desenhados so em volta da propria posicao.
bool is_compact(int type) {
	return type == THWUMP || type == BOUNCE_BLOCK || type == FLOOR_GUARD || type == ZAP_DRONE || type == ZAP_CHASER
			|| type == LASER_DRONE || type == CHAIN_GUN_DRONE || type == FORCE_FIELD_DRONE || type == ROTATING_TURRET;
}

Transform2D place(double angle, Vector2 at) { return Transform2D(real_t(angle), at); }

Transform2D facing(Vector2 pos, Vector2 normal) { return place(double(normal.angle()) - PI_D * 0.5, pos); }

}  // namespace

void NativeView::setup(const Ref<NativeSim> &new_sim, const Callable &new_load_character) {
	sim = new_sim;
	load_character = new_load_character;
	angles.assign(sim->things.size(), 0.0);
	turned.assign(sim->things.size(), 0);
}

NativeCharacter *NativeView::character(const char *name) {
	Ref<NativeCharacter> &found = characters[name];
	if (found.is_null()) {
		found = load_character.call(String(name));
	}
	return found.ptr();
}

void NativeView::show(const char *name, const Transform2D &at, const char *anim, double value) {
	character(name)->draw_into(batch, canvas, at, String(anim), value);
}

double NativeView::turn(int index, Vector2 way) {
	double target = -double(way.angle());
	double from = turned[index] ? angles[index] : target;
	double angle = Math::lerp_angle(from, target, 12.0 * DT);
	angles[index] = angle;
	turned[index] = 1;
	return Math::fposmod(angle / TAU_D, 1.0);
}

void NativeView::draw_object(int index) {
	const NativeSim::Thing &t = sim->things[index];
	double seconds = t.counter * DT;
	Transform2D at = place(0.0, t.pos);
	switch (t.type) {
		case GOLD:
			if (t.active) {
				show("Gold", at, "idle");
			} else if (seconds < character("Gold")->duration("pickup")) {
				show("Gold", at, "pickup", seconds);
			}
			break;
		case MINE:
			if (t.active) {
				show("Mine", at, "idle");
			}
			break;
		case LAUNCH_PAD:
			show("LaunchPad", facing(t.pos, t.normal), "launch", seconds);
			break;
		case ONE_WAY:
			show("OneWayPlatform", facing(t.pos, t.normal), "idle");
			break;
		case THWUMP:
			show("Thwump", facing(t.pos, t.normal), "idle");
			break;
		case EXIT_DOOR:
			show("ExitDoor", at, t.open ? "open" : "idle", seconds);
			show("ExitDoorSwitch", place(0.0, t.switch_pos), t.open ? "on" : "idle", seconds);
			break;
		case NORMAL_DOOR:
		case LOCKED_DOOR:
		case TRAP_DOOR: {
			Transform2D door = place(t.side % 2 == 0 ? PI_D * 0.5 : 0.0, t.center);
			if (t.type == NORMAL_DOOR) {
				show("NormalDoor", door, t.closed ? "close" : "open", seconds);
			} else if (t.type == LOCKED_DOOR) {
				show("LockedDoor", door, t.used ? "open" : "idle", seconds);
				show("LockedDoorSwitch", place(0.0, t.switch_pos), t.used ? "on" : "idle", seconds);
			} else {
				show("TrapDoor", door, t.used ? "close" : "idle", seconds);
				show("TrapDoorSwitch", place(0.0, t.switch_pos), t.used ? "on" : "idle", seconds);
			}
		} break;
		case LASER_DOOR:
			show("LaserDoor", place(t.side_dir.angle(), t.center), "idle");
			break;
		case HINT_SWITCH:
			show("HintSwitch", at, t.active ? "idle" : "off", seconds);
			break;
		case ZAP_DRONE:
		case ZAP_CHASER:
		case LASER_DRONE:
		case CHAIN_GUN_DRONE:
		case FORCE_FIELD_DRONE: {
			Vector2 way = DIRS[t.dir];
			if (t.type >= LASER_DRONE && t.state != 0) {  // atirando: olha para o alvo
				way = t.aim - t.pos;
			}
			const char *name = t.type == ZAP_DRONE ? "ZapDrone"
					: t.type == ZAP_CHASER		   ? "ZapDroneChaser"
					: t.type == LASER_DRONE		   ? "LaserDrone"
					: t.type == CHAIN_GUN_DRONE	   ? "ChainGunDrone"
												   : "ForceFieldDrone";
			show(name, at, "idle", turn(index, way));
		} break;
		case GAUSS_TURRET:
			show("GaussTurret", at, "idle", turn(index, t.aim - t.pos));
			if (t.state == 1 || t.state == 2) {  // mirando ou para atirar
				double charged = t.state == 2 ? 1.0 : 1.0 - t.charge / 60.0;
				show("GaussTurretAim", place(0.0, t.aim), "aim", charged);
			}
			break;
		case HOMING_TURRET:
			show("HomingTurret", at, "idle", turn(index, sim->ninja.pos - t.pos));
			if (t.state == 2) {
				show("HomingMissile", place(t.dir_way.angle(), t.missile), "idle");
			}
			break;
		case ROTATING_TURRET:
			show("RotatingTurret", at, "idle",
					Math::fposmod(-double(Vector2(0.0f, 1.0f).rotated(float(t.angle)).angle()) / TAU_D, 1.0));
			break;
		case FLOOR_GUARD:
			show("FloorGuard", at, "idle");
			break;
		case BOUNCE_BLOCK:
			show("BounceBlock", at, "idle");
			break;
	}
}

void NativeView::draw(const RID &new_canvas, int from, int count, bool still, const Rect2 &area) {
	canvas = new_canvas;
	Rect2 seen = area.grow(2.0);  // COMPACT_SIZE
	bool all = still || !area.has_area();
	for (int i = from; i < from + count && i < int(sim->things.size()); i++) {
		const NativeSim::Thing &t = sim->things[i];
		if (all || seen.has_point(t.pos) || !is_compact(t.type)) {
			draw_object(i);
		}
	}
	batch.flush(canvas);
}

int64_t NativeView::look(int from, int count) const {
	uint64_t out = 0;
	for (int i = from; i < from + count && i < int(sim->things.size()); i++) {
		const NativeSim::Thing &t = sim->things[i];
		int one = t.type == GOLD ? (t.active ? 0 : MIN(t.counter, PICKUP_TICKS) + 1)
				: t.type == LAUNCH_PAD ? MIN(t.counter, LAUNCH_TICKS)
									   : (t.active ? 1 : 0);
		out = out * 31 + uint64_t(one);
	}
	return int64_t(out);
}

void NativeView::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "sim", "load_character"), &NativeView::setup);
	ClassDB::bind_method(D_METHOD("draw", "canvas", "from", "count", "still", "area"), &NativeView::draw);
	ClassDB::bind_method(D_METHOD("look", "from", "count"), &NativeView::look);
}
