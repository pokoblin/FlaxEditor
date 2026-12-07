"""FlaxEditor app icon (A2 Graphite). Requires: pip install cairosvg pillow
Usage: python3 make_icon.py <out_dir>   -> writes AppIcon-1024.png and the AppIcon.appiconset sizes."""
import sys, os, json
from icon_lib import *
from PIL import Image
out = sys.argv[1] if len(sys.argv) > 1 else "."
pb, pd = plate("#3A3F4B", "#15171C")
g = (rr(250, 330, 470, 56, 28, "#E8ECF2", 'opacity=".28"') + rr(250, 440, 360, 56, 28, "#E8ECF2", 'opacity=".28"') +
     rr(250, 550, 230, 56, 28, "#E8ECF2") + bar(540, 500, 656, 36, "#3DF5B0"))
glow = '<g opacity=".55"><rect x="500" y="470" width="80" height="216" rx="40" fill="url(#gl)"/></g>'
gd = '<radialGradient id="gl"><stop offset="0" stop-color="#3DF5B0" stop-opacity=".7"/><stop offset="1" stop-color="#3DF5B0" stop-opacity="0"/></radialGradient>'
im = compose(pb, pd, glow + g, gd)
os.makedirs(os.path.join(out, "AppIcon.appiconset"), exist_ok=True)
im.save(os.path.join(out, "AppIcon-1024.png"))
images = []
for pt in (16, 32, 128, 256, 512):
    for sc in (1, 2):
        fn = f"icon_{pt}x{pt}{'@2x' if sc == 2 else ''}.png"
        im.resize((pt * sc, pt * sc), Image.LANCZOS).save(os.path.join(out, "AppIcon.appiconset", fn))
        images.append({"filename": fn, "idiom": "mac", "scale": f"{sc}x", "size": f"{pt}x{pt}"})
json.dump({"images": images, "info": {"author": "xcode", "version": 1}},
          open(os.path.join(out, "AppIcon.appiconset", "Contents.json"), "w"), indent=2)
