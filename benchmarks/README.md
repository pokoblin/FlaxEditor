# Benchmarks

Compares FlaxEditor with [CotEditor](https://coteditor.com) on launch time, opening large files and memory use.

```sh
# Both apps installed in /Applications
benchmarks/run.sh

# Other copies, more runs, or only some cases
RUNS=9 benchmarks/run.sh path/to/FlaxEditor.app path/to/CotEditor.app
CASES="small.swift text-10mb.txt" benchmarks/run.sh
```

A full run takes about 40 minutes, most of it CotEditor opening the 50 MB code file. Results are printed and saved to `benchmarks/results-<date>.txt`.

`benchmarks/chart.py` draws the charts in the main README from the newest results file into `docs/benchmarks/` (light and dark versions).

## What it measures

Each case launches a fresh process with one file (or none) and reports the median of the runs:

| Column | Meaning |
| --- | --- |
| `window_ms` | From the launch request until the document window is on screen |
| `idle_ms` | Until the app's CPU use settles: no more than 1% of a core for one second. Covers loading, layout and syntax highlighting done after the window appears |
| `cpu_ms` | CPU time the process used up to that point |
| `footprint_mb` | Physical memory footprint at that point, the "Memory" column in Activity Monitor |

Test files, made by `make_fixtures.py` (the same commit always makes the same files):

| File | Contents |
| --- | --- |
| `small.swift` | 4 KB of Swift |
| `code-1mb.swift`, `code-10mb.swift`, `code-50mb.swift` | FlaxEditor's own Swift sources, repeated to the size |
| `text-1mb.txt`, `text-10mb.txt`, `text-50mb.txt` | Generated English-like prose |

Each case gets one warm-up run first, so file and library caches are warm: these are warm launches, not cold boots. The 50 MB cases get no warm-up and at most 3 runs.

## Keeping your own setup untouched

The apps are never run from where they are installed. `run.sh` copies each one, gives the copy its own bundle identifier (`*.benchmark`) and signs it ad hoc. The copy keeps the app's own entitlements, including CotEditor's App Sandbox and hardened runtime options, except the ones tied to the developer's team (iCloud, application identifier). Because of the new identifier the copies start with default settings, their own sandbox container and no saved windows, and they cannot touch the settings or open documents of the installed apps.

Copies are launched with `-ApplePersistenceIgnoreState YES` and without activation, and quit after each run. At the end `run.sh` unregisters and deletes them, along with the preferences and saved state they created. macOS does not let a script delete a sandbox container, so `~/Library/Containers/com.coteditor.CotEditor.benchmark` (a few KB) is left behind; delete it in Finder if you like.

## Things to keep in mind

- FlaxEditor calls `NSApp.activate` when it finishes launching, so it comes to the front; CotEditor stays in the background.
- For files over 3 million characters FlaxEditor parses only the text around the visible area and parses more as you scroll, and over 5 million characters it switches from tree-sitter to regex highlighting. CotEditor highlights the whole file. This accounts for most of the difference on the 10 MB and 50 MB code files.
- Other apps running at the same time add noise. Close what you can, keep the Mac on power, and compare medians.
