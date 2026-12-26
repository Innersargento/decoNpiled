#include "world.h"

static int clampi(int v, int low, int high) { return v < low ? low : (v > high ? high : v); }

NativeWorld::Edge NativeWorld::make_edge(Vector2 from, Vector2 to) {
	Edge e;
	e.start = from;
	e.end = to;
	e.length = from.distance_to(to);
	e.dir = (to - from) / real_t(e.length);
	e.normal = Vector2(-e.dir.y, e.dir.x);
	return e;
}

void NativeWorld::setup(int new_width, int new_height, const PackedVector2Array &points) {
	width = new_width;
	height = new_height;
	edges.clear();
	doors.clear();
	cells.assign(width * height, {});
	for (int i = 0; i + 1 < points.size(); i += 2) {
		Edge e = make_edge(points[i], points[i + 1]);
		Vector2 low = e.start.min(e.end) - Vector2(1, 1) * real_t(0.001);
		Vector2 high = e.start.max(e.end) + Vector2(1, 1) * real_t(0.001);
		int x0 = MAX(int(std::floor(low.x)), 0), x1 = MIN(int(std::floor(high.x)), width - 1);
		int y0 = MAX(int(std::floor(low.y)), 0), y1 = MIN(int(std::floor(high.y)), height - 1);
		for (int y = y0; y <= y1; y++) {
			for (int x = x0; x <= x1; x++) {
				cells[y * width + x].push_back(int(edges.size()));
			}
		}
		edges.push_back(e);
	}
}

int NativeWorld::add_door(const PackedVector2Array &points) {
	Door door;
	door.edges[0] = make_edge(points[0], points[1]);
	door.edges[1] = make_edge(points[2], points[3]);
	doors.push_back(door);
	return int(doors.size()) - 1;
}

void NativeWorld::set_closed(int door, bool closed) {
	if (door >= 0 && door < int(doors.size())) {
		doors[door].closed = closed;
	}
}

void NativeWorld::deeper(const Edge &edge, Vector2 pos, double radius, Vector2 velocity) {
	Vector2 offset = pos - edge.start;
	double side = edge.normal.dot(offset);
	if (side <= 0.0 || side >= radius || velocity.dot(edge.normal) >= 0.0) {
		return;
	}
	Vector2 span = edge.end - edge.start;
	double part = clampd(double(span.dot(offset)) / double(span.dot(span)), 0.0, 1.0);
	Vector2 push = pos - (edge.start + span * real_t(part));
	double distance = push.length();
	if (distance >= radius || (has_contact && radius - distance <= contact_d)) {
		return;
	}
	push = distance > 0.0 ? push / real_t(distance) : edge.normal;
	if (velocity.dot(push) >= 0.0) {
		return;
	}
	has_contact = true;
	contact_n = push;
	contact_d = radius - distance;
}

bool NativeWorld::deepest_contact(Vector2 pos, double radius, Vector2 velocity) {
	has_contact = false;
	int x0 = clampi(int(std::floor(pos.x - radius)), 0, width - 1);
	int x1 = clampi(int(std::floor(pos.x + radius)), 0, width - 1);
	int y0 = clampi(int(std::floor(pos.y - radius)), 0, height - 1);
	int y1 = clampi(int(std::floor(pos.y + radius)), 0, height - 1);
	for (int y = y0; y <= y1; y++) {
		for (int x = x0; x <= x1; x++) {
			for (int i : cells[y * width + x]) {
				deeper(edges[i], pos, radius, velocity);
			}
		}
	}
	for (const Door &door : doors) {
		if (door.closed) {
			deeper(door.edges[0], pos, radius, velocity);
			deeper(door.edges[1], pos, radius, velocity);
		}
	}
	return has_contact;
}

double NativeWorld::ray_edge(const Edge &edge, Vector2 from, Vector2 dir, double max_length, bool two_sided) {
	double approach = edge.normal.dot(dir);
	double side = edge.normal.dot(from - edge.start);
	if (approach >= 0.0 || side < 0.0) {
		if (!two_sided || approach <= 0.0 || side > 0.0) {
			return INFINITY;
		}
	}
	double distance = -side / approach;
	if (distance > max_length) {
		return INFINITY;
	}
	double along = edge.dir.dot(from + dir * real_t(distance) - edge.start);
	return along >= 0.0 && along <= edge.length ? distance : INFINITY;
}

Vector2 NativeWorld::hit_normal(Vector2 from, Vector2 to) const {
	double length = from.distance_to(to);
	if (length <= 0.0) {
		return Vector2();
	}
	Vector2 dir = (to - from) / real_t(length);
	double best = INFINITY;
	Vector2 normal;
	auto test = [&](const Edge &edge) {
		double distance = ray_edge(edge, from, dir, length, false);
		if (distance < best) {
			best = distance;
			normal = edge.normal;
		}
	};
	Vector2 low = from.min(to).floor().max(Vector2());
	Vector2 high = from.max(to).floor().min(Vector2(width - 1, height - 1));
	for (int y = int(low.y); y <= int(high.y); y++) {
		for (int x = int(low.x); x <= int(high.x); x++) {
			for (int i : cells[y * width + x]) {
				test(edges[i]);
			}
		}
	}
	for (const Door &door : doors) {
		if (door.closed) {
			test(door.edges[0]);
			test(door.edges[1]);
		}
	}
	return normal;
}

double NativeWorld::ray(Vector2 from, Vector2 dir, double max_length, bool two_sided) const {
	double best = INFINITY;
	for (const Door &door : doors) {
		if (door.closed) {
			best = MIN(best, ray_edge(door.edges[0], from, dir, max_length, two_sided));
			best = MIN(best, ray_edge(door.edges[1], from, dir, max_length, two_sided));
		}
	}
	int cx = int(std::floor(from.x)), cy = int(std::floor(from.y));
	int sx = dir.x > 0.0f ? 1 : -1, sy = dir.y > 0.0f ? 1 : -1;
	Vector2 next(INFINITY, INFINITY), delta(INFINITY, INFINITY);
	if (std::fabs(double(dir.x)) > 1e-7) {
		next.x = real_t((double(cx + (sx > 0 ? 1 : 0)) - double(from.x)) / double(dir.x));
		delta.x = real_t(std::fabs(1.0 / double(dir.x)));
	}
	if (std::fabs(double(dir.y)) > 1e-7) {
		next.y = real_t((double(cy + (sy > 0 ? 1 : 0)) - double(from.y)) / double(dir.y));
		delta.y = real_t(std::fabs(1.0 / double(dir.y)));
	}
	double travelled = 0.0;
	while (travelled <= max_length && travelled <= best) {
		if (cx < 0 || cy < 0 || cx >= width || cy >= height) {
			break;
		}
		for (int i : cells[cy * width + cx]) {
			best = MIN(best, ray_edge(edges[i], from, dir, max_length, two_sided));
		}
		if (next.x < next.y) {
			travelled = next.x;
			next.x += delta.x;
			cx += sx;
		} else {
			travelled = next.y;
			next.y += delta.y;
			cy += sy;
		}
	}
	return best;
}

void NativeWorld::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "width", "height", "points"), &NativeWorld::setup);
	ClassDB::bind_method(D_METHOD("add_door", "points"), &NativeWorld::add_door);
	ClassDB::bind_method(D_METHOD("set_closed", "door", "closed"), &NativeWorld::set_closed);
	ClassDB::bind_method(D_METHOD("deepest_contact", "pos", "radius", "velocity"), &NativeWorld::deepest_contact);
	ClassDB::bind_method(D_METHOD("contact_normal"), &NativeWorld::contact_normal);
	ClassDB::bind_method(D_METHOD("contact_depth"), &NativeWorld::contact_depth);
	ClassDB::bind_method(D_METHOD("hit_normal", "from", "to"), &NativeWorld::hit_normal);
	ClassDB::bind_method(D_METHOD("ray", "from", "dir", "max_length", "two_sided"), &NativeWorld::ray);
}
