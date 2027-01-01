#pragma once
// O HUD da partida (ui/kit/ui_screen.gd e data/bitmap_font.gd): o relogio muda a cada passo, e o
// texto era remontado e a tela toda percorrida em GDScript.
#include "common.h"

class NativeHud : public RefCounted {
	GDCLASS(NativeHud, RefCounted)

	struct Glyph {
		int page;
		Rect2 uv;
		Vector2 offset;
		Vector2 size;
		float advance;
		bool art;  // botao do controle: nao leva a cor do texto
	};
	struct Quad {
		int page;
		Rect2 place;
		Rect2 uv;
		bool art;
	};
	struct Line {
		Vector2 size;
		std::vector<Quad> quads;
	};
	enum Kind { RECT, TEXT, BAR };
	struct Element {
		Kind kind;
		String name;
		Rect2 rect;
		Color color;
		String text;
		int align;
	};

	std::unordered_map<uint32_t, Glyph> glyphs;
	std::vector<Ref<Texture2D>> pages;
	std::unordered_map<std::string, Line> lines;  // textos ja montados
	std::vector<Element> elements;
	int line_height = 0;
	double spacing = 0.0;

	const Line &line(const String &text, double wrap);
	Line build(const String &text, double wrap) const;
	void add(Kind kind, const String &name, const Rect2 &rect, const Color &color, const String &text, int align);

protected:
	static void _bind_methods();

public:
	void set_font(const PackedFloat32Array &table, const Array &page_textures, int new_line_height, double new_spacing);
	void add_rect(const String &name, const Rect2 &rect, const Color &color);
	void add_text(const String &name, const Rect2 &rect, const Color &color, const String &text, int align);
	void add_bar(const String &name, const Rect2 &rect, const Color &color);
	void draw(const RID &canvas, const Dictionary &texts, const Dictionary &tints, const Dictionary &scales,
			const Dictionary &hidden, const Dictionary &values, const Dictionary &bars);
	// [largura, altura] e, por letra, [pagina, destino (4), origem (4), e botao]; para os testes
	PackedFloat32Array layout(const String &text, double wrap);
};
