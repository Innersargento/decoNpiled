#include "hud.h"

#include <godot_cpp/variant/utility_functions.hpp>

constexpr int GLYPH_FIELDS = 12;
constexpr size_t MAX_LINES = 400;  // o relogio cria um texto novo a cada passo
constexpr double GAIN_WAIT = 1.0;
constexpr double GAIN_MOVE = 0.5;

void NativeHud::set_font(const PackedFloat32Array &table, const Array &page_textures, int new_line_height,
		double new_spacing) {
	glyphs.clear();
	pages.clear();
	lines.clear();
	line_height = new_line_height;
	spacing = new_spacing;
	for (int64_t i = 0; i < page_textures.size(); i++) {
		pages.push_back(page_textures[i]);
	}
	for (int64_t i = 0; i + GLYPH_FIELDS <= table.size(); i += GLYPH_FIELDS) {
		const float *f = table.ptr() + i;
		glyphs[uint32_t(f[0])] = { int(f[1]), Rect2(f[2], f[3], f[4], f[5]), Vector2(f[6], f[7]),
			Vector2(f[8], f[9]), f[10], f[11] != 0.0f };
	}
}

// Como BitmapFont._layout e _build_line: o espaco depois da palavra tambem precisa caber, e a
// palavra maior que a linha e cortada.
NativeHud::Line NativeHud::build(const String &text, double wrap) const {
	struct Item {
		const Glyph *glyph;
		Vector2 at;
	};
	std::vector<Item> items;
	Vector2 pen;
	size_t word = 0;  // primeiro item da palavra atual
	for (int64_t i = 0; i < text.length(); i++) {
		uint32_t code = uint32_t(text.unicode_at(i));
		if (code == 10) {
			pen = Vector2(0, pen.y + line_height);
			word = items.size();
			continue;
		}
		auto found = glyphs.find(code);
		if (found == glyphs.end()) {
			continue;
		}
		const Glyph &g = found->second;
		double advance = double(g.advance) + spacing;
		if (double(pen.x) + advance >= wrap) {
			float shift = word < items.size() ? items[word].at.x : pen.x;
			if (shift > 0.0f) {
				for (size_t j = word; j < items.size(); j++) {
					items[j].at += Vector2(-shift, line_height);
				}
				pen = Vector2(pen.x - shift, pen.y + line_height);
			} else if (pen.x > 0.0f) {
				pen = Vector2(0, pen.y + line_height);
				word = items.size();
			}
		}
		items.push_back({ &g, pen });
		pen.x = float(double(pen.x) + advance);
		if (code == 32 || code == 9) {
			word = items.size();
		}
	}
	Line out;
	for (const Item &item : items) {
		const Glyph &g = *item.glyph;
		out.size.x = float(Math::max(double(out.size.x), double(item.at.x) + g.advance + spacing));
		out.size.y = float(Math::max(double(out.size.y), double(item.at.y) + g.size.y));
		if (g.page < 0 || g.page >= int(pages.size()) || g.size.x <= 0.0f) {
			continue;
		}
		Vector2 page = pages[g.page]->get_size();
		out.quads.push_back({ g.page, Rect2(item.at + g.offset + Vector2(0, line_height), g.size),
				Rect2(g.uv.position * page, g.uv.size * page), g.art });
	}
	return out;
}

const NativeHud::Line &NativeHud::line(const String &text, double wrap) {
	std::string key = std::to_string(wrap) + '\n' + text.utf8().get_data();
	auto found = lines.find(key);
	if (found != lines.end()) {
		return found->second;
	}
	if (lines.size() > MAX_LINES) {
		lines.clear();
	}
	return lines.emplace(key, build(text, wrap)).first->second;
}

void NativeHud::add(Kind kind, const String &name, const Rect2 &rect, const Color &color, const String &text,
		int align) {
	elements.push_back({ kind, name, rect, color, text, align });
}

void NativeHud::add_rect(const String &name, const Rect2 &rect, const Color &color) {
	add(RECT, name, rect, color, String(), 0);
}

void NativeHud::add_text(const String &name, const Rect2 &rect, const Color &color, const String &text, int align) {
	add(TEXT, name, rect, color, text, align);
}

void NativeHud::add_bar(const String &name, const Rect2 &rect, const Color &color) {
	add(BAR, name, rect, color, String(), 0);
}

void NativeHud::draw(const RID &canvas, const Dictionary &texts, const Dictionary &tints, const Dictionary &scales,
		const Dictionary &hidden, const Dictionary &values, const Dictionary &bars) {
	RenderingServer *server = RenderingServer::get_singleton();
	for (const Element &e : elements) {
		if (hidden.has(e.name)) {
			continue;
		}
		Color color = tints.get(e.name, e.color);
		switch (e.kind) {
			case RECT:
				server->canvas_item_add_rect(canvas, e.rect, color);
				break;
			case BAR: {
				// o ganho espera um segundo em amarelo vivo e depois e alcancado
				double value = values.get(e.name, 0.0);
				Array bar = bars[e.name];
				double from = bar[0];
				double time = bar[1];
				double shown = Math::min(lerpd(from, value, clampd((time - GAIN_WAIT) / GAIN_MOVE, 0.0, 1.0)), value);
				server->canvas_item_add_rect(canvas,
						Rect2(e.rect.position, Vector2(float(e.rect.size.x * value), e.rect.size.y)), Color(1, 1, 0, 1));
				server->canvas_item_add_rect(canvas,
						Rect2(e.rect.position, Vector2(float(e.rect.size.x * shown), e.rect.size.y)), e.color);
			} break;
			case TEXT: {
				if (color.a <= 0.0f) {
					break;
				}
				float scale = float(double(scales.get(e.name, 1.0)));
				const Line &text = line(texts.get(e.name, e.text), e.rect.size.x);
				Vector2 free = e.rect.size / scale - text.size;
				Vector2 origin = Vector2(free.x * (e.align % 3) * 0.5f, free.y * (e.align / 3) * 0.5f).round();
				server->canvas_item_add_set_transform(canvas,
						Transform2D(0.0, Vector2(scale, scale), 0.0, e.rect.position));
				for (const Quad &quad : text.quads) {
					server->canvas_item_add_texture_rect_region(canvas,
							Rect2(quad.place.position + origin, quad.place.size), pages[quad.page]->get_rid(), quad.uv,
							quad.art ? Color(1, 1, 1, color.a) : color, false, true);
				}
				server->canvas_item_add_set_transform(canvas, Transform2D());
			} break;
		}
	}
}

PackedFloat32Array NativeHud::layout(const String &text, double wrap) {
	const Line &built = line(text, wrap);
	PackedFloat32Array out;
	out.push_back(built.size.x);
	out.push_back(built.size.y);
	for (const Quad &q : built.quads) {
		for (float f : { float(q.page), q.place.position.x, q.place.position.y, q.place.size.x, q.place.size.y,
					 q.uv.position.x, q.uv.position.y, q.uv.size.x, q.uv.size.y, float(q.art) }) {
			out.push_back(f);
		}
	}
	return out;
}

void NativeHud::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_font", "table", "pages", "line_height", "spacing"), &NativeHud::set_font);
	ClassDB::bind_method(D_METHOD("add_rect", "name", "rect", "color"), &NativeHud::add_rect);
	ClassDB::bind_method(D_METHOD("add_text", "name", "rect", "color", "text", "align"), &NativeHud::add_text);
	ClassDB::bind_method(D_METHOD("add_bar", "name", "rect", "color"), &NativeHud::add_bar);
	ClassDB::bind_method(D_METHOD("draw", "canvas", "texts", "tints", "scales", "hidden", "values", "bars"),
			&NativeHud::draw);
	ClassDB::bind_method(D_METHOD("layout", "text", "wrap"), &NativeHud::layout);
}
