<div align="center">

<img src="assets/icon.png" width="96" alt="KarasuWorld icon">

# KarasuWorld

**A 4-key falling rhythm game · Godot 4.7.2 · solo-developed**

Custom `karazip` packs · built-in chart editor · gacha collection · hidden boss

![Godot](https://img.shields.io/badge/Godot-4.7.2-478CBF?logo=godotengine&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Windows%20%7C%20Android-1FF0C0)
![Version](https://img.shields.io/badge/Version-0.9.2--dev-FFB000)

**Sponsor:** [Afdian](https://afdian.com/a/kskblzdjd114)

</div>

![KarasuWorld · chapter map](docs/screenshots/01-map.png)

## Download

The public build is still **v0.9.1 beta**; the 0.9.2 boss mechanics are in development on the source branch and will replace the links below once packaged. Players do not need to clone the source — download from [Releases](https://github.com/Karasuba000/KarasuWorld/releases/tag/v0.9.1-beta).

| Platform | File | Size | Install |
|---|---|---|---|
| Windows 64-bit | `KarasuWorld-v0.9.1-beta-win64.zip` | ~118MB | Unzip and run `乌羽世界.exe` |
| Android 64-bit | `KarasuWorld-v0.9.1-beta-android.apk` | ~106MB | Install directly; arm64-v8a required |

On Windows, saves live in the system user directory; replacing `exe` / `pck` keeps them. Since 0.9.1, Settings can export a `.karasave` for a manual backup. On Android, saves live in the app-private directory; updating keeps them, uninstalling clears them.

## What this is

KarasuWorld is a 4-key falling rhythm game with its own judgement, chart format, editor, song library, gacha, collectibles and hidden stage. It runs on stock Godot 4.7.2 and does not depend on a commercial rhythm-game framework or an external account service.

The goal is not a framework demo. It is a complete production loop in one repository: write charts, preview, playtest, package and release.

## Screens

| Gameplay | Gacha |
|---|---|
| ![Gameplay](docs/screenshots/02-gameplay.png) | ![Gacha](docs/screenshots/03-gacha.png) |

![Results and judgement timeline](docs/screenshots/05-result.png)

## Gameplay

- **4 lanes**: `D` `F` `J` `K`, arrow keys or touch. Holds, yellow notes, forbidden notes and chord emphasis.
- **Judgement v3**: Perfect / Good windows, early/late stats, hold head timing, yellow-note hold checks, and misses that do not eat upcoming notes.
- **Results**: P/G/M counts, accuracy, max combo, timing timeline and offset distribution.
- **Practice**: 0.5x / 0.75x / 1.0x without score submission.
- **Calibration**: a continuous metronome; listen to 4 beats, then tap 10 times for the median timing offset; a separate slider for visual offset; per-device profiles.
- **Gacha & collection**: single/ten pull, gold singles, purple collectibles, blue fragments, 50-pull pity and fragment exchange.
- **Chapter map**: triangular tessellation with pan, wheel and pinch zoom; chapters and singles share one map.
- **Hidden boss**: no longer hidden behind repeated collectible taps. Clear all six boss tracks, open the Celtic triangle with `thestar`, then hold its centre to enter the six-boss medley “Baishui · Finale of Six Demons”.

## Controls

| Action | Input |
|---|---|
| Play notes | `D` `F` `J` `K` / arrow keys / touch lanes |
| Pause | `ESC` / top-left pause button |
| Settings | Chapter map → Settings |
| Chart editor | Chapter map → Chart Editor |
| Hidden entry | Type `thestar` on the chapter screen, or enter it at the bottom of the local diagnostic panel |
| Editor undo / redo | `Ctrl+Z` / `Ctrl+Y`, `Ctrl+Shift+Z` |
| Editor box-select / copy / paste / delete | `Shift+Left click` / `Ctrl+C` / `Ctrl+V` / `Delete` |

## Song library layout

The library is split into layers so built-in charts cannot be overwritten by the editor and custom charts cannot leak into official chapters:

| Layer | Path | Role |
|---|---|---|
| Chapter 1 built-in | `res://songs/*.karazip` | Read-only, shipped with the build |
| System chapters | `res://content/songs/chapter2`, `chapter3` | Authoring masters, copied into the build |
| Singles | `res://content/songs/singles` | Gacha pool, fully shipped since 0.9.0 |
| Player imports | `user://songs/*.karazip` | Editor saves and imports, pack `CUSTOM` |

Release builds contain Chapter 1, Chapter 2, Chapter 3 and the `SINGLES` collection. `content/` is the authoring master; the build copies it into `songs/` and excludes `content/` itself.

## Chart editor

The editor is a first-class part of the project, not a chart patcher:

- 4-lane grid, BPM snap, tap/hold/yellow/forbidden notes and a separate FX track.
- Snapshot-based undo/redo; drags within 350ms merge into one step.
- `Shift+Left click` box-select, `Ctrl+C/V` copy-paste, `Delete` selected notes, select-all and clear.
- Portrait preview, live recording, hold-to-draw, and playtest round trips.
- Autosaved drafts survive playtests; charts can be saved to `user://songs`.
- **Waveform preview**: a symmetric peak envelope drawn from a precomputed cache in both horizontal and portrait views. It is a charting reference and visual decoration only — it never touches judgement, never captures PCM at runtime, and never blocks the audio thread.
- Custom songs without a cache show “No waveform cache” instead of a guessed waveform.

Generate the cache with `python tools/gen_waveforms.py`; files land in `assets/waveforms/<song-id>.json` and are included in release builds.

![Chart editor with waveform preview](docs/screenshots/05-editor-wave.png)

## Calibration and practice

Calibration keeps two values apart:

- **Timing offset**: a continuous metronome; listen to 4 beats, tap 10 times, and take the median. Missing a beat does not end the test.
- **Visual offset**: a ±200ms slider that moves note rendering and trails only, never judgement.
- Profiles are keyed by `OS.get_name() + "|" + AudioServer.get_output_device()`; switching headsets or machines applies the matching profile.

Practice mode is available from the pause menu at 0.5x / 0.75x / 1.0x. Playback rate changes pitch and chart speed together; practice and playtest runs do not write scores or achievements.

## Save data and migration

0.9.1 replaces the “overwrite one JSON” flow with a recoverable write path:

- `user://save.json` uses schema v2; v1 saves migrate on boot, with `user://save.pre_v2.json` kept first.
- Writes go to `save.json.tmp`, are read back and validated, then replace the main file; the previous main file is rotated to `save.json.bak` only if it parses as a Dictionary.
- If the main save is corrupt, the game falls back to `.bak`; the corrupt file is kept as `save.corrupt.<timestamp>.json`.
- A save newer than the current schema locks writes so an older build cannot overwrite it.
- Settings → Save Data exports a `.karasave`, or imports one over the current save. The export contains save, account, settings and avatar; it does not contain song packs or audio.
- Import validates format, container version, SHA-256, save version and avatar PNG first, then backs up `save.json` / `account.json` to `save.pre_import.json` / `account.pre_import.json`; a failed check never overwrites.
- Account data stays separate in `user://account.json`; multiple slots are not implemented yet.

## Localization

UI strings live in `assets/i18n/ui.json` and are read at runtime by the `Loc` autoload.

- New UI uses stable dotted keys such as `settings.perf_low_on` and `editor.autosave_on`.
- The `zh` and `en` tables must both contain the key; missing English keys are recorded in `Loc.missing()`.
- Legacy screens still use Chinese source keys as a compatibility layer; old packs, third-party charts and dynamic text also fall back through it.
- Naming and audit rules are in [`docs/i18n-keys.md`](docs/i18n-keys.md).

Run `tools/loc_audit.gd` for a full English audit; it still reports credits names, artist IDs, ending / BSOD text and neutral values such as `x1.40`. Ending and some legacy strings are not translated yet; the rest are being migrated screen by screen.

## Run from source

### Requirements

- **Godot 4.7.2** standard build (no .NET required)
- Windows 10/11; Android export also needs the Android SDK / JDK
- The song library uses Git LFS

```bash
git lfs install
git clone https://github.com/Karasuba000/KarasuWorld.git
cd KarasuWorld
git lfs pull
```

### Launch

Open `project.godot` in Godot and press `F5`. On Windows you can also run `启动.bat`; the launcher looks for a sibling `godot/` directory by default.

The boot flow runs first (Furrinist logo → photosensitivity warning → chapter map). The release build contains Chapter 1, Chapter 2, Chapter 3 and the singles collection, all directly playable; player-imported charts go under `CUSTOM`.

## karazip format

A `.karazip` is a zip container:

```text
xxx.karazip
├── manifest.json     song metadata, judgement windows, difficulties
├── charts/ez.json    4-lane chart {"t": seconds, "lane": 0..3}
├── charts/hd.json
├── charts/in.json
├── audio/song.ogg    wav / ogg / mp3
└── cover.png         optional jacket
```

Field definitions, validation and packing commands are in [`格式-karazip.md`](格式-karazip.md).

```bash
python tools/karazip.py validate content/songs/chapter3/last_heppytime.karazip
python tools/karazip.py info content/songs/chapter3/last_heppytime.karazip
```

## Self-checks

```bash
godot --headless --path . --script res://tests/smoke_run.gd
```

The smoke suite covers judgement windows, holds/yellow notes, pack read-write, editor read-write, ten-pull gacha and pity. Latest result:

```text
[SMOKE] ALL PASS
```

New 0.9.1 checks:

```bash
godot --headless --path . --script res://tests/test_save_store.gd
godot --headless --path . --script res://tests/test_save_ui.gd
godot --headless --path . --script res://tests/test_game_save_flow.gd
godot --headless --path . --script res://tests/test_calibrate.gd
```

`test_game_save_flow.gd` walks the real `Game` path and rewrites the local test save; back up `save*.json*` and `account*.json*` before running it.

0.9.0 regression checks:

```bash
godot --headless --path . --script res://tools/check_practice.gd
godot --headless --path . --script res://tools/check_editor_undo.gd
godot --headless --path . --script res://tools/check_editor_box.gd
godot --headless --path . --script res://tools/check_wave.gd
```

## Build and release

Export presets and signing material are not committed. Before the first export:

```powershell
Copy-Item export_presets.example.cfg export_presets.cfg
```

Then fill in local paths and the Android keystore under Project → Export in Godot. `export_presets.cfg`, `*.keystore` and `*.jks` are ignored by Git.

- **Windows**: export with the official `4.7.2.stable` template; the editor binary is no longer renamed into the game `exe`.
- **Android**: arm64-v8a, landscape, GL Compatibility; release signing stays local.
- **Versions**: update `config/version` in `project.godot`, the Windows file/product version, and Android `versionCode` / `versionName` together; 0.9.2 uses `0.9.2`, `0.9.2.0`, `24`, `0.9.2`.
- **Release audio**: `python tools/optimize_packs.py <staged songs dir>` transcodes 320k MP3 to 128k OGG in the staging directory only; `content/songs` masters stay untouched.
- **Waveform cache**: `python tools/gen_waveforms.py` rebuilds `assets/waveforms`.
- **Before shipping**: confirm redistribution rights for third-party audio under `content/` and `songs/`.

## Privacy

- `scripts/telemetry.gd` defaults to `ENABLED = false` and `ENDPOINT = ""`; it makes no network requests and uploads no scores or player names.
- The main save is `user://save.json`, containing settings, scores, collectibles and Kcoin. It is backed up as `save.json.bak`; migration and import also leave `save.pre_v2.json` / `save.pre_import.json`, and corrupt files are kept as `save.corrupt.<timestamp>.json`.
- Account name and avatar live separately in `user://account.json`; no online account is required to play.
- A `.karasave` exported from Settings goes wherever the player chooses and contains save, account, settings and avatar — not song packs or audio. The game never uploads it.
- To fully reset, delete `save.json`, `save.json.bak`, `save.pre_*.json` and `save.corrupt.*.json`; deleting only the main file lets the next launch fall back to `.bak`. To clear the account too, delete `account.json` and `account.pre_import.json`.

## Sponsor

KarasuWorld is maintained by one person. If you like the project and want to support future updates, you can find it on Afdian:

- Afdian page: <https://afdian.com/a/kskblzdjd114>
- In game: Settings → Mystery Button → Support on Afdian, then scan the QR code.

Sponsorship is entirely optional and does not affect content, update frequency or download access.

## Known gaps / roadmap

- The editor supports box-select / copy-paste / delete, but batch move and multi-select dragging are not implemented
- Kcoin is currently spent only on gacha; no other sink yet
- One save file at `user://save.json`; multiple slots are not supported
- Android `.karasave` import/export uses the system file picker; desktop is covered, but real-device Android regression is still pending
- Some legacy screens still use Chinese source strings as keys; English display is unaffected, but not all keys have migrated to dotted keys

## Release history

> Dates follow the package build time. Old versions are recorded here but their installers are not published; versions whose original packages were not retained are noted in the entry.

### 0.9.2 · in development

- **Chapter 2 final boss, “Greenhouse”**: in `Buried in the Greenhouse Forest`, one lane is suddenly covered by the same black-and-red framed glitch blocks used by the boss cover. The overlay is drawn as flat perspective quads that follow the lane’s narrowing, instead of screen-axis-aligned rectangles.
- **Covered lane auto-play**: the covered lane ignores player input and is played automatically by the chart clock, so the player cannot be killed by notes they cannot see. Normal input returns when the cover clears.
- **Chapter 3 final boss, “The Blooming”**: a staged CRT signal failure adds row tearing, RGB separation, scanlines, a rolling bright band and noise; each deterioration step adds 12%.
- **Two-side purge**: one tap on each side of the screen outside the lanes (a two-finger double press), or `Space` on desktop, rolls the distortion back by 50%. At 100% the link is cut and a `SIGNAL LOST` termination screen appears.
- **Versions**: source `config/version` and export metadata are now `0.9.2`, Android `versionCode 24`; Windows / Android packages have not been rebuilt yet.
- **Hidden Easter egg, THE STAR**: a new `thestar` passphrase box sits at the bottom of the local diagnostic panel; on desktop, typing `thestar` on the chapter-select screen also opens the Celtic triangle page.
- **Celtic triangle / six bosses**: its six nodes map to `black_wings`, `snow_lament`, `greenhouse`, `embrace_shadow`, `paradise_vanity` and `the_blooming`. Clear all six to unlock the triangle, then hold it for 1.5 seconds to enter the ultimate stage.
- **Baishui ultimate medley**: `songs/_boss_star` stitches excerpts of all six boss tracks into a ~96-second hidden song, with five BPM changes (128 → 112 → 120 → 160 → 100 → 150) and both the Chapter 2 lane seal and Chapter 3 CRT failure active. The old five-tap scrap entry has been removed.

### 0.9.1 · 2026-12-08

- **Save safety**: schema v2 with automatic v1 migration; writes go to a temp file, are validated and then replace the main save, with `save.json.bak` maintained; a corrupt main save falls back to `.bak`; a newer schema locks writes.
- **Save export/import**: Settings gains “Save Data” with `.karasave` export and import. The export contains save, account, settings and avatar, not song packs; import validates format, container version, SHA-256, save version and avatar PNG, then backs up the current files, and never overwrites on a failed check.
- **Calibration 2.1**: continuous metronome with a 4-beat count-in, then 10 valid taps for the median. Missing a beat does not abort, the same beat is not counted twice, and keyboard / mouse / touch are supported.
- **Auto-pause on background**: losing focus or sending the app to the background during play now pauses automatically instead of letting judgement continue.
- **Builds**: Windows file/product version `0.9.1.0`, Android `versionCode 23` / `versionName 0.9.1`; Windows ZIP ~118MB, Android APK ~106MB.
- **Checks**: new tests for the save core, Settings save UI, the real Game save path and calibration; the full smoke suite remains `ALL PASS`.

### 0.9.0 · 2026-12-08

- **Calibration 2.0**: timing offset and visual offset are separate. Visual offset moves note rendering only; profiles are stored per `OS + output device`.
- **Practice mode**: 0.5x / 0.75x / 1.0x from the pause menu, plus a 0.75x retry on the fail screen. Practice and playtest runs never write scores.
- **Editor speed**: undo/redo, Shift box-select, Ctrl+C/V, Delete, and a waveform preview on the timeline.
- **Smaller builds**: Windows now uses the official export template (`exe` 172MB → 104MB); release audio is transcoded to 128k OGG while masters stay untouched.
- **Low-spec mode**: disables the spectrum terrain and note trails without touching judgement.
- **Localization**: new UI uses stable dotted keys with complete zh/en tables; legacy screens keep Chinese aliases for compatibility.
- **Support entry**: README and in-game text both name Afdian; the QR uses the uncropped original image.

### 0.8.1 · 2026-12-08

- In-game Chinese/English switch covering boot, song select, gameplay, results, editor, achievements, collectibles, gacha and credits. English song titles are display-only; pack IDs and saves do not change.
- Credits add arranger `暮夜小黑cat`; the English name is unified as `KarasuWorld`.
- Combo HUD is centred: 1–4 combos hide the number, 5+ show it, and `AUTO PLAY` sits below.
- Settings gains the “Mystery Button”: feedback entry and the Afdian QR.
- Fixes Chinese text left behind on some screens after switching language.

### 0.8.0 · 2026-12-07

- Chapter 2 “Dusk” (8 songs) and Chapter 3 “Long Night” (12 songs), 20 songs total.
- Five English tracks are boss songs with EZ / HD / IN / EX charts; clearing the final boss of each chapter triggers the ending.
- Three achievements: “你掉进陷阱了”, “子弹时间” and “kskbl”.
- Two or more simultaneous presses draw a red outline on the key panel.
- Fall speed cap raised to 3.0x; the account page gains a short bio.

### 0.7.5.1 · 2026-12-06

- Fixed the hidden stage “白穗 / 血日观测” being completely silent when the export contained only imported audio caches and no source files.
- Hit sounds muted by the same cause are fixed as well.
- `0.7.5` is the pre-fix build; `0.7.5.1` includes the audio fix. Original 0.7.2–0.7.5 packages were not retained.

### 0.7.1 · 2026-12-04

- The install note is identical to 0.7.0; treated as a repack / revised build with no separately listed changes.
- Keeps the 0.7.0 account, judgement timeline, credits and built-in Chapter 1 songs.

### 0.7.0 · 2026-12-04

- Custom startup sound added to the intro; returning to chapter select keeps the original prompt sound.
- New account system: opened from the top-left of song select, names up to 32 characters, local image upload for the avatar.
- Results panel gains a judgement timeline on the right: every hit / Good / Miss by time, with avatar and ID above it.
- New credits: viewable any time from Settings; after the first Black Wings clear, the results screen automatically continues into the clear card and STAFF ROLL.
- All five Chapter 1 songs, including the Black Wings boss, are built into the package and no longer depend on an external folder.
- Account data lives separately in `user://account.json`; the telemetry interface is present but disabled by default.

### 0.6.6 · 2026-12-04

- Boot flow now plays on every launch: Furrinist logo → photosensitivity warning → chapter select.
- Added a boot splash and the `boot_user_start` sound; the old title scene is replaced by the boot flow.

### 0.6.5 · 2026-12-04

- Package size drops from about 184.7MB to 92.7MB.
- Adds Frost and Black Mountain covers; the song pack list is adjusted.

### 0.6.4 · 2026-12-03

- Maintenance update; the resource list is basically unchanged from 0.6.3, and no detailed fix note was retained.

### 0.6.3 · 2026-12-02

- Earliest 0.6 package retained locally. By this build it already had a first-launch boot flow, tutorial, achievements, calibration, collectibles, settings, results, the chart editor and `karazip` loading.
- 0.6.0–0.6.2 packages were not found and are not listed.

## Credits

- **Planning / code / charts / UI**: Karasuba
- **Selected music**: 暮夜小黑cat
- **Initial built-in tracks**: local library material, copyright remains with the original authors, used for this project's demo only
- **CC0 SFX**: sources listed in [`assets/audio/gacha/CREDITS.md`](assets/audio/gacha/CREDITS.md)
- **Engine**: Godot Engine 4.7.2

## License

Code, original charts and original art are **All Rights Reserved** by default. Do not copy, modify, redistribute or use them commercially without written permission.

Third-party music, SFX and art remain under their own licenses and are not covered by this project's license. If you are a rights holder and want something removed, open an Issue.

See [`LICENSE`](LICENSE) and [`ASSETS.md`](ASSETS.md) for details.

---

If the project looks interesting, a **Star** is appreciated.  
For playtests and feedback, use Issues.
