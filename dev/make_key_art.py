#!/usr/bin/env python3
"""Desenha as teclas de ui/keys, no estilo dos botoes LB e Start do original.

Uso: python3 dev/make_key_art.py     (precisa do Pillow)

Medidas em pixels da tela. Os icones saem no dobro do tamanho, como os do original (64 px
mostrados em 32); os da pasta text/ saem no tamanho exato em que a fonte os desenha.
"""
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "ui" / "keys"
SMOOTH = 8  # amostras por pixel, para as bordas arredondadas
DEPTH = 3  # altura da lateral da tecla

LETTERS = {
    "A": "### #.# ### #.# #.#", "C": "### #.. #.. #.. ###", "D": "##. #.# #.# #.# ##.", "E": "### #.. ##. #.. ###",
    "F": "### #.. ##. #.. #..", "H": "#.# #.# ### #.# #.#", "I": "# # # # #", "T": "### .#. .#. .#. .#.",
    "W": "#.# #.# #.# ### #.#", "Z": "### ..# .#. #.. ###",
    "G": "### #.. #.# #.# ###", "P": "### #.# ### #.. #..", "R": "##. #.# ##. #.# #.#",
    "S": "### #.. ### ..# ###", "Y": "#.# #.# .#. .#. .#.",
    "<": "..# .## ### .## ..#", ">": "#.. ##. ### ##. #..",
    "^": "..#.. .###. #####", "v": "##### .###. ..#..",
    "enter": "......## ..#...## .##...## ######## ######## .##..... ..#.....",
    "B": "##. #.# ##. #.# ##.",
    "L": "#.. #.. #.. #.. ###",
}
LIGHT = ((250, 250, 250), (196, 201, 205))  # topo e base da face
YELLOW = ((255, 226, 90), (255, 200, 0))  # tecla apertada: o amarelo dos itens escolhidos
SIDE = (120, 125, 129)
EDGE = (62, 64, 66)


class Art:
    def __init__(self, width, height, scale):
        self.size = (width * scale, height * scale)
        self.unit = scale * SMOOTH
        self.scale = scale
        self.image = Image.new("RGBA", (width * self.unit, height * self.unit))
        self.marks = Image.new("L", self.size)

    def key(self, box, down=False, radius=4):
        """Tecla em `box`; apertada, ela desce e fica amarela."""
        x0, y0, x1, y1 = (v * self.unit for v in box)
        u = self.unit
        draw = ImageDraw.Draw(self.image)
        drop = (DEPTH - 1) * u if down else 0
        draw.rounded_rectangle((x0, y0 + drop, x1 - 1, y1 - 1), radius * u, EDGE)
        draw.rounded_rectangle((x0 + u, y0 + drop + u, x1 - 1 - u, y1 - 1 - u), (radius - 1) * u, SIDE)
        face = (x0 + u, y0 + drop + u, x1 - 1 - u, y1 - 1 - (DEPTH * u - drop) - u)
        mask = Image.new("L", self.image.size)
        ImageDraw.Draw(mask).rounded_rectangle(face, (radius - 1) * u, 255)
        top, base = YELLOW if down else LIGHT
        shade = Image.linear_gradient("L").resize((1, int(face[3] - face[1]) + 1))
        fill = Image.composite(Image.new("RGB", shade.size, base), Image.new("RGB", shade.size, top), shade)
        layer = Image.new("RGB", self.image.size)
        layer.paste(fill.resize((self.image.width, fill.height)), (0, int(face[1])))
        self.image.paste(layer, (0, 0), mask)
        gloss = Image.new("L", self.image.size)
        ImageDraw.Draw(gloss).rectangle((x0, face[1], x1, face[1] + (face[3] - face[1]) * 0.42), 90)
        self.image.paste((255, 255, 255), (0, 0), ImageChops.multiply(gloss, mask))
        return ((box[0] + box[2]) / 2, (face[1] + face[3] + 1) / 2 / u)

    def text(self, center, words, dot):
        """`words`: sinais lado a lado; `dot`: tamanho de um ponto da letra."""
        glyphs = [LETTERS[w].split() for w in words]
        width = (sum(len(g[0]) for g in glyphs) + len(glyphs) - 1) * dot
        x = round(center[0] - width / 2)
        y = round(center[1] - len(glyphs[0]) * dot / 2)
        draw = ImageDraw.Draw(self.marks)
        s = self.scale
        for glyph in glyphs:
            for row, line in enumerate(glyph):
                for col, cell in enumerate(line):
                    if cell == "#":
                        px, py = (x + col * dot) * s, (y + row * dot) * s
                        draw.rectangle((px, py, px + dot * s - 1, py + dot * s - 1), 255)
            x += (len(glyph[0]) + 1) * dot

    def save(self, name):
        image = self.image.resize(self.size, Image.Resampling.BOX)
        outline = self.marks.filter(ImageFilter.MaxFilter(2 * self.scale + 1))
        image.paste((0, 0, 0), (0, 0), outline)
        image.paste((255, 255, 255), (0, 0), self.marks)
        path = OUT / (name + ".png")
        path.parent.mkdir(parents=True, exist_ok=True)
        image.save(path)


def single(name, words, dot, width=32, height=32, scale=2, down=False):
    art = Art(width, height, scale)
    art.text(art.key((0, 1, width, height - 1), down), words, dot)
    art.save(name)


def page(name, arrow, height=32, scale=2):
    """PG com a seta em cima (Page Up) ou embaixo (Page Down)."""
    art = Art(32 if height == 32 else 26, height, scale)
    x, y = art.key((0, 0, art.size[0] // scale, height))
    up = arrow == "^"
    dot = 2 if height == 32 else 1
    art.text((x, y - 7 * dot / 2 if up else y + 7 * dot / 2), [arrow], dot)
    art.text((x, y + 2 * dot if up else y - 2 * dot), "PG", dot)
    art.save(name)


def arrows(name, pressed="", height=32, width=32, scale=2):
    """Setas para os lados."""
    art = Art(width, height, scale)
    top, half = (height - 20) // 2, width // 2
    for i, sign in enumerate("<>"):
        art.text(art.key((i * half, top, i * half + half, top + 20), sign == pressed), sign, 2)
    art.save(name)


def main():
    single("Enter", ["enter"], 2)
    single("Esc", "ESC", 2)
    for letter in "ACDEFRTWYZ":
        single(letter, letter, 3)
    for name, sign in {"Left": "<", "Right": ">", "Up": "^"}.items():
        single(name, sign, 3 if sign in "<>" else 2)
    single("Tab", "TAB", 2)
    single("Del", "DEL", 2)
    single("Shift", "SHIFT", 2, width=48)
    single("SpaceKey", "SPACE", 2, width=80)
    page("PageUp", "^")
    page("PageDown", "v")
    single("Space", "SPACE", 2, width=48, height=24)
    single("SpacePressed", "SPACE", 2, width=48, height=24, down=True)
    arrows("Arrows")
    arrows("ArrowsLeft", "<")
    arrows("ArrowsRight", ">")
    art = Art(32, 32, 2)
    for i, sign in enumerate("^v"):
        art.text(art.key((5, i * 16, 27, i * 16 + 16), radius=3), sign, 2)
    art.save("ArrowsUpDown")

    single("text/Space", "SPACE", 2, 48, 24, 1)
    single("text/Esc", "ESC", 2, 30, 24, 1)
    single("text/Enter", ["enter"], 2, 26, 24, 1)
    single("text/R", "R", 2, 24, 24, 1)
    single("text/Y", "Y", 2, 24, 24, 1)
    page("text/PageUp", "^", 24, 1)
    page("text/PageDown", "v", 24, 1)
    arrows("text/Arrows", height=24, width=30, scale=1)


if __name__ == "__main__":
    main()
