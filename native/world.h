#pragma once
#include "common.h"

// Colisao com o cenario: sim/world/sim_world.gd.
class NativeWorld : public RefCounted {
	GDCLASS(NativeWorld, RefCounted)

	struct Edge {
		Vector2 start, end, dir, normal;
		double length;
	};
	struct Door {
		Edge edges[2];
		bool closed = true;
	};
	std::vector<Edge> edges;
	std::vector<std::vector<int>> cells;
	std::vector<Door> doors;
	Vector2 contact_n;
	double contact_d = 0.0;
	bool has_contact = false;

	static Edge make_edge(Vector2 from, Vector2 to);
	static double ray_edge(const Edge &edge, Vector2 from, Vector2 dir, double max_length, bool two_sided);
	void deeper(const Edge &edge, Vector2 pos, double radius, Vector2 velocity);

protected:
	static void _bind_methods();

public:
	int width = 0;
	int height = 0;

	// `points`: inicio e fim de cada aresta.
	void setup(int new_width, int new_height, const PackedVector2Array &points);
	int add_door(const PackedVector2Array &points);
	void set_closed(int door, bool closed);
	bool deepest_contact(Vector2 pos, double radius, Vector2 velocity);
	Vector2 contact_normal() const { return contact_n; }
	double contact_depth() const { return contact_d; }
	Vector2 hit_normal(Vector2 from, Vector2 to) const;
	double ray(Vector2 from, Vector2 dir, double max_length, bool two_sided) const;
};
