#include "effects.h"

static const double TAU = 6.283185307179586;
static uint32_t random_seed = 1;

static double unit() {
	random_seed = random_seed * 0x343FDu + 0x269EC3u;
	return double(random_seed >> 16 & 0x7FFF) / 32767.0;
}
static double both() { return unit() * 2.0 - 1.0; }

typedef std::vector<Vector2> Curve;

static double sample(const Curve &curve, double at) {
	if (curve.empty()) {
		return 0.0;
	}
	if (at < curve[0].x) {
		return curve[0].y;
	}
	for (size_t i = 1; i < curve.size(); i++) {
		if (curve[i].x >= at) {
			double x0 = curve[i - 1].x, x1 = curve[i].x;
			return lerpd(curve[i - 1].y, curve[i].y, (at - x0) / (x1 - x0));
		}
	}
	return curve.back().y;
}

struct ColorCurve {
	Curve channel[3];
	Color at(double t, double alpha) const {
		return Color(real_t(sample(channel[0], t)), real_t(sample(channel[1], t)), real_t(sample(channel[2], t)), real_t(alpha));
	}
};

static double area(const Curve &curve, double from, double to) {
	double total = 0.0;
	for (size_t i = 1; i < curve.size(); i++) {
		double a = MAX(from, double(curve[i - 1].x)), b = MIN(to, double(curve[i].x));
		if (b > a) {
			total += (sample(curve, a) + sample(curve, b)) * 0.5 * (b - a);
		}
	}
	return total;
}

enum Kind { PARTICLES, BILLBOARD, BEAM, LIGHTNING, RING, TRAIL };

struct Emitter {
	Kind kind;
	Vector2 life;
	ColorCurve color;
	Curve alpha;
	int cell, blend;
	bool endless = false;
	// Particulas
	int shape = 0, heading = 0, pull = 0;
	bool surface = false, streak = false;
	double radius = 0, cone = 0, speed_spread = 0, drag = 0, stretch = 0, size_spread = 0, pull_force = 0;
	Vector3 size, force;
	Vector2 particle_life, angle, spin;
	Curve rate, speed;
	// Ao longo do tempo ou do comprimento
	ColorCurve along_color;
	Curve along_alpha, size_curve, width, radius_curve;
	int pieces = 0;
	double jitter = 0;
};

struct EffectPoint {
	std::string kind;
	Transform3D local;
	std::vector<EffectPoint> children;
	std::vector<Emitter> emitters;
};

struct Cell {
	Vector2 center, half;
	int columns, rows, mode;
};

struct EffectData {
	EffectPoint source, target;
	std::vector<Cell> cells;
	Ref<Texture2D> texture;
	int id = 0;
};

static Curve read_curve(Reader &in) {
	Curve out;
	int count = in.i32();
	for (int i = 0; i < count; i++) {
		out.push_back(in.vec2());
	}
	return out;
}

static ColorCurve read_color(Reader &in) {
	ColorCurve out;
	int count = in.i32();
	for (int i = 0; i < count; i++) {
		float at = in.f32();
		for (Curve &channel : out.channel) {
			channel.push_back(Vector2(at, in.f32()));
		}
	}
	return out;
}

static Emitter read_emitter(Reader &in, int version) {
	Emitter e;
	std::string kind = in.text(4);
	if (kind == "PART") {
		e.kind = PARTICLES;
		e.shape = in.i32();
		e.heading = in.i32();
		e.surface = in.u8() != 0;
		e.radius = in.f32();
		e.size = in.vec3();
		e.cone = in.f32();
		e.rate = read_curve(in);
		e.speed = read_curve(in);
		e.speed_spread = in.f32();
		read_curve(in);
		e.drag = in.f32();
		e.particle_life = in.vec2();
		e.along_color = read_color(in);
		e.along_alpha = read_curve(in);
		e.streak = in.u8() != 0;
		e.stretch = in.f32();
		e.size_curve = read_curve(in);
		e.size_spread = version >= 3 ? in.f32() : 0.0;
		in.f32();
		e.angle = in.vec2();
		e.spin = in.vec2();
		e.pull = in.i32();
		e.force = in.vec3();
		e.pull_force = in.f32();
	} else if (kind == "BILL") {
		e.kind = BILLBOARD;
		e.size_curve = read_curve(in);
		in.i32();
	} else if (kind == "BEAM" || kind == "LIGH") {
		e.kind = kind == "BEAM" ? BEAM : LIGHTNING;
		e.pieces = in.i32();
		e.width = read_curve(in);
		e.along_color = read_color(in);
		e.along_alpha = read_curve(in);
		if (e.kind == LIGHTNING) {
			e.jitter = in.f32();
		}
	} else if (kind == "RING") {
		e.kind = RING;
		e.radius_curve = read_curve(in);
		e.width = read_curve(in);
		e.pieces = in.i32();
	} else {
		if (kind != "TRAI") {
			ERR_PRINT(String("Emissor desconhecido: ") + kind.c_str());
		}
		e.kind = TRAIL;
		e.size_curve = read_curve(in);
		e.pieces = in.i32();
		e.along_alpha = read_curve(in);
		e.along_color = read_color(in);
		e.width = read_curve(in);
	}
	e.life = in.vec2();
	e.color = read_color(in);
	e.alpha = read_curve(in);
	e.cell = in.i32();
	e.blend = in.i32();
	if (version >= 2) {
		e.endless = in.u8() != 0;
	}
	return e;
}

static EffectPoint read_point(Reader &in, int version) {
	EffectPoint point;
	point.kind = in.text(4);
	if (point.kind == "STAT") {
		Vector3 axes[4];
		for (Vector3 &axis : axes) {
			axis = in.vec3();
			in.f32();
		}
		point.local = Transform3D(Basis(axes[0], axes[1], axes[2]), axes[3]);
	} else if (point.kind == "AIMA") {
		in.i32();
	}
	int count = in.i32();
	for (int i = 0; i < count; i++) {
		point.children.push_back(read_point(in, version));
	}
	count = in.i32();
	for (int i = 0; i < count; i++) {
		point.emitters.push_back(read_emitter(in, version));
	}
	return point;
}

// --- Desenho ---

static const Vector3 EYE(0, 0, -100);

struct Batch {
	std::vector<Vector2> points, uvs;
	std::vector<Color> colors;
};

struct Mesh {
	Batch batches[2];
	const std::vector<Cell> *cells;

	void quad(const Emitter &e, double at, const Vector3 &a, const Vector3 &b, const Vector3 &c, const Vector3 &d, Color ab,
			Color cd) {
		quad(e, at, Vector2(a.x, a.y), Vector2(b.x, b.y), Vector2(c.x, c.y), Vector2(d.x, d.y), ab, cd);
	}

	void quad(const Emitter &e, double at, Vector2 a, Vector2 b, Vector2 c, Vector2 d, Color ab, Color cd) {
		Batch &batch = batches[e.blend == 1 ? 1 : 0];
		batch.points.insert(batch.points.end(), { a, b, c, d });
		batch.colors.insert(batch.colors.end(), { ab, ab, cd, cd });
		const Cell &cell = (*cells)[e.cell];
		if (cell.mode == 1) {
			int total = cell.columns * cell.rows;
			int frame = MIN(int(total * at), total - 1);
			Vector2 piece(cell.half.x / cell.columns, cell.half.y / cell.rows);
			Vector2 from = cell.center - cell.half + Vector2(frame % cell.columns, frame / cell.columns) * piece * 2.0;
			Vector2 to = from + piece * 2.0;
			batch.uvs.insert(batch.uvs.end(), { from, Vector2(to.x, from.y), to, Vector2(from.x, to.y) });
			return;
		}
		Vector2 half = cell.half;
		batch.uvs.insert(batch.uvs.end(), { cell.center + Vector2(-half.x, half.y), cell.center + half,
				cell.center + Vector2(half.x, -half.y), cell.center - half });
	}
};

static Vector3 normal_or(Vector3 v, Vector3 other) { return v.length_squared() > 0.0f ? v.normalized() : other; }
static Vector3 side_of(Vector3 point, Vector3 along) { return normal_or((EYE - point).cross(along), Vector3(1, 0, 0)); }

// --- Emissores em andamento ---

struct Particle {
	Vector3 pos, velocity;
	double angle, spin, size, age = 0.0, life;
	Color color;
};

struct Spot {
	Vector3 pos;
	double size;
	Color color;
};

struct LiveEmitter {
	const Emitter *data;
	double time = 0.0, duration = 1.0;
	Color color = Color(0, 0, 0, 0);
	std::vector<Particle> particles;
	double pending = 0.0;
	Transform3D last_at;
	std::vector<Spot> spots;
	bool started = false;
	std::vector<Vector3> bolt;

	explicit LiveEmitter(const Emitter *new_data) : data(new_data) {
		unit();
		duration = lerpd(data->life.x, data->life.y, unit());
		if (data->kind == LIGHTNING) {
			bolt.resize(data->pieces);
		}
	}

	double progress() const { return MIN(time / duration, 1.0); }
	bool emitting() const { return time < duration; }

	Color color_along(double part) const { return color * data->along_color.at(part, sample(data->along_alpha, part)); }

	void tick_base(double delta) {
		if (!data->endless) {
			time += delta;
		}
		color = data->color.at(progress(), sample(data->alpha, progress()));
	}

	bool tick(double delta, const Transform3D &at, const Transform3D &other) {
		if (data->kind == PARTICLES) {
			move_particles(delta, at, other);
			if (emitting()) {
				emit(delta, at);
			}
			tick_base(delta);
			return emitting() || !particles.empty();
		}
		tick_base(delta);
		if (data->kind != TRAIL) {
			return emitting();
		}
		if (!emitting()) {
			if (!spots.empty()) {
				spots.pop_back();
			}
		} else if (started) {
			if (int(spots.size()) >= data->pieces && !spots.empty()) {
				spots.pop_back();
			}
			spots.insert(spots.begin(), { at.origin, sample(data->size_curve, progress()), color });
		}
		started = true;
		return emitting() || !spots.empty();
	}

	Vector3 away(Vector3 pos, Vector3 center) const {
		return normal_or(pos - center, Vector3(1, 0, 0)) * real_t(data->pull_force);
	}

	void move_particles(double delta, const Transform3D &at, const Transform3D &other) {
		size_t i = 0;
		while (i < particles.size()) {
			Particle &p = particles[i];
			p.age += delta;
			if (p.age > p.life) {
				particles[i] = particles.back();
				particles.pop_back();
				continue;
			}
			Vector3 force = data->force;
			if (data->pull == 1) {
				force = away(p.pos, other.origin);
			} else if (data->pull == 2) {
				force = away(p.pos, at.origin);
			}
			p.velocity += (force - p.velocity * real_t(data->drag)) * real_t(delta);
			p.pos += p.velocity * real_t(delta);
			p.angle += p.spin * delta;
			i++;
		}
	}

	void emit(double delta, const Transform3D &at) {
		double end = MIN((time + delta) / duration, 1.0);
		double amount = area(data->rate, time / duration, end) + pending;
		int count = int(amount);
		pending = amount - count;
		if (time == 0.0) {
			last_at = at;
		}
		for (int i = 0; i < count; i++) {
			spawn(delta, at, double(i) / count);
		}
		last_at = at;
	}

	void spawn(double delta, const Transform3D &at, double part) {
		Vector3 start, heading;
		shape(start, heading);
		Particle p;
		Vector3 way = last_at.basis.xform(heading).lerp(at.basis.xform(heading), real_t(part)).normalized();
		double speed = sample(data->speed, MIN((time + delta * part) / duration, 1.0));
		p.velocity = way * real_t(speed) * real_t(1.0 + unit() * data->speed_spread * 0.01);
		p.angle = data->angle.x + both() * data->angle.y;
		p.spin = data->spin.x + both() * data->spin.y;
		p.pos = last_at.xform(start).lerp(at.xform(start), real_t(part)) + p.velocity * real_t(1.0 - part) * real_t(delta);
		p.life = lerpd(data->particle_life.x, data->particle_life.y, unit());
		p.color = color;
		unit();
		p.size = 1.0 + both() * data->size_spread;
		particles.push_back(p);
	}

	static Vector3 random_point() {
		double z = both();
		double y = both();
		return Vector3(real_t(both()), real_t(y), real_t(z));
	}

	static Vector3 in_cone(double cone) {
		if (cone == 1.0) {
			return Vector3(0, 0, 1);
		}
		double z = lerpd(cone, 1.0, unit());
		double angle = unit() * TAU;
		double flat = std::sqrt(MAX(1.0 - z * z, 0.0));
		return Vector3(real_t(std::cos(angle) * flat), real_t(std::sin(angle) * flat), real_t(z));
	}

	void shape(Vector3 &pos, Vector3 &heading) const {
		const Emitter &n = *data;
		Vector3 normal(0, 0, 1);
		pos = Vector3();
		switch (n.shape) {
			case 0:
				heading = in_cone(n.cone);
				return;
			case 1: {
				double angle = unit() * TAU;
				double radius = n.surface ? n.radius : n.radius * unit();
				normal = Vector3(real_t(std::cos(angle)), real_t(std::sin(angle)), 0);
				pos = normal * real_t(MAX(radius, 0.0001));
			} break;
			case 2:
			case 4:
				pos = random_point();
				if (n.shape == 2) {
					pos.z = 0;
				}
				if (n.surface) {
					Vector3 big = pos.abs();
					pos /= big[big.max_axis_index()];
				}
				pos *= n.shape == 4 ? n.size : Vector3(n.size.x, n.size.y, 0);
				normal = normal_or(pos, Vector3(0, 0, 1));
				break;
			case 3:
				if (n.surface) {
					double angle = unit() * TAU;
					double z = both();
					double flat = std::sqrt(1.0 - z * z);
					normal = Vector3(real_t(std::cos(angle) * flat), real_t(std::sin(angle) * flat), real_t(z));
				} else {
					do {
						normal = random_point();
					} while (!(normal.length_squared() < 1.0f && normal != Vector3()));
				}
				pos = normal * real_t(n.radius);
				normal = normal.normalized();
				break;
		}
		switch (n.heading) {
			case 0:
				heading = in_cone(n.cone);
				break;
			case 1:
				heading = -normal;
				break;
			case 2:
				heading = normal;
				break;
			default:
				heading = Vector3(0, 0, 1);
		}
	}

	void bend(int from, int to, double amount) {
		int middle = (from + to) >> 1;
		while (middle != from && middle != to) {
			double x = unit() - 0.5;
			double y = unit() - 0.5;
			double z = unit() - 0.5;
			bolt[middle] = (bolt[from] + bolt[to]) * real_t(0.5) + Vector3(real_t(x), real_t(y), real_t(z)) * real_t(amount);
			amount *= 0.5;
			bend(from, middle, amount);
			from = middle;
			middle = (from + to) >> 1;
		}
	}

	void draw(Mesh &mesh, const Transform3D &at, const Transform3D &other) {
		switch (data->kind) {
			case PARTICLES:
				draw_particles(mesh);
				break;
			case BILLBOARD: {
				real_t size = real_t(sample(data->size_curve, progress()));
				Vector3 x(size, 0, 0), y(0, size, 0);
				mesh.quad(*data, progress(), at.origin - x - y, at.origin + x - y, at.origin + x + y, at.origin - x + y, color,
						color);
			} break;
			case BEAM: {
				Vector3 along = other.origin - at.origin;
				Vector3 side = side_of(at.origin, -along);
				Vector3 half = side * real_t(sample(data->width, 0.0)) * real_t(0.5);
				Vector3 a = at.origin + half, b = at.origin - half;
				Color tint = color_along(0.0);
				for (int i = 1; i <= data->pieces; i++) {
					double part = double(i) / data->pieces;
					half = side * real_t(sample(data->width, part)) * real_t(0.5);
					Vector3 next_a = at.origin + along * real_t(part) + half, next_b = at.origin + along * real_t(part) - half;
					Color next = color_along(part);
					mesh.quad(*data, progress(), next_a, next_b, b, a, next, tint);
					a = next_a;
					b = next_b;
					tint = next;
				}
			} break;
			case RING: {
				double radius = sample(data->radius_curve, progress()), width = sample(data->width, progress());
				real_t inner = real_t(MAX(radius - width, 0.0)), outer = real_t(MAX(radius + width, 0.0));
				Vector3 axis_x = at.basis.get_column(0), axis_y = at.basis.get_column(1);
				Vector3 last = axis_y;
				for (int i = 1; i <= data->pieces; i++) {
					double angle = TAU * i / data->pieces;
					Vector3 next = axis_x * real_t(std::sin(angle)) + axis_y * real_t(std::cos(angle));
					mesh.quad(*data, progress(), at.origin + last * inner, at.origin + next * inner, at.origin + next * outer,
							at.origin + last * outer, color, color);
					last = next;
				}
			} break;
			case LIGHTNING:
				draw_lightning(mesh, at, other);
				break;
			case TRAIL:
				draw_trail(mesh);
				break;
		}
	}

	void draw_lightning(Mesh &mesh, const Transform3D &at, const Transform3D &other) {
		int count = int(bolt.size());
		if (count < 2) {
			return;
		}
		bolt[0] = at.origin;
		bolt[count - 1] = other.origin;
		bend(0, count - 1, data->jitter);
		Vector3 half = side_of(bolt[0], bolt[0] - bolt[1]) * real_t(sample(data->width, 0.0)) * real_t(0.5);
		Vector3 a = bolt[0] - half, b = bolt[0] + half;
		Color tint = color_along(0.0);
		for (int i = 1; i < count; i++) {
			double part = double(i) / count;
			half = side_of(bolt[i], bolt[i - 1] - bolt[i]) * real_t(sample(data->width, part)) * real_t(0.5);
			Color next = color_along(part);
			mesh.quad(*data, progress(), bolt[i] - half, bolt[i] + half, b, a, next, tint);
			a = bolt[i] - half;
			b = bolt[i] + half;
			tint = next;
		}
	}

	void draw_trail(Mesh &mesh) {
		int count = int(spots.size());
		if (count <= 1) {
			return;
		}
		Vector3 way = spots[0].pos - spots[1].pos;
		Vector3 half = side_of(spots[0].pos, way) * real_t(sample(data->width, 0.0)) * real_t(0.5);
		Vector3 a = spots[0].pos - half, b = spots[0].pos + half;
		Color tint(0, 0, 0, 0);
		for (int i = 1; i < count; i++) {
			double part = double(i) / count;
			if (!emitting()) {
				part = double(data->pieces - count + i) / data->pieces;
			}
			Vector3 spot = spots[i].pos;
			Vector3 step = spots[i - 1].pos - spot;
			if (step.length_squared() > 0.00001) {
				way = step;
			}
			half = side_of(spot, way) * real_t(sample(data->width, part)) * real_t(spots[i].size) * real_t(0.5);
			Color next = spots[i].color * data->along_color.at(part, sample(data->along_alpha, part));
			mesh.quad(*data, progress(), spot - half, spot + half, b, a, next, tint);
			a = spot - half;
			b = spot + half;
			tint = next;
		}
	}

	void draw_particles(Mesh &mesh) {
		for (const Particle &p : particles) {
			if (p.color.a <= 0.0f) {
				continue;
			}
			double part = p.age / p.life;
			Color tint = p.color * data->along_color.at(part, sample(data->along_alpha, part));
			double half = p.size * sample(data->size_curve, part) * 0.5;
			if (data->streak) {
				double speed = p.velocity.length();
				Vector3 y = p.velocity.normalized();
				if (speed == 0.0) {
					y = Vector3(0, 1, 0).cross(EYE - p.pos).normalized();
				}
				Vector3 x = normal_or(y.cross(EYE - p.pos), Vector3(1, 0, 0)) * real_t(half);
				y *= real_t(half * (1.0 + data->stretch * speed * 0.01));
				mesh.quad(*data, part, p.pos - x + y, p.pos + x + y, p.pos + x - y, p.pos - x - y, tint, tint);
				continue;
			}
			Vector2 pos(p.pos.x, p.pos.y);
			Vector2 right = Vector2(real_t(std::cos(p.angle)), real_t(std::sin(p.angle))) * real_t(half);
			Vector2 up(-right.y, right.x);
			mesh.quad(*data, part, pos - right + up, pos + right + up, pos + right - up, pos - right - up, tint, tint);
		}
	}
};

struct LivePoint {
	enum { ROOT, STILL, AIMED } kind;
	Transform3D local, at;
	std::vector<LivePoint> children;
	std::vector<LiveEmitter> emitters;

	explicit LivePoint(const EffectPoint &data) {
		kind = data.kind == "STAT" ? STILL : data.kind == "AIMA" ? AIMED : ROOT;
		local = data.local;
		for (const EffectPoint &child : data.children) {
			children.emplace_back(child);
		}
		for (const Emitter &emitter : data.emitters) {
			emitters.emplace_back(&emitter);
		}
	}

	bool tick(double delta, const Transform3D *parent, const Transform3D &other) {
		if (kind == STILL && parent) {
			at = *parent * local;
		} else if (kind == AIMED && parent) {
			Vector3 z = (other.origin - parent->origin).normalized();
			Vector3 up = z.distance_squared_to(Vector3(1, 0, 0)) >= 0.00001 ? Vector3(1, 0, 0) : Vector3(0, 1, 0);
			Vector3 y = z.cross(up).normalized();
			at = Transform3D(Basis(y.cross(z).normalized(), y, z), parent->origin);
		}
		size_t i = 0;
		while (i < children.size()) {
			if (children[i].tick(delta, &at, other)) {
				i++;
			} else {
				if (i + 1 < children.size()) {
					children[i] = std::move(children.back());
				}
				children.pop_back();
			}
		}
		i = 0;
		while (i < emitters.size()) {
			if (emitters[i].tick(delta, at, other)) {
				i++;
			} else {
				if (i + 1 < emitters.size()) {
					emitters[i] = std::move(emitters.back());
				}
				emitters.pop_back();
			}
		}
		return !children.empty() || !emitters.empty();
	}

	void stop() {
		for (LivePoint &child : children) {
			child.stop();
		}
		for (LiveEmitter &emitter : emitters) {
			emitter.time = emitter.duration;
		}
	}

	void draw(Mesh &mesh, const Transform3D &other) {
		for (LivePoint &child : children) {
			child.draw(mesh, other);
		}
		for (LiveEmitter &emitter : emitters) {
			emitter.draw(mesh, at, other);
		}
	}
};

static const double EFFECT_DT = 0.0166666675359010696;

static Transform3D in_space(Transform2D at) {
	return Transform3D(Basis(Vector3(at.columns[0].x, at.columns[0].y, 0), Vector3(at.columns[1].x, at.columns[1].y, 0), Vector3(0, 0, 1)),
			Vector3(at.columns[2].x, at.columns[2].y, 0));
}

struct LiveEffect {
	std::shared_ptr<EffectData> file;
	int handle;
	LivePoint source, target;
	Mesh mesh;
	bool stale = false;

	LiveEffect(const std::shared_ptr<EffectData> &data, int new_handle) :
			file(data), handle(new_handle), source(data->source), target(data->target) {
		mesh.cells = &data->cells;
	}

	bool tick() {
		bool source_alive = source.tick(EFFECT_DT, nullptr, target.at);
		bool target_alive = target.tick(EFFECT_DT, nullptr, source.at);
		stale = true;
		return source_alive || target_alive;
	}

	void refresh() {
		if (!stale) {
			return;
		}
		stale = false;
		for (Batch &batch : mesh.batches) {
			batch.points.clear();
			batch.uvs.clear();
			batch.colors.clear();
		}
		source.draw(mesh, target.at);
		target.draw(mesh, source.at);
	}
};

// --- Classe vista pelo jogo ---

template <typename P, typename T>
static P packed(const std::vector<T> &from) {
	P out;
	out.resize(from.size());
	if (!from.empty()) {
		memcpy((void *)out.ptrw(), from.data(), from.size() * sizeof(T));
	}
	return out;
}

static PackedInt32Array quad_indices(size_t points) {
	PackedInt32Array out;
	out.resize(points / 4 * 6);
	int32_t *to = out.ptrw();
	for (int32_t first = 0; first < int32_t(points); first += 4) {
		for (int32_t corner : { 0, 1, 2, 0, 2, 3 }) {
			*to++ = first + corner;
		}
	}
	return out;
}

NativeEffects::NativeEffects() {}
NativeEffects::~NativeEffects() {}

LiveEffect *NativeEffects::find(int handle) const {
	for (const auto &effect : live) {
		if (effect->handle == handle) {
			return effect.get();
		}
	}
	return nullptr;
}

int NativeEffects::add_file(const PackedByteArray &bytes, const Ref<Texture2D> &texture) {
	Reader in{ bytes.ptr(), bytes.size() };
	in.at = 39;
	int version = in.i32();
	auto data = std::make_shared<EffectData>();
	data->source = read_point(in, version);
	data->target = read_point(in, version);
	int count = in.i32();
	for (int i = 0; i < count; i++) {
		Cell cell;
		cell.center = in.vec2();
		cell.half = in.vec2();
		cell.columns = in.i32();
		cell.rows = in.i32();
		cell.mode = in.i32();
		data->cells.push_back(cell);
	}
	data->texture = texture;
	data->id = int(files.size());
	files.push_back(data);
	return data->id;
}

int NativeEffects::play(int file, Transform2D from, Transform2D to) {
	ERR_FAIL_INDEX_V(file, int(files.size()), -1);
	live.push_back(std::make_unique<LiveEffect>(files[file], ++handles));
	move(handles, from, to);
	return handles;
}

void NativeEffects::move(int handle, Transform2D from, Transform2D to) {
	if (LiveEffect *effect = find(handle)) {
		effect->source.at = in_space(from);
		effect->target.at = in_space(to);
	}
}

void NativeEffects::stop(int handle) {
	if (LiveEffect *effect = find(handle)) {
		effect->source.stop();
		effect->target.stop();
	}
}

int NativeEffects::count(int file) const {
	int out = 0;
	for (const auto &effect : live) {
		out += effect->file->id == file ? 1 : 0;
	}
	return out;
}

void NativeEffects::clear() { live.clear(); }

void NativeEffects::tick() {
	size_t kept = 0;
	for (size_t i = 0; i < live.size(); i++) {
		if (live[i]->tick()) {
			if (kept != i) {
				live[kept] = std::move(live[i]);
			}
			kept++;
		}
	}
	live.resize(kept);
}

void NativeEffects::draw(RID canvas, int blend) {
	RenderingServer *server = RenderingServer::get_singleton();
	for (const auto &effect : live) {
		effect->refresh();
		const Batch &batch = effect->mesh.batches[blend];
		if (!batch.points.empty() && effect->file->texture.is_valid()) {
			server->canvas_item_add_triangle_array(canvas, quad_indices(batch.points.size()),
					packed<PackedVector2Array>(batch.points), packed<PackedColorArray>(batch.colors),
					packed<PackedVector2Array>(batch.uvs), PackedInt32Array(), PackedFloat32Array(),
					effect->file->texture->get_rid());
		}
	}
}

Array NativeEffects::batches(int handle) {
	Array out;
	if (LiveEffect *effect = find(handle)) {
		effect->refresh();
		for (const Batch &batch : effect->mesh.batches) {
			out.push_back(Array::make(packed<PackedVector2Array>(batch.points), packed<PackedColorArray>(batch.colors),
					packed<PackedVector2Array>(batch.uvs), quad_indices(batch.points.size())));
		}
	}
	return out;
}

void NativeEffects::set_seed(int64_t seed) { random_seed = uint32_t(seed); }

void NativeEffects::_bind_methods() {
	ClassDB::bind_method(D_METHOD("add_file", "bytes", "texture"), &NativeEffects::add_file);
	ClassDB::bind_method(D_METHOD("play", "file", "from", "to"), &NativeEffects::play);
	ClassDB::bind_method(D_METHOD("move", "handle", "from", "to"), &NativeEffects::move);
	ClassDB::bind_method(D_METHOD("stop", "handle"), &NativeEffects::stop);
	ClassDB::bind_method(D_METHOD("count", "file"), &NativeEffects::count);
	ClassDB::bind_method(D_METHOD("clear"), &NativeEffects::clear);
	ClassDB::bind_method(D_METHOD("tick"), &NativeEffects::tick);
	ClassDB::bind_method(D_METHOD("draw", "canvas", "blend"), &NativeEffects::draw);
	ClassDB::bind_method(D_METHOD("batches", "handle"), &NativeEffects::batches);
	ClassDB::bind_static_method("NativeEffects", D_METHOD("set_seed", "seed"), &NativeEffects::set_seed);
}
