# App icon

The app icon is an Icon Composer document, `FlaxEditor/AppIcon.icon` (a pencil writing the current line of text on mint green; the pencil tip and that line are the same white). macOS renders the squircle mask and the light, dark and tinted appearances from it, so the icon is never placed inside the system's grey fallback frame.

`make_icon.py` writes that document (`icon.json` and the layer images in `Assets/`) and, when Icon Composer is installed, `AppIcon-1024.png`, the preview used by the READMEs.

## Regenerate

```bash
pip install cairosvg pillow
cd design
python3 make_icon.py
```

cairosvg needs the Cairo library (`brew install cairo` on macOS). The `.icon` document can also be opened and tweaked in Icon Composer.
