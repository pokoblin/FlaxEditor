#!/usr/bin/env python3
"""Draws the README charts from a results file written by run.sh.

Usage: benchmarks/chart.py [results-<date>.txt] [output folder]
Defaults: the newest results file, and docs/benchmarks. Writes performance-light.svg and
performance-dark.svg: settled time and memory against file size, Swift code and plain text side
by side, FlaxEditor and CotEditor as two lines, both axes logarithmic.
"""
import json
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
SIZES = [("1mb", 1), ("10mb", 10), ("50mb", 50)]
KINDS = [("code", "swift", "Swift code"), ("text", "txt", "Plain text")]
METRICS = [
    ("idle_ms", "Settled time (s)", lambda v: v / 1000, [0.3, 1, 3, 10, 30, 100, 300], (0.3, 300)),
    ("footprint_mb", "Memory (MB)", lambda v: v, [30, 100, 300, 1000, 3000], (30, 5000)),
]
APPS = ["FlaxEditor", "CotEditor"]
THEMES = {
    "light": dict(series=["#257de0", "#f47230"], text="#191919", muted="#666666", grid="#e3e3e3", axis="#bdbdbd", ring="#ffffff"),
    "dark": dict(series=["#338ced", "#e76624"], text="#efefef", muted="#9c9c9c", grid="#30363d", axis="#545d68", ring="#0d1117"),
}

W, H = 880, 640
LEFT, RIGHT, TOP, GAP_X, GAP_Y = 64, 24, 76, 72, 78
PANEL_W = (W - LEFT - RIGHT - GAP_X) / 2
PANEL_H = (H - TOP - 52 - GAP_Y) / 2
FONT = "-apple-system, BlinkMacSystemFont, 'Segoe UI', Helvetica, Arial, sans-serif"


def load(path: Path) -> dict:
    data = {}
    for line in path.read_text().splitlines():
        if line.startswith("SUMMARY "):
            s = json.loads(line[8:])
            data[(s["label"], s["file"])] = s
    return data


def fmt(v: float) -> str:
    if v >= 100:
        return f"{v:,.0f}"
    if v >= 10:
        return f"{v:.1f}".rstrip("0").rstrip(".")
    return f"{v:.2f}".rstrip("0").rstrip(".")


def svg(data: dict, theme: dict) -> str:
    out = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" '
        f'font-family="{FONT}" font-size="12" role="img" '
        f'aria-label="FlaxEditor and CotEditor: settled time and memory when opening 1, 10 and 50 MB files">'
    ]
    t = theme
    # Legend: a short line and marker per app, names in text color.
    lx = LEFT
    for i, app in enumerate(APPS):
        c = t["series"][i]
        out.append(f'<line x1="{lx}" y1="24" x2="{lx + 22}" y2="24" stroke="{c}" stroke-width="2" stroke-linecap="round"/>')
        out.append(f'<circle cx="{lx + 11}" cy="24" r="4.5" fill="{c}" stroke="{t["ring"]}" stroke-width="2"/>')
        out.append(f'<text x="{lx + 30}" y="28" fill="{t["text"]}" font-size="13">{app}</text>')
        lx += 130
    out.append(f'<text x="{W - RIGHT}" y="28" fill="{t["muted"]}" text-anchor="end">Median of runs · lower is better · log scale</text>')

    for row, (key, title, conv, ticks, (lo, hi)) in enumerate(METRICS):
        for col, (prefix, ext, kind_name) in enumerate(KINDS):
            x0 = LEFT + col * (PANEL_W + GAP_X)
            y0 = TOP + row * (PANEL_H + GAP_Y)
            ly = lambda v: y0 + PANEL_H - (math.log10(v) - math.log10(lo)) / (math.log10(hi) - math.log10(lo)) * PANEL_H
            pad = 28
            lxs = lambda mb: x0 + pad + math.log10(mb) / math.log10(50) * (PANEL_W - 2 * pad - 56)
            out.append(f'<text x="{x0}" y="{y0 - 14}" fill="{t["text"]}" font-size="14" font-weight="600">{title} · {kind_name}</text>')
            for tv in ticks:
                if lo <= tv <= hi:
                    y = ly(tv)
                    out.append(f'<line x1="{x0}" y1="{y:.1f}" x2="{x0 + PANEL_W}" y2="{y:.1f}" stroke="{t["grid"]}" stroke-width="1"/>')
                    out.append(f'<text x="{x0 - 8}" y="{y + 4:.1f}" fill="{t["muted"]}" text-anchor="end">{fmt(tv)}</text>')
            out.append(f'<line x1="{x0}" y1="{y0 + PANEL_H}" x2="{x0 + PANEL_W}" y2="{y0 + PANEL_H}" stroke="{t["axis"]}" stroke-width="1"/>')
            for name, mb in SIZES:
                out.append(f'<text x="{lxs(mb):.1f}" y="{y0 + PANEL_H + 18}" fill="{t["muted"]}" text-anchor="middle">{mb} MB</text>')
            ends = []
            for i, app in enumerate(APPS):
                c = t["series"][i]
                pts = [(lxs(mb), ly(conv(data[(app, f"{prefix}-{name}.{ext}")][key]))) for name, mb in SIZES]
                vals = [conv(data[(app, f"{prefix}-{name}.{ext}")][key]) for name, _ in SIZES]
                d = " ".join(f"{'M' if j == 0 else 'L'}{x:.1f},{y:.1f}" for j, (x, y) in enumerate(pts))
                out.append(f'<path d="{d}" fill="none" stroke="{c}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>')
                for (x, y), v, (_, mb) in zip(pts, vals, SIZES):
                    out.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="4.5" fill="{c}" stroke="{t["ring"]}" stroke-width="2">'
                               f'<title>{app}, {mb} MB: {fmt(v)}</title></circle>')
                ends.append([pts[-1][1], vals[-1], app])
            # Direct labels at the 50 MB end, pushed apart if they would overlap.
            ends.sort()
            if ends[1][0] - ends[0][0] < 30:
                mid = (ends[0][0] + ends[1][0]) / 2
                ends[0][0], ends[1][0] = mid - 15, mid + 15
            ex = lxs(50) + 10
            for y, v, app in ends:
                out.append(f'<text x="{ex:.1f}" y="{y - 1:.1f}" fill="{t["text"]}" font-weight="600">{fmt(v)}</text>')
                out.append(f'<text x="{ex:.1f}" y="{y + 12:.1f}" fill="{t["muted"]}" font-size="11">{app}</text>')
    out.append(f'<text x="{W / 2}" y="{H - 10}" fill="{t["muted"]}" text-anchor="middle">File size</text>')
    out.append("</svg>")
    return "\n".join(out) + "\n"


def main() -> None:
    results = Path(sys.argv[1]) if len(sys.argv) > 1 else sorted(HERE.glob("results-*.txt"))[-1]
    folder = Path(sys.argv[2]) if len(sys.argv) > 2 else HERE.parent / "docs" / "benchmarks"
    folder.mkdir(parents=True, exist_ok=True)
    data = load(results)
    for name, theme in THEMES.items():
        (folder / f"performance-{name}.svg").write_text(svg(data, theme))
        print(folder / f"performance-{name}.svg")


if __name__ == "__main__":
    main()
