"""FlaxEditor app icon as an Icon Composer document (Liquid Glass): a graphite
gradient fill, clear glass braces and a mint glass caret. macOS renders the glass,
the squircle mask and the light/dark/tinted appearances itself.

Requires: pip install cairosvg   (and `brew install cairo` on macOS)
Usage:    python3 make_icon.py [out.icon]   (default: ../FlaxEditor/AppIcon.icon)"""
import sys, os, json
import cairosvg

HERE = os.path.dirname(os.path.abspath(__file__))
out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "FlaxEditor", "AppIcon.icon")
S = 1024

# Shapes are drawn on the old 824 pt plate grid and scaled to the full-bleed canvas.
GRID = f'transform="scale({S/824}) translate(-100,-100)"'
BRACE = ("M404,292 C356,292 340,318 340,372 V440 C340,462 326,473 312,481 "
         "A36,36 0 0 0 312,543 C326,551 340,562 340,584 V652 C340,706 356,732 404,732")
STROKE = 'fill="none" stroke="#fff" stroke-width="66" stroke-linecap="round" stroke-linejoin="round"'
LAYERS = {
    "braces.png": f'<g {GRID}><path d="{BRACE}" {STROKE}/>'
                  f'<g transform="translate(1024,0) scale(-1,1)"><path d="{BRACE}" {STROKE}/></g></g>',
    "caret.png": f'<g {GRID}><rect x="484" y="392" width="56" height="240" rx="28" fill="#fff"/></g>',
}


def rgb(h, a=1.0):
    h = h.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return f"srgb:{r:.5f},{g:.5f},{b:.5f},{a:.5f}"


def gradient(top, bottom):
    return {"linear-gradient": [rgb(top), rgb(bottom)],
            "orientation": {"start": {"x": 0.5, "y": 0}, "stop": {"x": 0.5, "y": 1}}}


doc = {
    "fill-specializations": [
        {"value": gradient("#3A3D46", "#121318")},
        {"appearance": "dark", "value": gradient("#2A2C33", "#0B0C0F")},
    ],
    "groups": [
        {
            "layers": [{
                "glass": True, "image-name": "braces.png", "name": "braces",
                "fill-specializations": [
                    {"value": {"solid": rgb("#C3C8D2")}},
                    {"appearance": "tinted", "value": {"solid": "extended-gray:1.00000,1.00000"}},
                ],
                "opacity-specializations": [{"value": 0.6}],
            }],
            "shadow": {"kind": "neutral", "opacity": 0.5},
            "translucency": {"enabled": True, "value": 0.6},
        },
        {
            "layers": [{
                "glass": True, "image-name": "caret.png", "name": "caret",
                "fill-specializations": [
                    {"value": {"solid": rgb("#2CCB90")}},
                    {"appearance": "tinted", "value": {"solid": "extended-gray:1.00000,1.00000"}},
                ],
            }],
            "shadow": {"kind": "layer-color", "opacity": 0.5},
            "translucency": {"enabled": True, "value": 0.2},
        },
    ],
    "supported-platforms": {"squares": "shared"},
}

os.makedirs(os.path.join(out, "Assets"), exist_ok=True)
for name, body in LAYERS.items():
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{S}" height="{S}" viewBox="0 0 {S} {S}">{body}</svg>'
    cairosvg.svg2png(bytestring=svg.encode(), write_to=os.path.join(out, "Assets", name), output_width=S, output_height=S)
with open(os.path.join(out, "icon.json"), "w") as f:
    json.dump(doc, f, indent=2)
    f.write("\n")
print("wrote", os.path.normpath(out))

# Preview for the READMEs: Icon Composer's own rendering, placed on the macOS icon grid
# (824 pt squircle centred on 1024, with a soft drop shadow). Needs Icon Composer.app.
ICTOOL = "/Applications/Icon Composer.app/Contents/Executables/ictool"
if os.path.exists(ICTOOL):
    import subprocess, tempfile, io
    from PIL import Image, ImageFilter, ImageChops
    with tempfile.TemporaryDirectory() as tmp:
        raw = os.path.join(tmp, "raw.png")
        subprocess.run([ICTOOL, out, "--export-image", "--output-file", raw, "--platform", "macOS",
                        "--rendition", "Default", "--width", "512", "--height", "512", "--scale", "2"],
                       check=True, capture_output=True)
        art = Image.open(raw).convert("RGBA").resize((824, 824), Image.LANCZOS)
    k, r2 = 0.62, 185 * 1.28
    x = y = 100; w = 824
    plate = (f"M{x+r2},{y} H{x+w-r2} C{x+w-r2*(1-k)},{y} {x+w},{y+r2*(1-k)} {x+w},{y+r2} "
             f"V{y+w-r2} C{x+w},{y+w-r2*(1-k)} {x+w-r2*(1-k)},{y+w} {x+w-r2},{y+w} "
             f"H{x+r2} C{x+r2*(1-k)},{y+w} {x},{y+w-r2*(1-k)} {x},{y+w-r2} "
             f"V{y+r2} C{x},{y+r2*(1-k)} {x+r2*(1-k)},{y} {x+r2},{y} Z")
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{S}" height="{S}"><path d="{plate}" fill="#fff"/></svg>'
    m = Image.open(io.BytesIO(cairosvg.svg2png(bytestring=svg.encode()))).split()[3]
    canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0)); canvas.paste(art, (100, 100))
    canvas.putalpha(ImageChops.multiply(canvas.split()[3], m))
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0)); sm = Image.new("L", (S, S), 0); sm.paste(m, (0, 12))
    sh.putalpha(sm.filter(ImageFilter.GaussianBlur(18)).point(lambda v: int(v * .3)))
    Image.alpha_composite(sh, canvas).save(os.path.join(HERE, "AppIcon-1024.png"))
    print("wrote", os.path.join(HERE, "AppIcon-1024.png"))
