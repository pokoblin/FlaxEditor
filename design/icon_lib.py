"""FlaxEditor app icon drawing helpers (Liquid Glass, dark appearance).
Shapes are rendered with cairosvg; blur, refraction and highlights with PIL."""
import io
import cairosvg
from PIL import Image, ImageFilter, ImageChops

S = 1024

# Apple macOS grid: 824x824 plate centred, continuous-corner approx
PX, PY, PW, R = 100, 100, 824, 185


def squircle_path(x, y, w, h, r):
    # superellipse-ish continuous corner using cubic beziers (smoother than arc)
    k = 0.62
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


def mask(body):
    """Alpha mask of an SVG body drawn in white."""
    return render(body).split()[3]


def offset(m, dx, dy):
    out = Image.new("L", m.size, 0)
    out.paste(m, (dx, dy))
    return out


def scaled(m, k):
    return m.point(lambda v: int(v * k))


def layer(color, alpha):
    lay = Image.new("RGBA", (S, S), color + (0,))
    lay.putalpha(alpha)
    return lay


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def plate(c1, c2, glow):
    """Square canvas filled with a vertical gradient plus a soft light from the top."""
    grad = render(f'<rect width="{S}" height="{S}" fill="url(#bg)"/>'
                  f'<ellipse cx="420" cy="180" rx="420" ry="260" fill="{glow}" opacity=".75"/>',
                  f'<linearGradient id="bg" gradientUnits="userSpaceOnUse" x1="0" y1="{PY}" x2="0" y2="{PY+PW}">'
                  f'<stop offset="0" stop-color="{c1}"/><stop offset="1" stop-color="{c2}"/></linearGradient>')
    return grad.filter(ImageFilter.GaussianBlur(110))


def glass(base, m, tint=(255, 255, 255), tint_a=0.35, blur=14, mag=1.08, bright=10,
          shade=(0, 0, 0), drop=0.22):
    """Liquid-glass layer shaped by mask m over base: drop shadow, magnified and
    frosted backdrop, tint, top light and specular rim."""
    bb = m.getbbox()
    cx, cy = (bb[0] + bb[2]) / 2, (bb[1] + bb[3]) / 2
    out = base.copy()
    if drop:
        out = Image.alpha_composite(out, layer(shade, scaled(offset(m, 0, 18).filter(ImageFilter.GaussianBlur(22)), drop)))
    big = out.resize((int(S * mag), int(S * mag)), Image.LANCZOS)
    ox, oy = int(cx * mag - cx), int(cy * mag - cy)
    under = big.crop((ox, oy, ox + S, oy + S)).filter(ImageFilter.GaussianBlur(blur))
    under = Image.blend(under, Image.new("RGBA", (S, S), tint + (255,)), tint_a).point(lambda v: min(255, v + bright))
    under.putalpha(m)
    out = Image.alpha_composite(out, under)
    top = render(f'<rect width="{S}" height="{S}" fill="url(#g)"/>',
                 f'<linearGradient id="g" gradientUnits="userSpaceOnUse" x1="0" y1="{bb[1]}" x2="0" y2="{bb[3]}">'
                 '<stop offset="0" stop-color="#fff" stop-opacity=".30"/>'
                 '<stop offset=".6" stop-color="#fff" stop-opacity="0"/></linearGradient>')
    top.putalpha(ImageChops.multiply(top.split()[3], m))
    out = Image.alpha_composite(out, top)
    e_tl = ImageChops.subtract(m, offset(m, 3, 5)).filter(ImageFilter.GaussianBlur(1.2))
    e_all = ImageChops.subtract(m, m.filter(ImageFilter.MinFilter(5))).filter(ImageFilter.GaussianBlur(0.7))
    e_br = ImageChops.subtract(m, offset(m, -2, -4)).filter(ImageFilter.GaussianBlur(1.5))
    rim = ImageChops.lighter(ImageChops.lighter(e_tl, scaled(e_all, .55)), scaled(e_br, .45))
    return Image.alpha_composite(out, layer((255, 255, 255), ImageChops.multiply(rim, m)))


def finish(img):
    """Clip to the squircle, add the plate's drop shadow and edge highlight."""
    pm = mask(f'<path d="{PLATE}" fill="#fff"/>')
    img = img.copy()
    img.putalpha(ImageChops.darker(img.split()[3], pm))
    out = layer((0, 0, 0), scaled(offset(pm, 0, 12).filter(ImageFilter.GaussianBlur(18)), .3))
    out = Image.alpha_composite(out, img)
    edge = render(f'<path d="{PLATE}" fill="none" stroke="url(#e)" stroke-width="3"/>',
                  '<linearGradient id="e" x1="0" y1="0" x2="0" y2="1">'
                  '<stop offset="0" stop-color="#fff" stop-opacity=".9"/>'
                  '<stop offset="1" stop-color="#fff" stop-opacity=".15"/></linearGradient>')
    return Image.alpha_composite(out, edge)


def braces(width):
    """{ } as round-capped strokes; the right brace mirrors the left."""
    d = ("M404,292 C356,292 340,318 340,372 V440 C340,462 326,473 312,481 "
         "A36,36 0 0 0 312,543 C326,551 340,562 340,584 V652 C340,706 356,732 404,732")
    st = f'fill="none" stroke="#fff" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"'
    return f'<path d="{d}" {st}/><g transform="translate({S},0) scale(-1,1)"><path d="{d}" {st}/></g>'


def caret(width, top, bot):
    return f'<rect x="{S/2 - width/2}" y="{top}" width="{width}" height="{bot-top}" rx="{width/2}" fill="#fff"/>'
