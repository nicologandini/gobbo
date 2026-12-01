#!/usr/bin/env python3
"""Draws Gobbo and Goccia in every pose they need.

The poses in app/figures/*.svg are rigs: limbs and motion around a placeholder body and head. Each
mascot swaps in its own shapes, so both share the same motions. Output goes to
app/Resources/figures/<mascot>/<pose>.svg.
"""
import json
import math
import re
from pathlib import Path

root = Path(__file__).resolve().parent.parent
res = root / "app" / "Resources"
figs = res / "figures"
base = root / "app" / "figures"   # hand-drawn poses, not bundled
exercises = json.loads((res / "exercises.json").read_text())

PLACEHOLDER_BODY = '<path data-part="body" d="M43 29 L53 29 A8 8 0 0 1 61 37 L61 49 A13 13 0 0 1 48 62 A13 13 0 0 1 35 49 L35 37 A8 8 0 0 1 43 29 Z" fill="#D97757" stroke="none"/>'
PLACEHOLDER_HEAD = '<circle cx="48" cy="29" r="13" fill="#D97757" stroke="none"/>'
TOPPER = re.compile(r'\s*<g data-part="topper">.*?</g>', re.S)

# ---- The cast. Each one swaps the placeholder torso and head for its own shapes. ----

GLOW = "#FF7A59"  # yellow disappears on the paper, so the stretch glows coral


def lines(xs, y_top, y_bottom, color, width=1.3, wave=0.0):
    """Vertical ridges or strands. y_top/y_bottom can be numbers or functions of x."""
    out = []
    for x in xs:
        y1 = y_top(x) if callable(y_top) else y_top
        y2 = y_bottom(x) if callable(y_bottom) else y_bottom
        if wave:
            d, y, flip, step = f"M{x} {y1:.1f}", y1, 1, 4.0
            while y + step <= y2:
                d += f" Q{x + wave * flip:.1f} {y + step / 2:.1f} {x} {y + step:.1f}"
                y, flip = y + step, -flip
        else:
            d = f"M{x} {y1:.1f} L{x} {y2:.1f}"
        out.append(f'<path d="{d}" stroke="{color}" stroke-width="{width}" opacity="0.8"/>')
    return "".join(out)


class Mascot:
    """One mascot's shapes. torso(top) draws the body from `top` down to the hips, decor(y1, y2)
    its texture between two heights. Head moves use joint() (tilts) and neck() (slides)."""
    lift = 6
    x1, x2 = 35, 61
    color = "#EDBB5F"
    hi, sh = "#F8D894", "#E2A84E"   # highlight down the left of the tube, shade down the right

    def torso(self, top, decor_from=None): raise NotImplementedError
    def decor(self, y1, y2): return ""
    def head(self): raise NotImplementedError

    def tone_xs(self):
        return [(self.x1 + 3.2, self.hi, 2.2), (self.x2 - 2.8, self.sh, 3.2)]

    def tones(self, y1, y2):
        """Volume: a soft highlight down the left of the tube and a shade down the right. Solid tints,
        so the head's and the torso's overlap without a seam."""
        out = []
        for x, color, w in self.tone_xs():
            a = y1(x) if callable(y1) else y1
            b = y2(x) if callable(y2) else y2
            if b - a > 2:
                out.append(f'<path d="M{x:g} {a:.1f} L{x:g} {b:.1f}" stroke="{color}" stroke-width="{w}"/>')
        return "".join(out)

    def strokes(self):
        """Every vertical stroke on the tube (tones, then ridges or strands): what bends through a tilt."""
        xs = getattr(self, "xs", None) or ()
        return ([(x, c, w, None) for x, c, w in self.tone_xs()]
                + [(x, self.line_color, self.line_width, 0.8) for x in xs])

    def joint(self, uid, angles, timing):
        r = (self.x2 - self.x1) / 2
        disc = f'<circle cx="48" cy="41" r="{r}" fill="{self.color}" stroke="none"/>'
        bent = self.bent_lines(angles, timing)
        if bent:
            return disc + bent
        return (f'<clipPath id="j{uid}"><circle cx="48" cy="41" r="{r}"/></clipPath>' + disc
                + f'<g clip-path="url(#j{uid})">{self.decor(41 - r, 41 + r)}</g>')

    def bent_lines(self, angles, timing):
        """Ridges or strands that curve from the upright torso into the tilted head, per frame."""
        if not getattr(self, "xs", None):
            return ""
        top_y = 43 - self.lift - 0.5            # where the head's lines end
        out = []
        for x, color, width, opacity in self.strokes():
            frames = [bend_curve(x, top_y, a) for a in angles]
            fade = f' opacity="{opacity}"' if opacity else ""
            out.append(f'<path d="{frames[0]}" stroke="{color}" stroke-width="{width}"{fade}>'
                       f'<animate attributeName="d" values="{";".join(frames)}" {timing}/></path>')
        return "".join(out)

    def neck_path(self, dx):
        a, b = self.x1 + dx, self.x2 + dx
        return f"M{a:g} 37 C{a:g} 42 {self.x1} 42 {self.x1} 47 L{self.x2} 47 C{self.x2} 42 {b:g} 42 {b:g} 37 Z"

    def neck_decor(self, dxs, timing):
        if not getattr(self, "xs", None):
            return ""
        out = []
        for x, color, width, opacity in self.strokes():
            frames = [f"M{x + dx:g} 37 C{x + dx:g} 42 {x} 42 {x} 47" for dx in dxs]
            fade = f' opacity="{opacity}"' if opacity else ""
            out.append(f'<path d="{frames[0]}" stroke="{color}" stroke-width="{width}"{fade}>'
                       f'<animate attributeName="d" values="{";".join(frames)}" {timing}/></path>')
        return "".join(out)


class Gobbo(Mascot):
    """The posture one: green, big ears, big nose, a tunic with a belt."""
    lift, color = 0, "#8FBF5A"
    tunic, belt, dark = "#3F7D4E", "#6B4A2B", "#5F8B35"
    hi, sh = "#56975F", "#326640"

    def decor(self, y1, y2): return ""

    def torso(self, top, decor_from=None):
        return (f'<path data-part="body" d="M35 {top} L61 {top} L62 55 Q62 62 55 62 L41 62 Q34 62 34 55 Z" fill="{self.tunic}" stroke="none"/>'
                f'<path d="M38 {max(top, 44)} L37.6 58" stroke="{self.hi}" stroke-width="2"/>'
                f'<path d="M34.5 53.5 L61.5 53.5" stroke="{self.belt}" stroke-width="3.4" stroke-linecap="butt"/>'
                f'<rect x="45.6" y="51.2" width="4.8" height="4.6" rx="1" fill="#F2C94C" stroke="none"/>')

    def head(self):
        return (f'<path d="M36 25 Q25 17 21.5 23 Q22 32 36 34 Z" fill="{self.color}" stroke="none"/><path d="M34 27.5 Q28 24 25.5 25" stroke="{self.dark}" stroke-width="1.6"/>'
                f'<path d="M60 25 Q71 17 74.5 23 Q74 32 60 34 Z" fill="{self.color}" stroke="none"/><path d="M62 27.5 Q68 24 70.5 25" stroke="{self.dark}" stroke-width="1.6"/>'
                f'<path d="M34 29 Q34 15 48 15 Q62 15 62 29 Q62 43 48 43 Q34 43 34 29 Z" fill="{self.color}" stroke="none"/>'
                f'<path d="M38.5 24 Q40.5 19 45.5 18" stroke="#B5DA84" stroke-width="2.2"/>'
                f'<path d="M45 15.5 Q42 10 45 7.5 M48 15 Q48 9 51 6.5 M51.5 15.5 Q54 11 57.5 10.5" stroke="{INK}" stroke-width="2"/>')


class Goccia(Mascot):
    """The water one: a drop. Head and torso are one teardrop."""
    lift, color, hi, sh = 2, "#58A9DD", "#A9D8F3", "#3F8CC2"

    def decor(self, y1, y2): return ""

    def torso(self, top, decor_from=None):
        return (f'<path data-part="body" d="M34 {top} L62 {top} Q66 41 65 49 A17 14 0 0 1 48 63 A17 14 0 0 1 31 49 Q30 41 34 {top} Z" fill="{self.color}" stroke="none"/>'
                f'<path d="M36 50 Q38 57 44 59" stroke="{self.hi}" stroke-width="2.4"/>')

    def head(self):
        return (f'<path d="M50 7 Q49 12 57 18 Q64 23 64.5 33 L64 41 L32 41 L31.5 33 Q32 23 39 18 Q46 13 50 7 Z" fill="{self.color}" stroke="none"/>'
                f'<path d="M36.5 28 Q37.5 22.5 42 18.5" stroke="{self.hi}" stroke-width="2.6"/>')


NECK_JOINT = re.compile(r'<path data-part="body" data-neck="joint"[^>]*/>\s*<circle data-part="joint"[^>]*/>')
NECK_BRIDGE = re.compile(r'<path data-part="body" data-neck="bridge" d="M35 (\d+) [^"]*"[^>]*/>\s*'
                         r'<path data-part="neck" d="[^"]*" fill="[^"]*" stroke="none">\s*<animate attributeName="d" values="([^"]*)" ([^/]*)/>\s*</path>')
HEAD_TILT = re.compile(r'<g data-part="head">\s*<animateTransform attributeName="transform" type="rotate" values="([^"]*)" ([^/]*)/>')
_uid = [0]


def mascot(name, p):
    def make(svg: str) -> str:
        _uid[0] += 1
        uid = f"{name}{_uid[0]}"
        svg = TOPPER.sub("", svg)
        if NECK_JOINT.search(svg):                       # neck stretch: tilt bends at a round joint
            tilt = HEAD_TILT.search(svg)
            angles = [float(v.split()[0]) for v in tilt.group(1).split(";")]
            svg = NECK_JOINT.sub(lambda m: p.torso(41, decor_from=47 if p.bent_lines([0], '') else None) + p.joint(uid, angles, tilt.group(2)), svg)
        elif (m := NECK_BRIDGE.search(svg)):              # chin tuck: the neck curves as the head slides
            top, values, timing = int(m.group(1)), m.group(2), m.group(3)
            dxs = [float(v.split()[0][1:]) - 35 for v in values.split(";")]
            frames = ";".join(p.neck_path(dx) for dx in dxs)
            neck = (f'<path data-part="neck" d="{p.neck_path(dxs[0])}" fill="{p.color}" stroke="none">'
                    f'<animate attributeName="d" values="{frames}" {timing}/></path>')
            svg = svg.replace(m.group(0), p.torso(top) + neck + p.neck_decor(dxs, timing))
        else:
            assert svg.count(PLACEHOLDER_BODY) == 1
            svg = svg.replace(PLACEHOLDER_BODY, p.torso(29 - p.lift))
        assert svg.count(PLACEHOLDER_HEAD) == 1
        svg = svg.replace(PLACEHOLDER_HEAD, p.head())
        svg = svg.replace('<g data-part="face">', f'<g data-part="face" transform="translate(0 -{p.lift})">')
        svg = svg.replace('id="cp-glow"', f'id="cp-glow-{uid}"').replace("url(#cp-glow)", f"url(#cp-glow-{uid})")
        svg = svg.replace('stop-color="#FFC857"', f'stop-color="{GLOW}"')
        # The peek hangs its eyes just over the card's edge, so taller heads sit lower to line up.
        svg = svg.replace('<g data-part="lift">', f'<g data-part="lift" transform="translate(0 {p.lift})">', 1)
        if hasattr(p, "dark"):
            svg = nose(svg, p.dark)
        return svg.replace("<svg ", f'<svg data-character="{name}" ', 1)
    return make


EYE = re.compile(r'<ellipse cx="([\d.]+)" cy="([\d.]+)" rx="[\d.]+" ry="[\d.]+" fill="#2B2420" stroke="none"'
                 r'(?:/>|>\s*<animate attributeName="ry" values="([^"]*)" ([^/]*)/>\s*</ellipse>)')


CHEEK = re.compile(r'<circle cx="([\d.]+)" cy="([\d.]+)" r="[\d.]+" fill="#F2A58A"')


def nose(svg: str, fill: str) -> str:
    """Between the cheeks, or just ahead of the only one in profile."""
    def add(m):
        cheeks = [(float(c.group(1)), float(c.group(2))) for c in CHEEK.finditer(m.group(0))]
        if not cheeks:
            return m.group(0)
        x = sum(c[0] for c in cheeks) / len(cheeks) + (6.5 if len(cheeks) == 1 else 0)
        return m.group(0)[:-4] + f'<ellipse cx="{x:g}" cy="{cheeks[0][1] - 2.6:g}" rx="3.6" ry="2.5" fill="{fill}" stroke="none"/></g>'
    return re.sub(r'<g data-part="face"[^>]*>.*?</g>', add, svg, flags=re.S)


def catchlights(svg: str) -> str:
    """A tiny white catchlight up and to the right of every open eye. Blinking eyes take it with them."""
    def add(m):
        light = f'<circle cx="{float(m.group(1)) + 0.6:g}" cy="{float(m.group(2)) - 0.9:g}" r="0.62" fill="#FFFFFF" stroke="none"'
        if m.group(3):
            on = ";".join("1" if float(v) > 1 else "0" for v in m.group(3).split(";"))
            return m.group(0) + light + f'><animate attributeName="opacity" values="{on}" {m.group(4)}/></circle>'
        return m.group(0) + light + "/>"
    return EYE.sub(add, svg)


INK = "#2B2420"
FLOOR = re.compile(r'<ellipse cx="4\d" cy="8\d" rx="[\d.]+" ry="2.6" fill="currentColor" stroke="none" opacity="0.08">(?:\s*<animate[^>]*/>\s*</ellipse>)?|<ellipse cx="4\d" cy="8\d" rx="[\d.]+" ry="2.6" fill="currentColor" stroke="none" opacity="0.08"/>')
# Glows, motion arrows and props (door frame, chair) aren't part of the sticker, so they get no paper edge.
EXTRAS_OUT = re.compile(r'<(circle|ellipse|path) data-part="(?:glow|cue|prop)"[^>]*?(?:/>|>.*?</\1>)', re.S)


def paper(svg: str, uid: str) -> str:
    """Papercraft: the figure becomes a paper cutout. A copy of the figure without its glows and
    arrows renders only the paper around it (hard shadow, white die-cut edge, one ink outline around
    the whole silhouette); the full figure draws on top. Limbs stay ink: it's printed on paper."""
    head, inner = re.match(r"(<svg[^>]*>)(.*)</svg>", svg.strip(), re.S).groups()
    inner = FLOOR.sub("", inner).replace("currentColor", INK)
    inner = inner.replace('data-part="prop" ', 'data-part="prop" stroke="currentColor" ')   # props follow light/dark
    base = EXTRAS_OUT.sub("", inner)
    base = re.sub(r'id="([^"]+)"', r'id="\1-b"', base)
    base = re.sub(r"url\(#([^)]+)\)", r"url(#\1-b)", base)
    head = head.replace("<svg ", '<svg overflow="visible" ', 1).replace('stroke="currentColor"', f'stroke="{INK}"')
    defs = (f'<defs><filter id="paper-{uid}" x="-25%" y="-25%" width="150%" height="150%" color-interpolation-filters="sRGB">'
            '<feMorphology in="SourceAlpha" operator="dilate" radius="1.1" result="o"/>'
            '<feFlood flood-color="#3A2A20"/><feComposite in2="o" operator="in" result="outline"/>'
            '<feMorphology in="SourceAlpha" operator="dilate" radius="4.2" result="d"/>'
            '<feFlood flood-color="#FFFFFF"/><feComposite in2="d" operator="in" result="edge"/>'
            '<feOffset in="d" dx="1.8" dy="2.8" result="so"/><feFlood flood-color="#3A2A20" flood-opacity="0.26"/>'
            '<feComposite in2="so" operator="in" result="shadow"/>'
            '<feMerge><feMergeNode in="shadow"/><feMergeNode in="edge"/><feMergeNode in="outline"/></feMerge>'
            '</filter></defs>')
    return f'{head}{defs}<g data-part="paper" filter="url(#paper-{uid})">{base}</g>{inner}</svg>'


_puid = [0]


def papered(make):
    def wrapped(svg: str) -> str:
        _puid[0] += 1
        return paper(catchlights(make(svg)), f"p{_puid[0]}")
    return wrapped


STRETCHES = [Path(ex["figure"]).name for ex in exercises]
CAST = {
    "gobbo": (mascot("gobbo", Gobbo()), STRETCHES + ["wave.svg", "peek.svg", "idle.svg"]),
    "goccia": (mascot("goccia", Goccia()), ["drink.svg", "wave.svg", "peek.svg", "idle.svg"]),
}

for name, (make, files) in CAST.items():
    (figs / name).mkdir(parents=True, exist_ok=True)
    for file in files:
        svg = papered(make)((base / file).read_text())
        (figs / name / file).write_text(svg.replace("#C4623F", "#3F7D4E"))   # motion arrows in Gobbo green
