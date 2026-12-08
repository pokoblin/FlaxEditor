# App icon

`AppIcon-1024.png` is the master image of the FlaxEditor icon (Liquid Glass, dark appearance: a graphite squircle with clear glass braces around a mint glass caret). It is drawn by `make_icon.py` with helpers from `icon_lib.py`.

## Regenerate

```bash
pip install cairosvg pillow
cd design
python3 make_icon.py out
```

`out/` then contains `AppIcon-1024.png` and `AppIcon.appiconset/` (16–512 pt at @1x and @2x, plus `Contents.json`). Copy the PNGs and `Contents.json` into `FlaxEditor/Assets.xcassets/AppIcon.appiconset/`, and `out/AppIcon-1024.png` over `design/AppIcon-1024.png` (used by the README).

cairosvg needs the Cairo library (`brew install cairo` on macOS).
