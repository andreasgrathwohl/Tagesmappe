# Rendert das App-Icon (UI-1) aus den Formen von design/icon/frontstage-app-icon.svg.
# Die SVG besteht nur aus achsenparallelen Rechtecken und einem rechtwinkligen Polygon; die Koordinaten
# werden aus der Datei gelesen, damit Quelle und PNG nicht auseinanderlaufen. Braucht Pillow (pip install pillow).
# Aufruf aus der Repo-Wurzel:
#   python scripts/render-app-icon.py . Frontstage/Resources/Assets.xcassets/AppIcon.appiconset
import json, re, sys, xml.etree.ElementTree as ET
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

root = Path(sys.argv[1]); out = Path(sys.argv[2])

def shapes(svg):
    t = ET.parse(svg).getroot(); res = []
    def walk(el, fill):
        fill = el.get('fill', fill)
        tag = el.tag.split('}')[1]
        if tag == 'rect':
            x, y = float(el.get('x', 0)), float(el.get('y', 0))
            w, h = float(el.get('width')), float(el.get('height'))
            res.append((fill, [(x, y), (x + w, y), (x + w, y + h), (x, y + h)]))
        elif tag == 'path':
            d = el.get('d'); pts = []; cx = cy = 0
            for cmd, num in re.findall(r'([MHVZ])([^MHVZ]*)', d):
                nums = [float(n) for n in num.split()]
                if cmd == 'M': cx, cy = nums
                elif cmd == 'H': cx = nums[0]
                elif cmd == 'V': cy = nums[0]
                elif cmd == 'Z': continue
                pts.append((cx, cy))
            res.append((fill, pts))
        for c in el: walk(c, fill)
    walk(t, None); return res

S = 4  # Überabtastung gegen Treppen an Kanten
def draw(svg, size, bg=None, recolor=None):
    big = Image.new('RGBA', (1024 * S, 1024 * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    for fill, pts in shapes(svg):
        if recolor: fill = recolor(fill)
        d.polygon([(x * S, y * S) for x, y in pts], fill=fill)
    if bg:
        base = Image.new('RGBA', big.size, bg); base.alpha_composite(big); big = base
    return big.resize((size, size), Image.LANCZOS)

color = root / 'design/icon/frontstage-app-icon.svg'
mono = root / 'design/icon/frontstage-app-icon-mono.svg'
out.mkdir(parents=True, exist_ok=True)

# iPad: eine Größe 1024, vollflächig, ohne Alphakanal (App Store Connect lehnt Alpha ab).
draw(color, 1024).convert('RGB').save(out / 'AppIcon-iOS-1024.png', optimize=True)
# Eingefärbter Modus (iOS 18+): Graustufen, deckend; Formen hell auf Schwarz aus der Mono-Quelle.
draw(mono, 1024, bg='#000000', recolor=lambda f: '#FFFFFF').convert('L').convert('RGB').save(out / 'AppIcon-iOS-1024-tinted.png', optimize=True)

# Mac: Apples Raster für macOS-Icons – Fläche 824 auf 1024 (Rand 100), Eckenradius ~185, leichter Schatten.
def mac_master():
    N = 1024 * S
    art = draw(color, 824 * S)
    mask = Image.new('L', art.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, art.size[0] - 1, art.size[1] - 1], radius=int(185.4 * S), fill=255)
    tile = Image.new('RGBA', art.size, (0, 0, 0, 0)); tile.paste(art, (0, 0), mask)
    canvas = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    shadow = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    sm = Image.new('L', (N, N), 0)
    ImageDraw.Draw(sm).rounded_rectangle([100 * S, 112 * S, 924 * S, 936 * S], radius=int(185.4 * S), fill=int(255 * 0.30))
    sm = sm.filter(ImageFilter.GaussianBlur(10 * S))
    shadow.putalpha(sm)
    canvas.alpha_composite(shadow)
    canvas.alpha_composite(tile, (100 * S, 100 * S))
    return canvas
master = mac_master()
mac = []
for pt in (16, 32, 128, 256, 512):
    for scale in (1, 2):
        px = pt * scale
        name = f'AppIcon-macOS-{pt}@{scale}x.png'
        master.resize((px, px), Image.LANCZOS).save(out / name, optimize=True)
        mac.append({'filename': name, 'idiom': 'mac', 'scale': f'{scale}x', 'size': f'{pt}x{pt}'})

contents = {
    'images': [
        {'filename': 'AppIcon-iOS-1024.png', 'idiom': 'universal', 'platform': 'ios', 'size': '1024x1024'},
        {'appearances': [{'appearance': 'luminosity', 'value': 'tinted'}],
         'filename': 'AppIcon-iOS-1024-tinted.png', 'idiom': 'universal', 'platform': 'ios', 'size': '1024x1024'},
    ] + mac,
    'info': {'author': 'xcode', 'version': 1},
}
(out / 'Contents.json').write_text(json.dumps(contents, indent=2) + '\n', encoding='utf-8')
