"""Draws the floors of Tower as SVG, so they are sharp on any phone. After the art of iamkun/tower_game (MIT).
python tool/render/tower/block.py <out dir>"""
import sys

W, H = 188, 134
RED = dict(roof='#efe8d8', band='#b95a2d', wall='#f0543a', side='#ff6b4a', light='#ff6f4c', dark='#da4d27', warm='#fe5a2e', arch='#ffa688', frame='#504964', glass='#00c8f4', shine='#9adff6')
GOLD = dict(roof='#fff398', band='#ffae1f', wall='#ffab28', side='#ffb734', light='#ffb734', dark='#ffa81b', warm='#ffae1f', arch='#ffd360', frame='#ffa646', glass='#ffe4ac', shine='#ffefad')
LIGHT = [(34, 27, 11, 6), (81, 53.5, 18, 8.5), (77.7, 90.7, 16, 6.5), (22.7, 92, 11, 4), (156.7, 81.5, 9, 3.7), (140, 18, 11.3, 4.5)]
DARK = [(78.3, 25, 17, 7), (99, 79.7, 11, 7.3), (22.3, 67.3, 8, 5.7), (158, 67.3, 8, 5.7), (70.7, 120.7, 11.3, 6.7), (148, 119, 11.3, 6.7)]
WARM = [(88.7, 102.3, 20.7, 8.3), (23.3, 119, 20.7, 8.3), (156.7, 92.7, 15, 7.3)]


def rect(x, y, w, h, c):
    return f'<rect x="{x:g}" y="{y:g}" width="{w:g}" height="{h:g}" fill="{c}"/>'


def arch(cx, r, y0, y1, c):
    return f'<path d="M{cx - r:g} {y1:g}V{y0:g}A{r:g} {r:g} 0 0 1 {cx + r:g} {y0:g}V{y1:g}Z" fill="{c}"/>'


def window(cx, c, i):
    pane = f'M{cx - 14.1:g} 110.5V53.8A14.1 14.1 0 0 1 {cx + 14.1:g} 53.8V110.5Z'
    shine = [((63, 38), (51.5, 56), (68, 56), (68, 38)), ((47.7, 59), (67.2, 59), (67.2, 67.3), (39, 94), (39, 68)), ((67.2, 70.6), (67.2, 76.4), (39, 103.4), (39, 97))]
    return (
        arch(cx, 25.2, 53.8, 69, c['arch']) + arch(cx, 17.8, 53.8, 115, c['frame'])
        + f'<clipPath id="g{i}"><path d="{pane}"/></clipPath><g clip-path="url(#g{i})">' + rect(cx - 15, 36, 30, 76, c['glass'])
        + ''.join('<polygon points="' + ' '.join(f'{cx - 53.1 + a:g},{b}' for a, b in p) + f'" fill="{c["shine"]}"/>' for p in shine)
        + rect(cx - 15, 55.8, 30, 3.2, c['frame']) + '</g>'
    )


def block(c):
    out = [rect(8, 5, 172, H - 5, c['wall'])]
    # Lighter bricks run up both corners, long and short in turn, and stick out a little.
    step = (H - 18) / 14
    for k in range(14):
        w = 8.5 if k % 2 else 12.5
        out += [rect(x, 18 + k * step, w, step + .2, c['side']) for x in (8, 180 - w)]
    tooth = (H - 5) / 24
    for k in range(0, 24, 2):
        y = 5 + k * tooth
        out += [rect(x, y, 2.4, tooth, c['band'] if y < 17 else c['side']) for x in (6, 179.6)]
    for x, d in ((56, -1.6), (121.3, 1.6)):
        out += [rect(x, 18, 10.6, 14, c['side']), rect(x, 113, 10.6, 11.2, c['side']), rect(x + d, 124, 10.6, 10, c['side'])]
    for spots, k in ((LIGHT, 'light'), (DARK, 'dark'), (WARM, 'warm')):
        out += [rect(*s, c[k]) for s in spots]
    out += [rect(7.4, 5, 173.2, 13, c['band']), rect(0, 0, W, 5.6, c['roof']), window(53.1, c, 0), window(134.4, c, 1)]
    return ''.join(out)


def svg(h, body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{h}">{body}</svg>'


if __name__ == '__main__':
    rope = '<path d="M14 41L94 2L174 41" fill="none" stroke="#42210b" stroke-width="2.7" stroke-linejoin="round"/>'
    for name, s in {'block': svg(H, block(RED)), 'block-perfect': svg(H, block(GOLD)), 'block-rope': svg(174, f'{rope}<g transform="translate(0 40.2)">{block(RED)}</g>')}.items():
        open(f'{sys.argv[1]}/{name}.svg', 'w', encoding='utf-8', newline='\n').write(s)
