"""Erzeugt die Tafelschrift der Werbebilder als Swift-Strichdaten (Frontstage/App/DebugShowcaseInk.swift).

Aufruf: uv run --no-project --with Hershey-Fonts python scripts/werbebilder_striche.py
Die Buchstaben stammen aus den freien Hershey-Strichschriften (A. V. Hershey, U.S. National Bureau of Standards),
leicht geneigt und verwackelt. Fester Zufallsstart: gleiche Ausgabe bei jedem Lauf.
"""
import math
import pathlib
import random

from HersheyFonts import HersheyFonts

rng = random.Random(8)
font = HersheyFonts()
font.load_default_font("futural")
font.normalize_rendering(1.0)


def text(s, x, y, size, color="k", width=6):
    """Schreibt `s` mit der Grundlinie bei y; ^2 wird hochgestellt."""
    out = []
    i = 0
    while i < len(s):
        ch, scale, lift = s[i], size, 0
        if ch == "^":
            i += 1
            ch, scale, lift = s[i], size * 0.6, size * 0.45
        if ch == " ":
            x += size * 0.42
            i += 1
            continue
        if ch == "|":
            strokes, right = [[(0, 0.0), (0, 0.95)]], 0.1
        else:
            strokes = [list(st) for st in font.strokes_for_text(ch)]
            xs = [p[0] for st in strokes for p in st]
            left, right = min(xs), max(xs) - min(xs)
            strokes = [[(px - left, py) for px, py in st] for st in strokes]
        dy, tilt = rng.uniform(-0.02, 0.02), rng.uniform(0.06, 0.13)
        for st in strokes:
            pts = [
                (x + (px + tilt * py + rng.uniform(-0.008, 0.008)) * scale,
                 y - lift - (py + dy + rng.uniform(-0.008, 0.008)) * scale)
                for px, py in st
            ]
            out.append((color, width, pts))
        x += (right + 0.17) * scale
        i += 1
    return out


def curve(points, color, width, wobble=1.2):
    return [(color, width, [(x + rng.uniform(-wobble, wobble), y + rng.uniform(-wobble, wobble)) for x, y in points])]


def line(a, b, color="k", width=5, n=14):
    return curve([(a[0] + (b[0] - a[0]) * t / n, a[1] + (b[1] - a[1]) * t / n) for t in range(n + 1)], color, width)


def circle(cx, cy, r, color, width=6):
    return curve([(cx + r * math.cos(t / 22 * 2 * math.pi + 0.5), cy + r * math.sin(t / 22 * 2 * math.pi + 0.5)) for t in range(25)], color, width)


# Tafel, 1600 x 900, Karo 50: eine Einheit sind zwei Kästchen.
ox, oy, u = 400, 400, 100
board = []
board += line((130, oy), (870, oy), n=30) + line((845, oy - 16), (872, oy), n=3) + line((845, oy + 16), (872, oy), n=3)
board += line((ox, 870), (ox, 40), n=30) + line((ox - 16, 66), (ox, 38), n=3) + line((ox + 16, 66), (ox, 38), n=3)
for k in (-2, -1, 1, 2, 3, 4):
    board += line((ox + k * u, oy - 10), (ox + k * u, oy + 10), n=3)
for k in (-4, -3, -2, -1, 1, 2, 3):
    board += line((ox - 10, oy - k * u), (ox + 10, oy - k * u), n=3)
board += text("x", 880, oy + 40, 38) + text("y", ox + 26, 62, 38)
board += text("1", ox + u - 8, oy + 48, 32) + text("1", ox - 36, oy - u + 12, 32)
par = [(-1.72 + i * 5.44 / 44) for i in range(45)]
board += curve([(ox + x * u, oy - ((x - 1) ** 2 - 4) * u) for x in par], "b", 8)
board += circle(ox - u, oy, 20, "g") + circle(ox + 3 * u, oy, 20, "g") + circle(ox + u, oy + 4 * u, 20, "r")
board += text("S", ox + u + 34, oy + 4 * u + 34, 48, "r", 7)
board += text("f(x) = (x - 1)^2 - 4", 960, 190, 56, "b", 7)
board += text("Scheitelpunkt", 960, 330, 52) + text("S (1 | -4)", 960, 420, 66, "r", 7)
board += text("Nullstellen", 960, 560, 52) + text("x = -1 und x = 3", 960, 650, 60, "g", 7)
board += line((955, 676), (1420, 672), "g", 6)

# Arbeitsblatt, A4 in Punkten (595 x 842): Antworten auf den Linien, siehe DebugShowcase.writeWorksheet.
sheet = []
for value, x in (("S (2 | 1)", 62), ("S (-1 | -2)", 232), ("S (0 | 3)", 410)):
    sheet += text(value, x, 356, 21, "b", 3.4)
sheet += text("f(x) = (x - 2)^2 + 1", 84, 458, 21, "b", 3.4)
sheet += text("g(x) = (x + 1)^2 - 2", 84, 502, 21, "b", 3.4)
sheet += curve([(300, 448), (306, 456), (322, 432)], "r", 3.6, 0.3) + curve([(300, 492), (306, 500), (322, 476)], "r", 3.6, 0.3)


def encode(strokes):
    return [f"{c};{w};" + " ".join(f"{x:.1f},{y:.1f}" for x, y in pts) for c, w, pts in strokes]


def swift(name, strokes):
    body = "\n".join("      " + row for row in encode(strokes))
    return f'    static let {name} = """\n{body}\n      """\n'


right_edge = max(x for _, _, pts in board for x, _ in pts)
assert right_edge < 1520, f"Tafelschrift reicht bis {right_edge:.0f} von 1600"

out = pathlib.Path(__file__).parent.parent / "Frontstage" / "App" / "DebugShowcaseInk.swift"
out.write_text(
    "#if DEBUG\n"
    "  /// Tafelschrift der Werbebilder, erzeugt von `scripts/werbebilder_striche.py` – nicht von Hand ändern.\n"
    "  /// Je Zeile ein Strich: Farbe;Breite;x,y x,y …\n"
    "  enum DebugShowcaseInk {\n" + swift("board", board) + "\n" + swift("sheet", sheet) + "  }\n#endif\n",
    encoding="utf-8", newline="\n")

# Vorschau zum Ansehen
import sys
if len(sys.argv) > 1:
    col = {"k": "#111", "r": "#c22", "b": "#15c", "g": "#183"}
    def svg(strokes, w, h, sc=1, dx=0):
        return "".join(f'<polyline fill="none" stroke-linecap="round" stroke-linejoin="round" stroke="{col[c]}" stroke-width="{wd*sc}" points="' + " ".join(f"{x*sc+dx:.1f},{y*sc:.1f}" for x, y in p) + '"/>' for c, wd, p in strokes)
    pathlib.Path(sys.argv[1]).write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="2300" height="900"><rect width="2300" height="900" fill="#fff"/>{svg(board,1600,900)}{svg(sheet,595,842,1,1650)}</svg>')
