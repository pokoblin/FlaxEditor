"""FlaxEditor app icon drawing helpers (A2 Graphite).
Shapes are rendered with cairosvg, soft shadows with PIL."""
import io, sys, os
import cairosvg
from PIL import Image, ImageFilter, ImageDraw, ImageFont

S = 1024

# Apple macOS grid: 824x824 plate centred, continuous-corner approx
PX, PY, PW, R = 100, 100, 824, 185


def squircle_path(x, y, w, h, r):
    # superellipse-ish continuous corner using cubic beziers (smoother than arc)
    k = 0.62  # handle factor > 0.5523 for "continuous" feel
    r2 = r * 1.28
    return (f"M{x+r2},{y} H{x+w-r2} "
            f"C{x+w-r2*(1-k)},{y} {x+w},{y+r2*(1-k)} {x+w},{y+r2} "
            f"V{y+h-r2} C{x+w},{y+h-r2*(1-k)} {x+w-r2*(1-k)},{y+h} {x+w-r2},{y+h} "
            f"H{x+r2} C{x+r2*(1-k)},{y+h} {x},{y+h-r2*(1-k)} {x},{y+h-r2} "
            f"V{y+r2} C{x},{y+r2*(1-k)} {x+r2*(1-k)},{y} {x+r2},{y} Z")

PLATE = squircle_path(PX, PY, PW, PW, R)


def svg(body, defs=""):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{S}" height="{S}" viewBox="0 0 {S} {S}">'
            f'<defs>{defs}</defs>{body}</svg>')


def render(body, defs=""):
    png = cairosvg.svg2png(bytestring=svg(body, defs).encode(), output_width=S, output_height=S)
    return Image.open(io.BytesIO(png)).convert("RGBA")


def shadow(layer, dy, blur, alpha, color=(0, 0, 0)):
    a = layer.split()[3].point(lambda v: int(v * alpha))
    sh = Image.new("RGBA", layer.size, color + (0,))
    sh.putalpha(a)
    sh = sh.filter(ImageFilter.GaussianBlur(blur))
    out = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    out.paste(sh, (0, dy), sh)
    return out


def compose(plate_body, plate_defs, glyph_body, glyph_defs="", glyph_shadow=(14, 18, 0.35)):
    plate = render(plate_body, plate_defs)
    glyph = render(glyph_body, glyph_defs)
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    # plate drop shadow (Apple: ~ y 12, blur 20, 30%)
    img = Image.alpha_composite(img, shadow(plate, 12, 18, 0.32))
    img = Image.alpha_composite(img, plate)
    if glyph_shadow:
        dy, bl, al = glyph_shadow
        img = Image.alpha_composite(img, shadow(glyph, dy, bl, al))
    img = Image.alpha_composite(img, glyph)
    # top sheen + inner edge highlight
    sheen = render(f'<path d="{PLATE}" fill="url(#sheen)"/>'
                   f'<path d="{PLATE}" fill="none" stroke="url(#edge)" stroke-width="3"/>',
                   '<linearGradient id="sheen" x1="0" y1="0" x2="0" y2="1">'
                   '<stop offset="0" stop-color="#fff" stop-opacity=".16"/>'
                   '<stop offset=".45" stop-color="#fff" stop-opacity="0"/></linearGradient>'
                   '<linearGradient id="edge" x1="0" y1="0" x2="0" y2="1">'
                   '<stop offset="0" stop-color="#fff" stop-opacity=".35"/>'
                   '<stop offset=".5" stop-color="#fff" stop-opacity="0"/>'
                   '<stop offset="1" stop-color="#000" stop-opacity=".18"/></linearGradient>')
    return Image.alpha_composite(img, sheen)


def plate(c1, c2, angle_y2=1):
    return (f'<path d="{PLATE}" fill="url(#bg)"/>',
            f'<linearGradient id="bg" x1="0" y1="0" x2="0" y2="{angle_y2}">'
            f'<stop offset="0" stop-color="{c1}"/><stop offset="1" stop-color="{c2}"/></linearGradient>')


def rr(x, y, w, h, r, fill, extra=""):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}" {extra}/>'



def caret(cx, top, bot, w, fill, serif=None):
    serif = serif or w * 3.2
    return (rr(cx - w/2, top, w, bot - top, w/2, fill) +
            rr(cx - serif/2, top - w*0.15, serif, w*1.05, w*0.52, fill) +
            rr(cx - serif/2, bot - w*0.9, serif, w*1.05, w*0.52, fill))
def bar(cx, top, bot, w, fill):
    return rr(cx - w/2, top, w, bot-top, w/2, fill)
