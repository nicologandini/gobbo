#!/usr/bin/env python3
"""Draws every mascot in every pose it needs.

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


class Nonno(Mascot):
    """The posture one: bald, white moustache, purple cardigan."""
    lift, color = 0, "#F3CDB0"
    wool, dark, white = "#7A6A8C", "#E0A98A", "#F4F1EC"
    hi, sh = "#9485A6", "#655676"

    def decor(self, y1, y2): return ""

    def torso(self, top, decor_from=None):
        return (f'<path data-part="body" d="M36 {top} L60 {top} Q62 48 62 57 Q62 62 57 62 L39 62 Q34 62 34 57 Q34 48 36 {top} Z" fill="{self.wool}" stroke="none"/>'
                f'<path d="M37.6 {max(top, 46)} L37.4 58" stroke="{self.hi}" stroke-width="2"/>'
                f'<path d="M48 {max(top, 44)} L48 61.5" stroke="{self.sh}" stroke-width="1.4"/>'
                f'<circle cx="50.4" cy="49" r="1.1" fill="{self.white}" stroke="none"/><circle cx="50.4" cy="55.5" r="1.1" fill="{self.white}" stroke="none"/>')

    def head(self):
        return (f'<circle cx="34.5" cy="31" r="3.4" fill="{self.color}" stroke="none"/><circle cx="61.5" cy="31" r="3.4" fill="{self.color}" stroke="none"/>'
                f'<circle cx="48" cy="29" r="14" fill="{self.color}" stroke="none"/>'
                f'<path d="M40 21 Q42.5 17.6 46.5 17" stroke="#FCE6D6" stroke-width="2.2"/>'
                f'<path d="M35.5 28.5 Q31.5 25.5 34 21 Q37.5 22.5 37 26.5 Z M60.5 28.5 Q64.5 25.5 62 21 Q58.5 22.5 59 26.5 Z" fill="{self.white}" stroke="{INK}" stroke-width="0.9"/>')

    def on_face(self, x, y):
        """Nose and moustache."""
        return (f'<path d="M{x:g} {y + 1.6:g} Q{x + 4:g} {y - .4:g} {x + 9:g} {y + 3.6:g} Q{x + 5:g} {y + 6:g} {x:g} {y + 3.8:g} Q{x - 5:g} {y + 6:g} {x - 9:g} {y + 3.6:g} Q{x - 4:g} {y - .4:g} {x:g} {y + 1.6:g} Z" '
                f'fill="{self.white}" stroke="{INK}" stroke-width="0.9"/><ellipse cx="{x:g}" cy="{y:g}" rx="3.2" ry="2.5" fill="{self.dark}" stroke="none"/>')


class Cactus(Mascot):
    """The water one. Head and torso are one column, with a flower on top."""
    lift, color, hi, sh = 2, "#6BB06B", "#95CF90", "#478A4C"

    def decor(self, y1, y2): return ""

    def torso(self, top, decor_from=None):
        return (f'<path data-part="body" d="M32 {top} L64 {top} L64 56 Q64 63 57 63 L39 63 Q32 63 32 56 Z" fill="{self.color}" stroke="none"/>'
                + lines((38, 48, 58), 50, 59, self.sh))

    def head(self):
        petals = "".join(f'<ellipse cx="48" cy="5.5" rx="3.4" ry="4.4" fill="#F29BB2" stroke="{INK}" stroke-width="0.8" transform="rotate({a} 48 10.5)"/>' for a in (0, 72, 144, 216, 288))
        return (f'<path d="M32 43 L32 27 Q32 12 48 12 Q64 12 64 27 L64 43 Z" fill="{self.color}" stroke="none"/>'
                f'<path d="M36 25 Q37 19 42 16.5" stroke="{self.hi}" stroke-width="2.4"/>'
                + petals + '<circle cx="48" cy="10.5" r="2.6" fill="#F2C94C" stroke="none"/>')


class Don(Mascot):
    """The second pack. One person, two outfits; the white one covers the face."""
    lift, color = 0, "#8B5A3F"
    limb = "#2B2420"
    top, top_hi, top_lo = "#6F2130", "#8E3443", "#4E1420"
    keeps_face = False

    def decor(self, y1, y2): return ""

    def torso(self, top, decor_from=None):
        return (f'<path data-part="body" d="M35 {top} L61 {top} Q63 48 63 57 Q63 62 58 62 L38 62 Q33 62 33 57 Q33 48 35 {top} Z" fill="{self.top}" stroke="none"/>'
                + self.outfit(max(top, 44)))


def dots(points, r, fill):
    return "".join(f'<circle cx="{x:g}" cy="{y:g}" r="{r}" fill="{fill}" stroke="none"/>' for x, y in points)


class DonBiker(Don):
    """Studded maroon leather vest, black skull cap with white flames, slim wraparound shades. The same
    face as in walk.html: origin between the eyes, half-width 17, chin at 26.5."""
    SIZE = 0.64
    FACE = 'M-16 -8 C-17.5 0 -17.5 8 -15.5 14 C-13.5 20.5 -7.5 26.5 0 26.5 C7.5 26.5 13.5 20.5 15.5 14 C17.5 8 17.5 0 16 -8 Z'
    CAP = 'M-17 -8 C-18.4 -22 -9.6 -28 0 -28 C9.6 -28 18.4 -22 17 -8 C9 -11 -9 -11 -17 -8 Z'
    FLAMES = 'M-16 -9.2 C-16.8 -11.2 -13.4 -13.0 -15.0 -16.6 C-12.0 -16.0 -12.4 -12.6 -11.4 -9.8 C-12.2 -11.4 -8.8 -13.0 -10.4 -17.3 C-7.4 -16.0 -7.8 -12.6 -6.9 -10.4 C-7.7 -11.7 -4.3 -13.0 -5.9 -17.9 C-2.9 -16.0 -3.3 -12.6 -2.3 -10.9 C-3.1 -11.9 0.3 -13.0 -1.3 -18.6 C1.7 -16.0 1.3 -12.6 2.3 -10.9 C1.5 -11.9 4.9 -13.0 3.3 -18.0 C6.3 -16.0 5.9 -12.6 6.9 -10.4 C6.1 -11.7 9.5 -13.0 7.9 -17.4 C10.9 -16.0 10.5 -12.6 11.4 -9.8 C10.6 -11.4 14.0 -13.0 12.4 -16.7 C15.4 -16.0 15.0 -12.6 16.0 -9.3'
    ROPES = ['M-15 3 C-19.5 11 -19.5 20 -17.5 27', 'M-13 12 C-15.5 20 -15 27 -12.5 28', 'M15 3 C19.5 11 19.5 20 17.5 27', 'M13 12 C15.5 20 15 27 12.5 28']
    FEATURES = '''<path d="M12 -8 C13 -1 13 6 11.5 12 C10 19 6 24 0 26.5 C7.5 26.5 13.5 20.5 15.5 14 C17.5 8 17.5 0 16 -8 Z" fill="#6A412C" stroke="none" opacity=".6"/><ellipse cx="-9" cy="7.4" rx="4.4" ry="2.4" fill="#AC7653" stroke="none" opacity=".55"/><ellipse cx="8.4" cy="7.4" rx="3" ry="2" fill="#AC7653" stroke="none" opacity=".35"/><path d="M-10.5 20.6 Q0 29.4 10.5 20.6 Q6 25.6 0 25.6 Q-6 25.6 -10.5 20.6 Z" fill="#2A1A14" stroke="none" opacity=".4"/><path d="M-2 1 C-2.4 5 -5.4 6.4 -5.4 8.8 C-5.4 11 -3 11.2 -2 10.5 C-1 11.7 1 11.7 2 10.5 C3 11.2 5.4 11 5.4 8.8 C5.4 6.4 2.4 5 2 1 Z" fill="#75482F" stroke="none"/><path d="M0 3 L0 8" stroke="#B07A57" stroke-width="1.5" stroke-linecap="round"/><path d="M-3.6 10.1 Q-2.8 9.3 -1.9 10 M3.6 10.1 Q2.8 9.3 1.9 10" stroke="#2E1A11" stroke-width="1.1" fill="none" stroke-linecap="round"/><path d="M-6.2 13.6 Q-3 12 0 12.9 Q3 12 6.2 13.6" stroke="#2A1A14" stroke-width="1.1" fill="none" opacity=".5" stroke-linecap="round"/><path d="M-6.4 16.2 C-4 14.6 -2 13.5 0 14.5 C2 13.5 4 14.6 6.4 16.2 C4 16.9 2 16.7 0 17 C-2 16.7 -4 16.9 -6.4 16.2 Z" fill="#6B4440" stroke="none"/><path d="M-6 16.4 C-3 17.4 3 17.4 6 16.4 C4.8 20.2 2.4 20.9 0 20.9 C-2.4 20.9 -4.8 20.2 -6 16.4 Z" fill="#A67A73" stroke="none"/><path d="M-5.4 16.5 Q0 17.5 5.4 16.5" stroke="#34191A" stroke-width=".9" fill="none" stroke-linecap="round"/><path d="M-2 22.2 Q0 21.7 2 22.2 Q1.4 24 0 24 Q-1.4 24 -2 22.2 Z" fill="#2A1A14" stroke="none" opacity=".8"/>'''
    SHADES = '''<path d="M-17.6 -4 C-11 -5.5 -4 -5 0 -4.2 C4 -5 11 -5.5 17.6 -4 C17.4 -.4 14 1.9 9 1.9 C4.6 1.9 2.4 .6 1.5 -1.2 C.8 -2.1 -.8 -2.1 -1.5 -1.2 C-2.4 .6 -4.6 1.9 -9 1.9 C-14 1.9 -17.4 -.4 -17.6 -4 Z" fill="#0C0C0F" stroke="#000" stroke-width=".6"/><path d="M-14.6 -3.2 L-5 -3.3 M4.6 -3.4 L10 -3.3" stroke="#6B7382" stroke-width="1" stroke-linecap="round"/>'''

    def outfit(self, y):
        return (f'<path d="M48 {y} L48 61" stroke="{self.top_lo}" stroke-width="1.4"/><path d="M37 {y + 2} Q36 54 36.4 59" stroke="{self.top_hi}" stroke-width="1.8"/>'
                + dots([(34.8, 48), (34.5, 53), (61.2, 48), (61.5, 53), (38, 60), (43, 60.4), (53, 60.4), (58, 60)], .75, "#D9DCE2")
                + dots([(50.2, 48), (50.2, 53.5)], .95, "#AEB4BE"))

    def head(self):
        ropes = "".join(f'<path d="{d}" stroke="#1E1715" stroke-width="6.4"/><path d="{d}" stroke="#463730" stroke-width="1.8" stroke-dasharray="2.4 3"/>' for d in self.ROPES)
        return (f'<g transform="translate(48 28) scale({self.SIZE})">{ropes}'
                f'<ellipse cx="-17" cy="4" rx="2.8" ry="4.4" fill="{self.color}" stroke="none"/><ellipse cx="17" cy="4" rx="2.8" ry="4.4" fill="{self.color}" stroke="none"/>'
                f'<path d="{self.FACE}" fill="{self.color}" stroke="none"/><path d="{self.CAP}" fill="#18181C" stroke="none"/><path d="{self.FLAMES}" stroke="#F3F0EA" stroke-width="1.2"/></g>')

    def back(self):
        """From behind: hair down to the neck under the cap."""
        ropes = "".join(f'<path d="{d}" stroke="#1E1715" stroke-width="6.4"/><path d="{d}" stroke="#463730" stroke-width="1.8" stroke-dasharray="2.4 3"/>'
                        for d in [*self.ROPES, "M-7 10 L-7 28", "M0 10 L0 29", "M7 10 L7 28"])
        return f'<g transform="translate(48 28) scale({self.SIZE})"><path d="{self.FACE}" fill="#1E1715" stroke="none"/>{ropes}<path d="{self.CAP}" fill="#18181C" stroke="none"/><path d="{self.FLAMES}" stroke="#F3F0EA" stroke-width="1.2"/></g>'

    def on_face(self, x, y, side):
        # In profile the features move ahead.
        return (f'<g transform="translate({x + (1 if side else 0):g} {y - 2.4:g}) scale({self.SIZE * (.86 if side else 1):g} {self.SIZE})">{self.FEATURES}</g>'
                f'<g transform="translate({x + (1 if side else 0):g} {y - 2.4:g}) scale({self.SIZE * (.8 if side else 1):g} {self.SIZE})">{self.SHADES}</g>')


class DonMask(Don):
    """White racing suit and hood with a panelled mask: angled eye slits, seams, mouth vents."""
    limb, color = "#E9E5DA", "#F6F3EA"
    top, top_hi, top_lo = "#F6F3EA", "#FFFFFF", "#CFC9BA"

    def outfit(self, y):
        return (f'<path d="M48 {y} L48 61" stroke="{self.top_lo}" stroke-width="1.3"/><path d="M37 {y + 4} L44 {y + 1} M59 {y + 4} L52 {y + 1} M36.5 55 H43 M53 55 H59.5 M36.5 58 H43 M53 58 H59.5" stroke="{self.top_lo}" stroke-width="1.1"/>'
                f'<path d="M52.5 {y + 5.6} h5" stroke="#1B1B1F" stroke-width="1.5"/><path d="M52.5 {y + 7.6} h3.2" stroke="#C23A3A" stroke-width="1.2"/>')

    def head(self):
        return (f'<path d="M34 29 Q33 11 48 11 Q63 11 62 29 Q62 39 57 44 L39 44 Q34 39 34 29 Z" fill="{self.color}" stroke="#5A544A" stroke-width="1"/><path d="M39 41.6 Q48 45.4 57 41.6" stroke="#A39C8B" stroke-width="1.3"/>'
                f'<path d="M37.4 24 Q38.4 16 45 13.8" stroke="#FFFFFF" stroke-width="2.4"/><path d="M60 25 Q60 36 55.6 42 M40 42 Q45 44 51 42.6" stroke="#CFC9BA" stroke-width="1.3"/>'
                + dots([(37 + i * 1.7, 37 + j * 1.8) for i in range(3) for j in range(3)], .4, "#B5AE9D"))

    def on_face(self, x, y, side):
        def slit(cx, d):
            return (f'<path d="M{cx - 4.4:g} {y - 3.4 - d:g} Q{cx:g} {y - 6:g} {cx + 4.4:g} {y - 3.4 + d:g} Q{cx + 2:g} {y - .6:g} {cx:g} {y - 1:g} Q{cx - 2:g} {y - .6:g} {cx - 4.4:g} {y - 3.4 - d:g} Z" fill="#1F1613" stroke="#CFC9BA" stroke-width="1"/>'
                    f'<ellipse cx="{cx + .5:g}" cy="{y - 3:g}" rx="1.7" ry="1.1" fill="#F4EFE6" stroke="none"/><circle cx="{cx + .8:g}" cy="{y - 3:g}" r=".85" fill="#1F1613" stroke="none"/>')
        eyes = slit(x + 2, 0) if side else slit(x - 5.8, -.8) + slit(x + 5.8, .8)
        if side:
            return eyes + f'<path d="M{x - 5:g} {y + 2:g} Q{x:g} {y + 3.4:g} {x + 4:g} {y:g}" stroke="#CFC9BA" stroke-width="1.1"/><path d="M{x + 1:g} {y + 5:g} l-3.4 .8 M{x + 1:g} {y + 7.2:g} l-3.4 .8 M{x:g} {y + 9.4:g} l-3.4 .8" stroke="#4A443B" stroke-width="1.1"/>'
        return (eyes + f'<path d="M{x:g} {y - 13:g} L{x:g} {y - 6.5:g} M{x - 11:g} {y + 1:g} Q{x - 5:g} {y + 3:g} {x:g} {y:g} Q{x + 5:g} {y + 3:g} {x + 11:g} {y + 1:g}" stroke="#CFC9BA" stroke-width="1.1"/>'
                f'<path d="M{x - 4:g} {y + 5:g} l-3 .8 M{x - 4:g} {y + 7.2:g} l-3 .8 M{x - 4:g} {y + 9.4:g} l-3 .8 M{x + 4:g} {y + 5:g} l3 .8 M{x + 4:g} {y + 7.2:g} l3 .8 M{x + 4:g} {y + 9.4:g} l3 .8" stroke="#4A443B" stroke-width="1.1"/>')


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
        svg = svg.replace(PLACEHOLDER_HEAD, p.back() if hasattr(p, "back") and not CHEEK.search(svg) else p.head())
        svg = svg.replace('<g data-part="face">', f'<g data-part="face" transform="translate(0 -{p.lift})">')
        svg = svg.replace('id="cp-glow"', f'id="cp-glow-{uid}"').replace("url(#cp-glow)", f"url(#cp-glow-{uid})")
        svg = svg.replace('stop-color="#FFC857"', f'stop-color="{GLOW}"')
        # The peek hangs its eyes just over the card's edge, so taller heads sit lower to line up.
        svg = svg.replace('<g data-part="lift">', f'<g data-part="lift" transform="translate(0 {p.lift})">', 1)
        if hasattr(p, "on_face"):
            svg = on_face(svg, p)
        return svg.replace("<svg ", f'<svg data-character="{name}" ', 1)
    return make


EYE = re.compile(r'<ellipse cx="([\d.]+)" cy="([\d.]+)" rx="[\d.]+" ry="[\d.]+" fill="#2B2420" stroke="none"'
                 r'(?:/>|>\s*<animate attributeName="ry" values="([^"]*)" ([^/]*)/>\s*</ellipse>)')


CHEEK = re.compile(r'<circle cx="([\d.]+)" cy="([\d.]+)" r="[\d.]+" fill="#F2A58A"')


def on_face(svg: str, p) -> str:
    """Draws p.on_face between the cheeks, or just ahead of the only one in profile. A mascot that
    sets keeps_face = False (shades, masks) replaces the pose's own face."""
    keeps = getattr(p, "keeps_face", True)

    def add(m):
        cheeks = [(float(c.group(1)), float(c.group(2))) for c in CHEEK.finditer(m.group(0))]
        if not cheeks:
            return m.group(0)
        side = len(cheeks) == 1
        x, y = sum(c[0] for c in cheeks) / len(cheeks), cheeks[0][1] - 2.6
        if keeps:
            return m.group(0)[:-4] + p.on_face(x + (6.5 if side else 0), y) + "</g>"
        return m.group(1) + p.on_face(x + (1.5 if side else 0), y, side) + "</g>"
    return re.sub(r'(<g data-part="face"[^>]*>).*?</g>', add, svg, flags=re.S)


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


def paper(svg: str, uid: str, limb: str) -> str:
    """Papercraft: the figure becomes a paper cutout. A copy of the figure without its glows and
    arrows renders only the paper around it (hard shadow, white die-cut edge, one ink outline around
    the whole silhouette); the full figure draws on top. Limbs are ink unless the mascot wears something else."""
    head, inner = re.match(r"(<svg[^>]*>)(.*)</svg>", svg.strip(), re.S).groups()
    inner = FLOOR.sub("", inner).replace("currentColor", limb)
    inner = inner.replace('data-part="prop" ', 'data-part="prop" stroke="currentColor" ')   # props follow light/dark
    base = EXTRAS_OUT.sub("", inner)
    base = re.sub(r'id="([^"]+)"', r'id="\1-b"', base)
    base = re.sub(r"url\(#([^)]+)\)", r"url(#\1-b)", base)
    head = head.replace("<svg ", '<svg overflow="visible" ', 1).replace('stroke="currentColor"', f'stroke="{limb}"')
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


def papered(make, limb="#2B2420"):
    def wrapped(svg: str) -> str:
        _puid[0] += 1
        return paper(catchlights(make(svg)), f"p{_puid[0]}", limb)
    return wrapped


STRETCHES = [Path(ex["figure"]).name for ex in exercises]
EVERYONE = ["wave.svg", "peek.svg", "idle.svg"]
CAST = {
    "nonno": (Nonno(), STRETCHES + EVERYONE),
    "cactus": (Cactus(), ["drink.svg"] + EVERYONE),
    "don-biker": (DonBiker(), STRETCHES + ["drink.svg"] + EVERYONE),
    "don-mask": (DonMask(), STRETCHES + ["drink.svg"] + EVERYONE),
}

for name, (who, files) in CAST.items():
    make = papered(mascot(name, who), getattr(who, "limb", INK))
    (figs / name).mkdir(parents=True, exist_ok=True)
    for file in files:
        svg = make((base / file).read_text())
        (figs / name / file).write_text(svg.replace("#C4623F", "#3F7D4E"))   # motion arrows in the stretch green
