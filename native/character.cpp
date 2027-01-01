#include "character.h"
#include "world.h"

#include <algorithm>

static const uint32_t SLOTS[3] = { 0xFFFF0000, 0xFF00FF00, 0xFF0000FF };

int NativeCharacter::clip_of(const String &name) const {
	auto it = clip_ids.find(std::string(name.utf8().get_data()));
	return it == clip_ids.end() ? 0 : it->second;
}

bool NativeCharacter::parse(const PackedByteArray &bytes, const Callable &load_texture) {
	Reader s{ bytes.ptr(), bytes.size() };
	if (bytes.size() < 12 || s.u32() != 0x43484152) {
		return false;
	}
	int version = s.i32();
	if (version > 3) {
		return false;
	}
	int count = s.i32();
	for (int i = 0; i < count; i++) {
		parents.push_back(s.i32());
		s.text(s.u8());
		int children = s.i32();
		for (int k = 0; k < children; k++) {
			s.i32();
		}
	}
	count = s.i32();
	for (int i = 0; i < count; i++) {
		s.f32();
		s.f32();
	}
	count = s.i32();
	for (int i = 0; i < count; i++) {
		std::string name = s.text(s.u8());
		Clip clip;
		clip.mode = s.i32();
		clip.speed = s.f32();
		int tracks = s.i32();
		for (int t = 0; t < tracks; t++) {
			std::vector<Key> keys;
			int n = s.i32();
			for (int k = 0; k < n; k++) {
				Key key;
				key.time = s.f32();
				key.length = s.f32();
				key.angle = s.f32();
				key.layer = s.i32();
				if (version >= 2) {
					key.alpha = s.f32();
					key.scale = s.vec2();
				}
				clip.duration = MAX(clip.duration, key.time);
				keys.push_back(key);
			}
			clip.tracks.push_back(keys);
		}
		if (version >= 3) {
			s.i32();
		}
		if (clip_ids.count(name)) {
			clips[clip_ids[name]] = clip;
		} else {
			clip_ids[name] = int(clips.size());
			clips.push_back(clip);
		}
	}
	count = s.i32();
	for (int i = 0; i < count; i++) {
		Shape shape;
		bool polygon = s.i32() == 1;
		float m[6];
		for (float &v : m) {
			v = s.f32();
		}
		Vector2 size = s.vec2();
		shape.transform = Transform2D(m[0], m[2], m[1], m[3], m[4], m[5]);
		shape.bone = s.i32();
		s.bits(2);
		shape.scale_x = s.u8() != 0;
		shape.scale_y = s.u8() != 0;
		s.text(s.u8());
		if (!polygon) {
			size.y = -size.y;
			shape.transform = shape.transform * Transform2D(0.0, size, 0.0, Vector2());
			shape.texture = load_texture.call(String(s.text(s.u8()).c_str()));
			shapes.push_back(shape);
			continue;
		}
		shape.transform = shape.transform * Transform2D(0.0, size, 0.0, Vector2());
		std::vector<Vector2> points;
		int n = s.i32();
		for (int k = 0; k < n; k++) {
			points.push_back(s.vec2());
		}
		n = s.i32();
		for (int k = 0; k < n; k++) {
			for (int c = 0; c < 3; c++) {
				int index = s.i32();
				if (index < 0 || index >= int(points.size())) {
					return false;
				}
				shape.indices.push_back(shape.points.size());
				shape.points.push_back(points[index]);
			}
			shape.colors.push_back(s.u32());
		}
		if (points.empty()) {
			return false;
		}
		shape.area = Rect2(points[0], Vector2());
		for (Vector2 p : points) {
			shape.area = shape.area.expand(p);
		}
		shapes.push_back(shape);
	}
	if (clips.empty()) {
		return false;
	}
	std::vector<int> order(shapes.size());
	for (size_t i = 0; i < order.size(); i++) {
		order[i] = int(i);
	}
	std::sort(order.begin(), order.end(), [&](int a, int b) {
		int la = clips[0].tracks[shapes[a].bone][0].layer, lb = clips[0].tracks[shapes[b].bone][0].layer;
		return la != lb ? la > lb : a > b;
	});
	std::vector<Shape> sorted;
	for (int i : order) {
		sorted.push_back(shapes[i]);
	}
	shapes = sorted;
	return true;
}

double NativeCharacter::duration(const String &anim) const {
	auto it = clip_ids.find(std::string(anim.utf8().get_data()));
	if (it == clip_ids.end() || clips[it->second].speed <= 0.0) {
		return 0.0;
	}
	return clips[it->second].duration / clips[it->second].speed;
}

double NativeCharacter::speed(const String &anim) const { return clips[clip_of(anim)].speed; }

Pose NativeCharacter::sample(const std::vector<Key> &track, double time) {
	Pose out;
	const Key *a = &track[0], *b = a;
	for (const Key &key : track) {
		b = &key;
		if (key.time >= time) {
			break;
		}
		a = &key;
	}
	double t = b->time > a->time ? clampd((time - a->time) / (b->time - a->time), 0.0, 1.0) : 0.0;
	out.transform = Transform2D(real_t(Math::lerp_angle(a->angle, b->angle, t)), Vector2());
	out.length = lerpd(a->length, b->length, t);
	out.layer = a->layer;
	out.alpha = lerpd(a->alpha, b->alpha, t);
	out.scale = a->scale.lerp(b->scale, real_t(t));
	return out;
}

void NativeCharacter::pose(const String &anim, double value, std::vector<Pose> &out) const {
	const Clip &clip = clips[clip_of(anim)];
	double time = value * clip.speed;
	switch (clip.mode) {
		case 0:
			time = clampd(time, 0.0, clip.duration);
			break;
		case 1:
			time = clip.duration > 0.0 ? Math::fposmod(time, clip.duration) : 0.0;
			break;
		case 2:
			time = clampd(time, 0.0, 1.0) * clip.duration;
			break;
	}
	out.resize(parents.size());
	for (size_t i = 0; i < parents.size(); i++) {
		Pose p = sample(clip.tracks[i], time);
		real_t turn = p.transform.get_rotation();
		if (parents[i] < 0) {
			p.transform = Transform2D();
			p.layer = 0;
		} else {
			const Pose &parent = out[parents[i]];
			p.transform = parent.transform * Transform2D(turn, Vector2(real_t(parent.length), 0.0));
		}
		out[i] = p;
	}
}

Rect2 NativeCharacter::bounds_of(const std::vector<Pose> &poses) const {
	Rect2 out;
	for (const Shape &shape : shapes) {
		const Pose &p = poses[shape.bone];
		if (p.alpha <= 0.0 || (shape.points.is_empty() && shape.texture.is_null())) {
			continue;
		}
		Rect2 area = shape.texture.is_null() ? shape.area : Rect2(-0.5, -0.5, 1, 1);
		Vector2 size(shape.scale_x ? p.scale.x : 1.0f, shape.scale_y ? p.scale.y : 1.0f);
		Rect2 rect = (p.transform * shape.transform).xform(Transform2D(0.0, size, 0.0, Vector2()).xform(area));
		out = out.has_area() ? out.merge(rect) : rect;
	}
	return out;
}

void NativeCharacter::paint(Shape &shape, const std::vector<Color> &colors, double alpha) {
	if (shape.painted_alpha == alpha && shape.painted_with == colors) {
		return;
	}
	shape.painted_alpha = alpha;
	shape.painted_with = colors;
	shape.painted.resize(shape.colors.size() * 3);
	for (size_t face = 0; face < shape.colors.size(); face++) {
		uint32_t value = shape.colors[face];
		Color color((value >> 16 & 255) / 255.0f, (value >> 8 & 255) / 255.0f, (value & 255) / 255.0f, (value >> 24) / 255.0f);
		for (size_t slot = 0; slot < 3 && slot < colors.size(); slot++) {
			if (SLOTS[slot] == value) {
				color = colors[slot];
			}
		}
		color.a *= real_t(alpha);
		for (int k = 0; k < 3; k++) {
			shape.painted.set(face * 3 + k, color);
		}
	}
}

void NativeCharacter::add_poses(Batch &batch, RID canvas, Transform2D base, const std::vector<Pose> &poses, const Array &colors) {
	RenderingServer *server = RenderingServer::get_singleton();
	std::vector<Color> suit;
	for (int i = 0; i < colors.size(); i++) {
		suit.push_back(colors[i]);
	}
	for (Shape &shape : shapes) {
		const Pose &p = poses[shape.bone];
		if (p.alpha <= 0.0 || (shape.texture.is_null() && shape.points.is_empty())) {
			continue;
		}
		Vector2 size(shape.scale_x ? p.scale.x : 1.0f, shape.scale_y ? p.scale.y : 1.0f);
		Transform2D at = base * p.transform * shape.transform * Transform2D(0.0, size, 0.0, Vector2());
		if (shape.texture.is_valid()) {
			batch.flush(canvas);  // a ordem das partes e a ordem de quem cobre quem
			server->canvas_item_add_set_transform(canvas, at);
			server->canvas_item_add_texture_rect(canvas, Rect2(-0.5, -0.5, 1, 1), shape.texture->get_rid(), false,
					Color(1, 1, 1, real_t(p.alpha)));
			server->canvas_item_add_set_transform(canvas, Transform2D());
		} else {
			paint(shape, suit, p.alpha);
			int first = int(batch.points.size());
			for (int i = 0; i < shape.points.size(); i++) {
				batch.points.push_back(at.xform(shape.points[i]));
			}
			batch.painted.append_array(shape.painted);
			for (int i = 0; i < shape.indices.size(); i++) {
				batch.indices.push_back(first + shape.indices[i]);
			}
		}
	}
}

void NativeCharacter::Batch::flush(RID canvas) {
	if (!indices.is_empty()) {
		RenderingServer::get_singleton()->canvas_item_add_triangle_array(canvas, indices, points, painted);
		indices.clear();
		points.clear();
		painted.clear();
	}
}

void NativeCharacter::draw_poses(RID canvas, Transform2D base, const std::vector<Pose> &poses, const Array &colors) {
	Batch batch;
	add_poses(batch, canvas, base, poses, colors);
	batch.flush(canvas);
}

void NativeCharacter::draw_into(Batch &batch, RID canvas, Transform2D base, const String &anim, double value) {
	pose(anim, value, scratch);
	add_poses(batch, canvas, base, scratch, Array());
}

void NativeCharacter::draw(RID canvas, Transform2D base, const String &anim, double value) {
	pose(anim, value, scratch);
	draw_poses(canvas, base, scratch, Array());
}

void NativeCharacter::_bind_methods() {
	ClassDB::bind_method(D_METHOD("parse", "bytes", "load_texture"), &NativeCharacter::parse);
	ClassDB::bind_method(D_METHOD("duration", "anim"), &NativeCharacter::duration);
	ClassDB::bind_method(D_METHOD("speed", "anim"), &NativeCharacter::speed);
	ClassDB::bind_method(D_METHOD("draw", "canvas", "base", "anim", "value"), &NativeCharacter::draw);
}

// --- Corpo ---

static const int PHYSICAL = 1, DETACHED = 2, ITERATIONS = 4;
static const double GRAVITY = 10.0, DRAG = 0.3, BOUNCE = 0.6, NEAR_SIZE = 0.2, NEAR_BOOST = 2.0, BLAST_NEAR = 0.2;

void NativeBody::setup(const Ref<NativeCharacter> &new_character) {
	character = new_character;
	by_bone.assign(character->parents.size(), -1);
}

void NativeBody::reindex() {
	std::fill(by_bone.begin(), by_bone.end(), -1);
	for (size_t i = 0; i < links.size(); i++) {
		by_bone[links[i].bone] = int(i);
	}
}

void NativeBody::step(const Ref<NativeWorld> &world, Transform2D base, const String &anim, double value, Vector2 push,
		Vector2 center) {
	std::swap(last, poses);
	character->pose(anim, value, poses);
	for (Pose &p : poses) {
		p.transform = base * p.transform;
	}
	if (last.empty()) {
		last = poses;
	}
	for (int i = 0; i < int(poses.size()); i++) {
		int link = link_of(i);
		if (poses[i].layer & PHYSICAL) {
			if (link < 0) {
				link = add_link(i, last[i], push, center);
			}
			if (poses[i].layer & DETACHED) {
				detach(link);
			}
		} else if (link >= 0) {
			int a = links[link].a, b = links[link].b;
			release(a);
			release(b);
		}
	}
	simulate(**world);
	for (const Link &link : links) {
		Vector2 a = points[link.a].pos;
		Vector2 along = points[link.b].pos - a;
		poses[link.bone].transform = Transform2D(along.angle(), a);
		poses[link.bone].length = along.length();
	}
}

void NativeBody::simulate(const NativeWorld &world) {
	hits.clear();
	const real_t dt = real_t(DT);
	for (Point &p : points) {
		if (p.alive) {
			Vector2 speed = (p.pos - p.prev) / dt;
			Vector2 accel = Vector2(0.0, real_t(-GRAVITY)) - speed * real_t(DRAG);
			Vector2 next = p.pos + (p.pos - p.prev) + accel * dt * dt;
			p.prev = p.pos;
			p.pos = next;
		}
	}
	for (int i = 0; i < ITERATIONS; i++) {
		for (const Link &link : links) {
			solve(link);
		}
	}
	Vector2 low(1, 1);
	Vector2 high = Vector2(world.width, world.height) - low;
	for (size_t i = 0; i < points.size(); i++) {
		if (points[i].alive) {
			collide(int(i), world);
			points[i].pos = points[i].pos.clamp(low, high);
			points[i].prev = points[i].prev.clamp(low, high);
		}
	}
}

void NativeBody::solve(const Link &link) {
	bool pinned = link.parent >= 0 && link_of(link.parent) < 0;
	Point &a = points[link.a];
	Point &b = points[link.b];
	Vector2 start = pinned ? poses[link.bone].transform.get_origin() : a.pos;
	Vector2 along = b.pos - start;
	double length = along.length();
	Vector2 dir = length > 0.01 ? along / real_t(length) : Vector2(1, 0);
	Vector2 fix = dir * real_t(link.length - length) * real_t(0.5);
	if (pinned) {
		a.pos = start;
		b.pos += fix * real_t(2.0);
	} else {
		a.pos -= fix;
		b.pos += fix;
	}
}

void NativeBody::collide(int index, const NativeWorld &world) {
	Point &p = points[index];
	Vector2 move = p.pos - p.prev;
	Vector2 normal = world.hit_normal(p.prev, p.pos);
	if (normal == Vector2()) {
		return;
	}
	double into = move.dot(normal);
	p.pos = p.prev;
	if (p.reports) {
		hits.push_back({ index, p.pos, normal, -into / DT });
	}
	p.prev = p.pos - (move - normal * real_t(into) * real_t(2.0)) * real_t(BOUNCE);
}

int NativeBody::add_link(int bone, const Pose &pose, Vector2 push, Vector2 center) {
	Link link;
	link.bone = bone;
	link.parent = character->parents[bone];
	link.length = pose.length;
	int parent = link_of(link.parent);
	link.a = parent >= 0 ? links[parent].b : add_moving_point(pose.transform.get_origin(), push, center);
	link.b = add_moving_point(pose.transform.xform(Vector2(real_t(link.length), 0.0)), push, center);
	points[link.a].links++;
	points[link.b].links++;
	links.push_back(link);
	by_bone[bone] = int(links.size()) - 1;
	return by_bone[bone];
}

int NativeBody::add_moving_point(Vector2 pos, Vector2 push, Vector2 center) {
	double distance = pos.distance_squared_to(center);
	return add_point(pos, distance < NEAR_SIZE ? push * real_t(1.0 + (1.0 - distance) * NEAR_BOOST) : push);
}

int NativeBody::add_point(Vector2 pos, Vector2 push) {
	int index = 0;
	while (index < int(points.size()) && points[index].alive) {
		index++;
	}
	if (index == int(points.size())) {
		points.push_back(Point());
	}
	points[index] = Point();
	points[index].serial = ++serials;
	points[index].pos = pos;
	points[index].prev = pos - push;
	return index;
}

void NativeBody::detach(int index) {
	Link &link = links[index];
	if (link.detached) {
		return;
	}
	link.detached = true;
	link.parent = -1;
	Point old = points[link.a];
	if (old.links > 1) {
		points[link.a].links--;
		link.a = add_point(old.pos, old.prev - old.pos);
		points[link.a].links = 1;
		points[link.a].reports = false;
	}
}

void NativeBody::release(int index) {
	points[index].links--;
	if (points[index].links > 0) {
		return;
	}
	points[index].alive = false;
	points[index].links = 0;
	size_t i = 0;
	while (i < links.size()) {
		if (links[i].a == index || links[i].b == index) {
			links[i] = links.back();
			links.pop_back();
		} else {
			i++;
		}
	}
	reindex();
}

void NativeBody::blast(Vector2 center, double force) {
	for (Point &p : points) {
		Vector2 away = p.pos - center;
		double speed = force / MAX(double(away.length_squared()), BLAST_NEAR);
		p.prev -= away.normalized() * real_t(speed) * real_t(DT);
	}
}

PackedVector2Array NativeBody::focus_points(double seconds) const {
	PackedVector2Array out;
	for (const Point &p : points) {
		if (p.alive) {
			out.push_back(p.pos + (p.pos - p.prev) * real_t(seconds) / real_t(DT));
		}
	}
	return out;
}

PackedVector2Array NativeBody::get_points() const {
	PackedVector2Array out;
	for (const Point &p : points) {
		out.push_back(p.pos);
		out.push_back(p.prev);
	}
	return out;
}

PackedInt32Array NativeBody::get_states() const {
	PackedInt32Array out;
	for (const Point &p : points) {
		out.push_back(p.alive ? 1 : 0);
		out.push_back(p.serial);
	}
	return out;
}

void NativeBody::set_point(int index, Vector2 pos, Vector2 prev) {
	if (index >= 0 && index < int(points.size())) {
		points[index].pos = pos;
		points[index].prev = prev;
	}
}

PackedFloat64Array NativeBody::hit_speeds() const {
	PackedFloat64Array out;
	for (const Hit &hit : hits) {
		out.push_back(hit.point);
		out.push_back(hit.speed);
	}
	return out;
}

PackedVector2Array NativeBody::hit_places() const {
	PackedVector2Array out;
	for (const Hit &hit : hits) {
		out.push_back(hit.pos);
		out.push_back(hit.normal);
	}
	return out;
}

PackedVector2Array NativeBody::origins() const {
	PackedVector2Array out;
	for (const Pose &p : poses) {
		out.push_back(p.transform.get_origin());
	}
	return out;
}

Rect2 NativeBody::bounds() const { return poses.empty() ? Rect2() : character->bounds_of(poses); }

void NativeBody::draw(RID canvas, const Array &colors) {
	if (!poses.empty()) {
		character->draw_poses(canvas, Transform2D(), poses, colors);
	}
}

void NativeBody::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "character"), &NativeBody::setup);
	ClassDB::bind_method(D_METHOD("step", "world", "base", "anim", "value", "push", "center"), &NativeBody::step);
	ClassDB::bind_method(D_METHOD("blast", "center", "force"), &NativeBody::blast);
	ClassDB::bind_method(D_METHOD("focus_points", "seconds"), &NativeBody::focus_points);
	ClassDB::bind_method(D_METHOD("get_points"), &NativeBody::get_points);
	ClassDB::bind_method(D_METHOD("get_states"), &NativeBody::get_states);
	ClassDB::bind_method(D_METHOD("set_point", "index", "pos", "prev"), &NativeBody::set_point);
	ClassDB::bind_method(D_METHOD("hit_speeds"), &NativeBody::hit_speeds);
	ClassDB::bind_method(D_METHOD("hit_places"), &NativeBody::hit_places);
	ClassDB::bind_method(D_METHOD("origins"), &NativeBody::origins);
	ClassDB::bind_method(D_METHOD("bounds"), &NativeBody::bounds);
	ClassDB::bind_method(D_METHOD("draw", "canvas", "colors"), &NativeBody::draw);
}
