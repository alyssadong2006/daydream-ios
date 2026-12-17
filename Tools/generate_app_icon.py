#!/usr/bin/env python3
"""Generate Daydream's opaque 1024px chibi-star iPhone icon."""

from pathlib import Path
import struct
import zlib

SIZE = 64
SCALE = 16
INK = (89, 64, 110)
DEEP = (112, 77, 126)
SKY = (237, 231, 255)
WHITE = (255, 253, 253)
CREAM = (255, 250, 224)
YELLOW = (255, 225, 128)
GOLD = (246, 193, 103)
SHADOW = (227, 166, 100)
PINK = (250, 164, 194)
LIGHT_PINK = (255, 207, 223)
LAVENDER = (191, 171, 233)
MINT = (182, 232, 213)
BLUE = (178, 215, 250)

pixels = [[SKY for _ in range(SIZE)] for _ in range(SIZE)]


def rect(x, y, width, height, color):
    for yy in range(max(0, y), min(SIZE, y + height)):
        for xx in range(max(0, x), min(SIZE, x + width)):
            pixels[yy][xx] = color


def sprite(x, y, rows, colors):
    for yy, row in enumerate(rows):
        for xx, char in enumerate(row):
            if char in colors:
                rect(x + xx, y + yy, 1, 1, colors[char])


# Full-bleed pastel sky: no drawn square border for iOS to crop at its corners.
for y in range(SIZE):
    for x in range(SIZE):
        if y > 47:
            base = (230, 242, 244) if x < 36 else (250, 232, 247)
        elif y > 32:
            base = (245, 236, 254)
        else:
            base = SKY
        if (x // 8 + y // 8) % 2 == 0:
            base = tuple(min(255, channel + 4) for channel in base)
        pixels[y][x] = base

# Dreamy pixel clouds framing the character, not covering its expression.
sprite(6, 13, [
    "....wwww......",
    "..wwwwwwww....",
    ".wwwwwwwwww...",
    "wwwwwwwwwwww..",
    ".bbbbbbbbbb..."
], {"w": WHITE, "b": BLUE})
sprite(44, 14, [
    ".....wwww.....",
    "..wwwwwwww...",
    ".wwwwwwwwwww..",
    "wwwwwwwwwwwwww",
    ".mmmmmmmmmmmm."
], {"w": WHITE, "m": MINT})
sprite(5, 48, [
    "...wwwww......", ".wwwwwwwww....", "wwwwwwwwwwww..", ".bbbbbbbbbb..."
], {"w": WHITE, "b": BLUE})
sprite(46, 50, [
    "....wwww.....", ".wwwwwwwww...", "wwwwwwwwwwww.", ".pppppppppp.."
], {"w": WHITE, "p": LIGHT_PINK})

# Tiny stars and hearts decorate the space around the mascot.
sprite(9, 27, ["..y..", "..y..", "yyyyy", "..y..", "..y.."], {"y": YELLOW})
sprite(50, 24, ["..b..", "..b..", "bbbbb", "..b..", "..b.."], {"b": BLUE})
sprite(45, 9, [".pp.pp.", "ppppppp", ".ppppp.", "..ppp..", "...p..."], {"p": PINK})
for x, y, c in [(15, 9, GOLD), (17, 11, WHITE), (54, 34, LAVENDER),
                (12, 41, LAVENDER), (50, 41, GOLD), (16, 55, PINK)]:
    rect(x, y, 2, 2, c)

# A rounder five-point star silhouette: large face area and tiny lower rays.
outline = [(32, 8), (39, 23), (54, 25), (44, 36), (47, 50),
           (32, 43), (17, 50), (20, 36), (10, 25), (25, 23)]


def inside(x, y, polygon):
    result = False
    previous = len(polygon) - 1
    for current in range(len(polygon)):
        ax, ay = polygon[current]
        bx, by = polygon[previous]
        if (ay > y) != (by > y):
            crossing = (bx - ax) * (y - ay) / (by - ay) + ax
            if x < crossing:
                result = not result
        previous = current
    return result


mask = [[inside(x + 0.5, y + 0.5, outline) for x in range(SIZE)] for y in range(SIZE)]
for y in range(SIZE):
    for x in range(SIZE):
        if not mask[y][x]:
            continue
        edge = any(
            not (0 <= x + dx < SIZE and 0 <= y + dy < SIZE and mask[y + dy][x + dx])
            for dx, dy in ((-2, 0), (2, 0), (0, -2), (0, 2))
        )
        if edge:
            color = INK
        elif y < 21:
            color = CREAM
        elif y < 40:
            color = YELLOW
        else:
            color = GOLD
        if not edge and x > 40 and y > 24:
            color = GOLD if y < 42 else SHADOW
        if not edge and x < 25 and 22 < y < 43:
            color = CREAM
        pixels[y][x] = color

# Gloss on the upper left arm and top ray; small highlights follow the pixel grid.
rect(19, 27, 4, 2, WHITE)
rect(23, 25, 3, 1, WHITE)
rect(30, 15, 2, 5, WHITE)
rect(29, 20, 2, 2, CREAM)
rect(44, 28, 3, 1, CREAM)

# Soft pink bow tucked by the upper left ray, drawn over the star outline.
sprite(18, 17, [
    "..oopp....ppoo..",
    ".oppppp..pppppo.",
    "opplllpppplllppo",
    "opplllpppplllppo",
    ".opppppppppppo..",
    "..ooopppppooo..."
], {"o": INK, "p": PINK, "l": LIGHT_PINK})
rect(25, 19, 5, 4, INK)
rect(26, 19, 3, 3, LIGHT_PINK)
rect(27, 20, 1, 1, WHITE)

# Chibi expression: eyes well inside the face, catchlights, rosy cheeks and a smile.
rect(25, 29, 3, 5, INK)
rect(37, 29, 3, 5, INK)
rect(25, 30, 1, 2, WHITE)
rect(37, 30, 1, 2, WHITE)
rect(26, 33, 1, 1, DEEP)
rect(38, 33, 1, 1, DEEP)
rect(20, 36, 4, 2, PINK)
rect(21, 35, 2, 1, LIGHT_PINK)
rect(41, 36, 4, 2, PINK)
rect(42, 35, 2, 1, LIGHT_PINK)
rect(30, 37, 1, 1, DEEP)
rect(31, 38, 3, 1, DEEP)
rect(34, 37, 1, 1, DEEP)
rect(32, 36, 1, 1, PINK)

# Little chibi feet peeking out from the bottom points.
rect(23, 48, 6, 3, INK)
rect(24, 48, 4, 2, LAVENDER)
rect(35, 48, 6, 3, INK)
rect(36, 48, 4, 2, LAVENDER)
rect(24, 48, 1, 1, WHITE)
rect(36, 48, 1, 1, WHITE)

# Straight-alpha-free RGB PNG; iOS will round the icon corners itself.
def chunk(kind, data):
    body = kind + data
    return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)


width = height = SIZE * SCALE
scanlines = bytearray()
for y in range(height):
    scanlines.append(0)
    for r, g, b in pixels[y // SCALE]:
        scanlines.extend((r, g, b) * SCALE)

png = (b"\x89PNG\r\n\x1a\n"
       + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
       + chunk(b"IDAT", zlib.compress(scanlines, 9))
       + chunk(b"IEND", b""))

out = Path(__file__).resolve().parents[1] / "DaydreamHub/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
out.parent.mkdir(parents=True, exist_ok=True)
out.write_bytes(png)
print(out)
