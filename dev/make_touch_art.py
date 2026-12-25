#!/usr/bin/env python3
"""Desenha os botoes de toque de ui/touch/art e o icone do aplicativo.

Uso: python3 dev/make_touch_art.py     (precisa do Pillow)

As cores sao as dos menus do original; os sinais sao de pixel, como as letras dele.
"""
from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parent.parent / "ui" / "touch" / "art"
SMOOTH = 4
DARK, RIM, MARK, YELLOW = (56, 51, 48), (160, 151, 144), (240, 236, 232), (255, 208, 0)

SIGNS = {
    "Left": "...# ..## .### #### .### ..## ...#",
    "Right": "#... ##.. ###. #### ###. ##.. #...",
    "Jump": "...#... ..###.. .#####. ####### ..###.. ..###.. ..###..",
    "Pause": "##.## ##.## ##.## ##.## ##.## ##.##",
    "Restart": "..###.# .#...## #...### #...... #.....# .#...#. ..###..",
    "Camera": ".###... #...#.. #...#.. #...#.. .###... ....##. .....##",
    "Back": "..#.... .##.... ######. .##...# ..#...# ......# ...###.",
    "Ok": "......# .....## #...##. ##.##.. .###... ..#....",
    "Edit": "...#... ..###.. .#.#.#. ####### .#.#.#. ..###.. ...#...",
    "Minus": "####### #######",
    "Plus": "..##.. ..##.. ###### ###### ..##.. ..##..",
    "Play": "#..... ###... #####. ###### #####. ###... #.....",
    "Objects": "##.##.## ##.##.## ........ ##.##.## ##.##.## ........ ##.##.## ##.##.##",
    "Options": ".##...... ######### .##...... ......... ......##. ######### ......##.",
    "Erase": "#.....# ##...## .##.##. ..###.. .##.##. ##...## #.....#",
    "Undo": "..#.... .##.... ######. .##...# ..#...# ......# ...###.",
    "Redo": "....#.. ....##. .###### #...##. #...#.. #...... .###...",
    "Turn": ".####.# #....## #...### #...... #.....# .#...#. ..###..",
}
SMALL = ["Left", "Right", "Jump", "Restart", "Back", "Ok", "Play"]


def sign(draw, center, rows, dot, color):
    x0 = round(center[0] - len(rows[0]) * dot / 2)
    y0 = round(center[1] - len(rows) * dot / 2)
    for y, row in enumerate(rows):
        for x, cell in enumerate(row):
            if cell == "#":
                draw.rectangle((x0 + x * dot, y0 + y * dot, x0 + (x + 1) * dot - 1, y0 + (y + 1) * dot - 1), color)


def disc(names, size, dot, pressed=""):
    """Um circulo para cada sinal de `names`, lado a lado."""
    image = Image.new("RGBA", (size * len(names), size))
    for i, name in enumerate(names):
        down = name == pressed
        big = Image.new("RGBA", (size * SMOOTH, size * SMOOTH))
        rim = max(size // 24, 1) * SMOOTH
        ImageDraw.Draw(big).ellipse((2, 2, big.width - 3, big.height - 3), YELLOW if down else DARK,
                                    DARK if down else RIM, rim)
        part = big.resize((size, size), Image.Resampling.BOX)
        shift = {"Left": -dot / 2, "Right": dot / 2}.get(name, 0)
        sign(ImageDraw.Draw(part), (size / 2 + shift, size / 2), SIGNS[name].split(), dot, DARK if down else MARK)
        image.paste(part, (i * size, 0))
    return image


def save(image, name):
    path = OUT / (name + ".png")
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path)


def app_icon():
    """n+ em amarelo no fundo dos menus."""
    glyph = "####.... #..#..#. #..#.### #..#..#. #..#....".split()
    for name, size, dot in (("icon", 192, 18), ("icon_foreground", 432, 30)):
        image = Image.new("RGBA", (size, size), (*DARK, 255) if name == "icon" else (0, 0, 0, 0))
        sign(ImageDraw.Draw(image), (size / 2, size / 2), glyph, dot, YELLOW)
        save(image, name)
    save(Image.new("RGBA", (432, 432), DARK), "icon_background")


def main():
    for name in SIGNS:
        large = name in ("Left", "Right", "Jump")
        size, dot = (256, 18) if large else (128, 9)
        save(disc([name], size, dot), name)
        if large:
            save(disc([name], size, dot, name), name + "Pressed")
    save(disc(["Left", "Right"], 64, 5), "Arrows")
    save(disc(["Left", "Right"], 64, 5, "Left"), "ArrowsLeft")
    save(disc(["Left", "Right"], 64, 5, "Right"), "ArrowsRight")
    for name in SMALL:  # no meio dos textos, no tamanho exato
        save(disc([name], 26, 2), "text/" + name)
    save(disc(["Left", "Right"], 26, 2), "text/Arrows")
    app_icon()


if __name__ == "__main__":
    main()
