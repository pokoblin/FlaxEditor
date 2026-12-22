"""FlaxEditor app icon as an Icon Composer document: a pencil writing the current
line of text on mint green. The pencil tip and the line it writes share one colour.
macOS renders the glass, the squircle mask and the light/dark/tinted appearances itself.

Requires: pip install cairosvg pillow   (and `brew install cairo` on macOS)
Usage:    python3 make_icon.py [out.icon]   (default: ../FlaxEditor/AppIcon.icon)"""
import sys, os, json
import cairosvg

HERE = os.path.dirname(os.path.abspath(__file__))
out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "FlaxEditor", "AppIcon.icon")
S = 1024

# Shapes are drawn on the old 824 pt plate grid and scaled to the full-bleed canvas.
GRID = f'transform="scale({S/824}) translate(-100,-100)"'
INK = "#FFFFFF"        # the pencil tip and the line it is writing
OLD_INK = "#93E8C8"    # lines already written


def bar(y, width, fill):
    return f'<rect x="236" y="{y}" width="{width}" height="56" rx="28" fill="{fill}"/>'


# Pencil drawn upright with its tip at the origin, then turned onto the current line.
PENCIL = (
    '<defs><linearGradient id="wood"><stop offset="0" stop-color="#FFE9C8"/>'
    '<stop offset="1" stop-color="#E9BE86"/></linearGradient></defs>'
    '<g transform="translate(470,724) rotate(40)">'
    '<path d="M-74,-192L-14,-22Q0,4 14,-22L74,-192Z" fill="url(#wood)"/>'
    f'<path d="M-29,-64Q0,-52 29,-64L14,-22Q0,4 -14,-22Z" fill="{INK}"/>'
    '<path d="M-74,-900V-190Q-49.3,-156 -24.7,-190V-900Z" fill="#565D6C"/>'
    '<path d="M-25.2,-900V-190Q0,-150 24.7,-190V-900Z" fill="#3A404C"/>'
    '<path d="M24.2,-900V-190Q49.3,-156 74,-190V-900Z" fill="#20242C"/></g>')
LAYERS = {
    "pencil.png": f'<g {GRID}>{PENCIL}</g>',
    "current-line.png": f'<g {GRID}>{bar(704, 226, INK)}</g>',
    "lines.png": f'<g {GRID}>{bar(300, 330, OLD_INK)}{bar(436, 220, OLD_INK)}</g>',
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
        {"value": gradient("#3FDDA6", "#0E9A74")},
        {"appearance": "dark", "value": gradient("#1F9F78", "#075A44")},
    ],
    # Front to back.
    "groups": [
        {
            "layers": [{"glass": False, "image-name": "pencil.png", "name": "pencil"}],
            "shadow": {"kind": "neutral", "opacity": 0.5},
            "translucency": {"enabled": False, "value": 0.5},
        },
        {
            "layers": [
                {"glass": False, "image-name": "current-line.png", "name": "current-line"},
                {"glass": False, "image-name": "lines.png", "name": "lines"},
            ],
            "shadow": {"kind": "none", "opacity": 0.5},
            "translucency": {"enabled": False, "value": 0.5},
        },
    ],
    "supported-platforms": {"squares": "shared"},
}

os.makedirs(os.path.join(out, "Assets"), exist_ok=True)
for stale in set(os.listdir(os.path.join(out, "Assets"))) - set(LAYERS):
    os.remove(os.path.join(out, "Assets", stale))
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
    from PIL import Image, ImageCms, ImageFilter, ImageChops
    with tempfile.TemporaryDirectory() as tmp:
        raw = os.path.join(tmp, "raw.png")
        subprocess.run([ICTOOL, out, "--export-image", "--output-file", raw, "--platform", "macOS",
                        "--rendition", "Default", "--width", "512", "--height", "512", "--scale", "2"],
                       check=True, capture_output=True)
        art = Image.open(raw).convert("RGBA")
    # ictool may export Display P3; the preview is saved untagged, so convert it to sRGB.
    if icc := art.info.get("icc_profile"):
        alpha = art.getchannel("A")
        art = ImageCms.profileToProfile(art.convert("RGB"), ImageCms.ImageCmsProfile(io.BytesIO(icc)),
                                        ImageCms.createProfile("sRGB"))
        art.putalpha(alpha)
    art = art.resize((824, 824), Image.LANCZOS)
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
