"""An SVG path as points, for painting the HUD's own pictures on a thing (trip_fluids.py: the liquids on a can's band, read out of app.vue: one drawing for both).
Knows M L H V C A Z, big and small."""
import math
import re

ARGS = {'M': 2, 'L': 2, 'H': 1, 'V': 1, 'C': 6, 'A': 7, 'Z': 0}


def _arc(x0, y0, rx, ry, turn, large, sweep, x1, y1, n=24):
    """The points of an elliptical arc (the SVG standard's own way from its two ends to its middle)."""
    if (x0, y0) == (x1, y1) or not rx or not ry:
        return [(x1, y1)]
    p, (c, s) = math.radians(turn), (math.cos(math.radians(turn)), math.sin(math.radians(turn)))
    dx, dy = (x0 - x1) / 2, (y0 - y1) / 2
    x, y = c * dx + s * dy, -s * dx + c * dy
    grow = math.sqrt(max(1, (x / rx) ** 2 + (y / ry) ** 2))
    rx, ry = abs(rx) * grow, abs(ry) * grow
    k = math.sqrt(max(0, (rx * ry) ** 2 / ((rx * y) ** 2 + (ry * x) ** 2) - 1)) * (-1 if large == sweep else 1)
    mx, my = k * rx * y / ry, -k * ry * x / rx
    cx, cy = c * mx - s * my + (x0 + x1) / 2, s * mx + c * my + (y0 + y1) / 2
    a = math.atan2((y - my) / ry, (x - mx) / rx)
    d = (math.atan2((-y - my) / ry, (-x - mx) / rx) - a) % (2 * math.pi)
    d -= 0 if sweep else 2 * math.pi
    at = [a + d * i / n for i in range(1, n + 1)]
    return [(cx + rx * math.cos(t) * math.cos(p) - ry * math.sin(t) * math.sin(p), cy + rx * math.cos(t) * math.sin(p) + ry * math.sin(t) * math.cos(p)) for t in at]


def outlines(d):
    """[[(x, y) ...] ...]: each closed shape of it."""
    out, pts, x, y = [], [], 0.0, 0.0
    for cmd, rest in re.findall(r'([MLHVCAZmlhvcaz])([^MLHVCAZmlhvcaz]*)', d):
        up, rel, nums = cmd.upper(), cmd.islower(), [float(v) for v in re.findall(r'-?(?:\d+\.\d+|\.\d+|\d+)', rest)]
        if up == 'Z':
            if pts:
                x, y = pts[0]
                out.append(pts)
            pts = []
            continue
        for i in range(0, len(nums), ARGS[up]):
            v = nums[i:i + ARGS[up]]
            ox, oy = (x, y) if rel else (0.0, 0.0)
            if up == 'M' and i == 0:
                if pts:
                    out.append(pts)
                pts = []
            if not pts and not (up == 'M' and i == 0):
                pts = [(x, y)]
            if up == 'H':
                new = [(ox + v[0], y)]
            elif up == 'V':
                new = [(x, oy + v[0])]
            elif up == 'C':
                a, b, c = [(ox + v[k], oy + v[k + 1]) for k in (0, 2, 4)]
                new = [tuple((1 - t) ** 3 * p + 3 * (1 - t) ** 2 * t * q + 3 * (1 - t) * t * t * r + t ** 3 * s for p, q, r, s in zip((x, y), a, b, c)) for t in (k / 12 for k in range(1, 13))]
            elif up == 'A':
                new = _arc(x, y, v[0], v[1], v[2], bool(v[3]), bool(v[4]), ox + v[5], oy + v[6])
            else:
                new = [(ox + v[0], oy + v[1])]
            pts += new
            x, y = pts[-1]
    return out + ([pts] if pts else [])


def mask(d, w, h, box=24, fine=4):
    """The path (drawn in a square of `box`) filled, w x h pixels, as an 'L' picture: a shape within a shape is a hole."""
    from PIL import Image, ImageChops, ImageDraw
    im = Image.new('1', (w * fine, h * fine))
    for pts in outlines(d):
        one = Image.new('1', im.size)
        ImageDraw.Draw(one).polygon([(px / box * im.width, py / box * im.height) for px, py in pts], fill=1)
        im = ImageChops.logical_xor(im, one)
    return im.convert('L').resize((w, h), Image.LANCZOS)
