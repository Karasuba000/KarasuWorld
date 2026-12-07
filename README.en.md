[简体中文](README.md) | **English**

<div align="center">

<img src="assets/icon.png" width="96" alt="KarasuWorld icon">

# KarasuWorld

**4-key falling rhythm game · Godot 4.7.2**

Custom `karazip` song packs · built-in chart editor · gacha collection · hidden boss

![Godot](https://img.shields.io/badge/Godot-4.7.2-478CBF?logo=godotengine&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Windows%20%7C%20Android-1FF0C0)
![Version](https://img.shields.io/badge/Version-0.9.0-FFB000)

<sub>A 4-key falling rhythm game built with Godot 4.7.2 — custom karazip packs, in-game chart editor, gacha collection, and a hidden boss.</sub>

**Sponsor:** [Afdian](https://afdian.com/a/kskblzdjd114)

</div>

![KarasuWorld · chapter map](docs/screenshots/01-map.png)

## Download and play

> **v0.9.0 beta**: players do not need to clone the source. Download the build directly from [Releases](https://github.com/Karasuba000/KarasuWorld/releases/tag/v0.9.0-beta).
>
> - Windows 64-bit: `KarasuWorld-v0.9.0-beta-win64.zip` — unzip and run `乌羽世界.exe`
> - Android 64-bit: `KarasuWorld-v0.9.0-beta-android.apk` — install directly
>
> This is a beta build and may still contain bugs. Source code and development notes are below.

## What is this

KarasuWorld is a solo-developed 4-key falling rhythm game project. Judgement, chart format, editor, song library, gacha, collectibles and the hidden stage all live in one Godot project, with no commercial rhythm-game framework underneath.

The project is currently in **v0.9.0 beta**: the core gameplay, three chapters of songs, chart editor, gacha and hidden boss are playable end to end; some systems are still being iterated. Known gaps are listed at the end.

## Highlights

- **Judgement v3**: separate Perfect / Good windows, early/late stats, hold-head judgement, yellow-note hold detection, no early miss swallowing; results show P/G/M, accuracy, max combo and timing bias.
- **karazip song packs**: one `.karazip` is a zip containing `manifest.json`, multiple difficulty charts, audio and cover art; drag it into the game to import.
- **Built-in chart editor**: 4-lane grid, tap / hold / yellow note / forbidden note / effects, BPM snapping, portrait preview, autosave, audio preview and test play.
- **Gacha and collection**: single / ten-pull, gold songs, purple collectibles, blue fragments, 50-pull pity, fragment exchange; the entire gacha performance is drawn with `_draw` and shader-like layers, with no sprite sequences.
- **Explorable chapter map**: equilateral-triangle tiling, drag to pan, wheel / two-finger zoom; chapters and single-song collections share one map.
- **Hidden content**: deep inside the collectible files there is a boss stage that never appears in the song list, with rules inverted from normal stages.
- **Visual system**: near-black background, 1px hard edges, mint accent; HUD, magic circles, corrupted blocks and CRT feel all come from the shared `UIKit` / drawing layer.
- **Regression-friendly self-checks**: headless smoke tests cover judgement, pack I/O, editor, gacha flow and key UI states.

## Screenshots

| Gameplay | Gacha |
|---|---|
| ![Gameplay](docs/screenshots/02-gameplay.png) | ![Gacha lobby](docs/screenshots/03-gacha.png) |

| Chart editor | Results and timing timeline |
|---|---|
| ![Chart editor](docs/screenshots/04-editor.png) | ![Results](docs/screenshots/05-result.png) |

## Quick start

### Requirements

- **Godot 4.7.2** (standard build; .NET is not required)
- Windows 10/11; Android export needs additional SDK / JDK setup
- If the repository contains the full song library, **Git LFS** is required after cloning

```bash
git lfs install
git lfs pull
```

### Run

Open `project.godot` in the repository root with Godot and press `F5`.

On Windows you can also double-click `启动.bat`. The launcher looks for a sibling `godot/` directory by default; if the engine is elsewhere, just open the project with the Godot editor.

The first launch shows the title screen; click through to the chapter map. Chapter 1 and the single-song collection are available immediately; later chapters require their song packs.

### Controls

| Action | Input |
|---|---|
| Hit notes | `D` `F` `J` `K` / arrow keys / tap lanes on touch screen |
| Pause | `ESC` / pause button at top-left |
| Settings | "Settings" at the bottom of the chapter map |
| Editor | "Chart editor" at the bottom of the chapter map |

## Project layout

```text
scenes/          title, chapter map, song select, gameplay, results, settings, editor, collectibles
scripts/         judgement, song packs, charts, UI, global state, gacha, boss
content/songs/   system song library (chapters 2 / 3 / singles)
songs/           chapter 1 built-in songs and pack source projects
assets/          icons, cover art, sound effects, boss music
tools/           karazip CLI, chart generation/rewrite, screenshots and self-check scripts
tests/           headless smoke tests
docs/            copy guidelines, gacha prototypes, screenshots
```

The song library has three layers:

- `res://songs/*.karazip`: chapter 1 built-in songs, read-only
- `res://content/songs/**`: system chapter library
- `user://songs/*.karazip`: player-imported / custom songs

## karazip format

```text
xxx.karazip (zip)
├── manifest.json     song metadata + judgement windows + difficulty table
├── charts/ez.json    4-lane chart {"t": seconds, "lane": 0..3}
├── charts/hd.json
├── charts/in.json
├── audio/song.ogg    wav / ogg / mp3
└── cover.png         optional cover art
```

See [`格式-karazip.md`](格式-karazip.md) for the full field list, validation rules and packaging commands.

```bash
python tools/karazip.py validate content/songs/chapter3/last_heppytime.karazip
python tools/karazip.py info content/songs/chapter3/last_heppytime.karazip
```

## Self-check

```bash
godot --headless --path . --script res://tests/smoke_run.gd
```

The current checks cover judgement windows, holds / yellow notes, pack building and re-reading, editor I/O, ten-pull and pity flow. Latest result:

```text
[SMOKE] ALL PASS
```

Batch validation of song packs:

```bash
python tools/karazip.py validate <pack path>
```

The full pre-release audit is in [`docs/GitHub发布检查.md`](docs/GitHub发布检查.md).

## Build and export

The repository does not include local export presets or signing material. Before the first export:

```powershell
Copy-Item export_presets.example.cfg export_presets.cfg
```

Then fill in local paths and the Android keystore under Project → Export in Godot. `export_presets.cfg`, `*.keystore` and `*.jks` are ignored by `.gitignore`; do not commit them.

- **Windows**: export `Windows Desktop` and make sure `*.karazip` files are included in the package.
- **Android**: use arm64-v8a, landscape, GL Compatibility; release signing is configured locally only.
- **Before release**: confirm that third-party audio under `content/` and `songs/` has redistribution permission.

## Privacy

- `scripts/telemetry.gd` defaults to `ENABLED = false` and `ENDPOINT = ""`; it makes no network requests and uploads neither scores nor player names.
- Saves live in `user://save.json` and contain settings, scores, collectibles and Kcoin; delete the file to reset.
- No account system is required to play.

## Sponsor

KarasuWorld is maintained by one person. If you like the project and want to support future updates, you can find us on Afdian:

- Afdian page: <https://afdian.com/a/kskblzdjd114>
- In game: Settings → Mystery Button → Support on Afdian, then scan the QR code.

Sponsorship is entirely optional and does not affect content, update frequency, or download access.

## Known gaps / Roadmap

- The game does not auto-pause when sent to the background (press `ESC` manually)
- Hold notes currently only reserve `type` in the format; gameplay treats them as taps
- The editor now has undo / box select / copy-paste / waveform; batch move and multi-select dragging are still pending
- Kcoin currently has sources but no sink
- One save file at `user://save.json`; multiple slots are not supported yet
- Android and desktop builds are still maintained in parallel

## Credits

- **Planning / code / charts / UI**: Karasuba
- **Selected songs**: 暮夜小黑cat
- **Initial built-in songs**: from a local asset library; copyright remains with the original authors, used here for demo purposes only
- **CC0 sound effects**: see [`assets/audio/gacha/CREDITS.md`](assets/audio/gacha/CREDITS.md) for the list and sources
- **Engine**: Godot Engine 4.7.2

## License

Code, original charts and original art are **All Rights Reserved** by default. No copying, modification, redistribution or commercial use without written permission.

Third-party music, sound effects and cover art remain under their original licenses and are not covered by this project's license; if you are a rights holder and want something removed, please open an Issue.

See [`LICENSE`](LICENSE) and [`ASSETS.md`](ASSETS.md) for details.

---

If this project looks interesting, a **Star** is appreciated.  
For playtesting or feedback, open an Issue.
