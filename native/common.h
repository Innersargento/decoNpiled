#pragma once
// Versao em C++ das partes mais pesadas de cada passo, para aparelhos fracos (R36S).
// As contas imitam o GDScript: escalares em double, vetores em float. Assim o resultado e igual,
// e tests/test_native.gd cobra isso. Quem muda um lado muda o outro.
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/rendering_server.hpp>
#include <godot_cpp/classes/texture2d.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/builtin_types.hpp>
#include <cstring>
#include <memory>
#include <string>
#include <unordered_map>
#include <vector>

using namespace godot;

constexpr double DT = 1.0 / 60.0;

// Leitor big-endian. Fora do arquivo devolve zero, como o StreamPeerBuffer.
struct Reader {
	const uint8_t *data;
	int64_t size;
	int64_t at = 0;

	uint32_t bits(int count) {
		uint32_t out = 0;
		if (at + count > size) {
			at = size;
			return 0;
		}
		for (int i = 0; i < count; i++) {
			out = out << 8 | data[at++];
		}
		return out;
	}
	int32_t i32() { return int32_t(bits(4)); }
	uint32_t u32() { return bits(4); }
	uint8_t u8() { return uint8_t(bits(1)); }
	float f32() {
		uint32_t raw = bits(4);
		float out;
		memcpy(&out, &raw, 4);
		return out;
	}
	Vector2 vec2() {
		float x = f32();
		return Vector2(x, f32());
	}
	Vector3 vec3() {
		float x = f32();
		float y = f32();
		return Vector3(x, y, f32());
	}
	std::string text(int count) {
		std::string out;
		for (int i = 0; i < count; i++) {
			char c = char(u8());
			if (c) {
				out += c;
			}
		}
		return out;
	}
};

inline double lerpd(double a, double b, double t) { return a + (b - a) * t; }
inline double clampd(double v, double low, double high) { return v < low ? low : (v > high ? high : v); }
