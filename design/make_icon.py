"""FlaxEditor app icon (Liquid Glass, dark appearance). Requires: pip install cairosvg pillow
Usage: python3 make_icon.py <out_dir>   -> writes AppIcon-1024.png and the AppIcon.appiconset sizes."""
import sys, os, json
from icon_lib import plate, glass, finish, mask, braces, caret, hexc
from PIL import Image

out = sys.argv[1] if len(sys.argv) > 1 else "."
img = plate("#3A3D46", "#121318", "#5A5F6E")                      # graphite plate, soft top light
img = glass(img, mask(braces(66)), tint_a=0.22, bright=14, drop=0.5)  # clear glass { }
img = glass(img, mask(caret(56, 392, 632)), tint=hexc("#3DF5B0"),    # mint glass caret
            tint_a=0.7, bright=0, shade=(0, 40, 25), drop=0.5)
im = finish(img)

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
