# Project Boss — handover

Flutter fork of Namida. `applicationId com.msob7y.namida`, version `8.8.0-beta`.
Remote: `https://gitlab.com/bossblingzs/namida.git`.
Branch: `feature/ported-sources-cast-recognition` (base commit `39bc7178`).

This file merges the previous handover with the equaliser full-parity task.

---

## 1. Environment

### Previous session (build sandbox)

Two filesystems. `/workspace/project` lived on the build sandbox and was reached through
`/tmp/sb.sh '<command>'`; the local shell had a different tree with no toolchain. Files were
edited locally, uploaded with `POST /api/file/upload`, then analysed with:

```bash
/tmp/sb.sh 'cd /workspace/project && export PATH=/workspace/flutter/bin:/workspace/jdk17/bin:$PATH && flutter analyze <paths>'
```

The sandbox shell had no secrets; pushes used a mode-600 credential file that was uploaded,
used with `git push "$(cat file)"`, and deleted in the same command.

### This session (implementation)

No build sandbox, no Android SDK, no JDK, no device. Work happens directly in a clone:

- repo: `/workspace/namida-src`
- Flutter: `/workspace/flutter` (3.47.8, pinned by `pubspec.yaml`), Dart 3.13.7
- `unzip` installed for the SDK bootstrap
- submodules **required before `pub get`**:
  `external/party_relay`, `external/language`, `external/namida-assets`
  (`external/ffmpeg_build` is not needed for analysis)

```bash
git submodule update --init --depth 1 external/party_relay external/language external/namida-assets
export PATH=/workspace/flutter/bin:$PATH
flutter pub get
flutter analyze <paths>
```

Verification ceiling: Dart analysis only. Kotlin, native DSP and device behaviour cannot be
compiled or run here.

---

## 2. Previous task — alternative sources, scrobbling, cast, canvas, recognition

### Done, analyze-clean, committed (`39bc7178`, 67 files)

| Area | Files |
|---|---|
| Sources | `lib/class/sources/{source_provider,jiosaavn_source,addon_source,source_registry}.dart` |
| Scrobbling | `lib/class/scrobble/{scrobble_outbox,lastfm_client,listenbrainz_client}.dart` |
| Cast | `lib/class/cast/{cast_protocol,cast_discovery,cast_client,cast_service}.dart` |
| Canvas | `lib/class/spotify_canvas.dart`, `lib/class/spotify_canvas_service.dart` |
| Recognition | `lib/class/acoustic_fingerprint.dart`, `lib/class/acoustic_recognition.dart` |
| UI | `lib/ui/widgets/cast/{cast_button,canvas_backdrop}.dart`, `lib/ui/pages/recognize_page.dart` |
| Glue | `lib/class/features/boss_features.dart` |
| Import | `lib/class/spotify_import.dart`, `lib/class/tracklist_importer.dart` |

`flutter analyze` over all of it: 0 errors, 0 warnings, 3 style infos.

### Not done — the actual work

1. **Four call sites.** Nothing mounts the new UI.
   - `lib/ui/pages/wide_screen_player_page.dart` — header `Row` at line 117, next to the
     `IconButton` at 121: add a cast button calling `showCastPicker(context)` from
     `lib/ui/widgets/cast/cast_button.dart`.
   - Now-playing artwork: wrap in `CanvasBackdrop(trackId: ..., fallback: existingArtwork)`.
   - `lib/ui/pages/subpages/indexer_missing_tracks_subpage.dart` (788 lines, custom header,
     no AppBar): add a recognition action calling
     `showRecognition(context, matches: matchAgainstLibrary(sample))`.
   - `lib/ui/widgets/settings/extra_settings.dart`:
     `BossFeatures.configureCanvas(accessToken: value)`.

   Read each file's surrounding layout before inserting — the previous session stopped rather
   than blind-edit a `Row` and risk a `RenderFlex` overflow.

2. **PCM decode path.** `AcousticFingerprint.fromPcm16` needs 8 kHz mono `Int16List`;
   nothing produces it. Wire the FFmpeg controller to decode a window and feed the index.
   Without this, recognition scores an empty index and always returns nothing.

3. **Canvas login.** `SpotifyCanvas` takes a token; there is no flow to obtain one.
   BitChord uses a guarded WebView login. Until that exists, Canvas is ◐, not ✔.

4. **Device test.** No Chromecast, no Spotify token, no decoded audio has touched any of this.
   CASTV2 protobuf framing is the likeliest first-contact failure.

### Build status

`assembleRelease` failed at `:app:compileFlutterBuildRelease` → `Building native assets failed`.
Cause: the FFmpegKit hook shells out to `unzip`, which was absent; a shim existed and the AAR
was present and SHA256-verified, but the task still exited 1. Existing APKs in `build/` are
stale from Dec 7.

### Comparison pages (served, not in git)

`parity.html`, `bitchord.html`, `three-way.html`, `four-way.html` under `/workspace/apk`.
The four-way page compares Boss against Square (`Lelonio/Square`), MuSicX (`ufoptg/MuSicX`)
and YumaPlayer (`MuwMx/YumaPlayer`) across 62 features: 14 shipped by all four, 20 Boss-only.

### Order of work (previous)

Call sites → PCM decode → Canvas login → device test → release build.

---

## 3. New task — equaliser full parity with Poweramp EQ

Boss's parametric equaliser is real: RBJ biquads at 48 kHz, 8 filter types, per-band Q/slope/
channel, auto preamp, limiter, presets, per-device assignment, Equalizer APO import/export.
The parity audit scored **29 strict parity, 16 Boss-only, 6 partial, 11 gaps (73%)**.

Close the 11 gaps end to end:

| # | Gap | Plan |
|---|---|---|
| 1 | Global start/end frequency range | `ParametricEqualizer.minFrequency/maxFrequency`, clamp bands, drive curve scale and editors |
| 2 | Per-band colour coding | `EqualizerBand.color`, persistence, swatches, colour on curve and chips |
| 3 | Balance (L/R) | `PlayerConfig.balance`, settings key, slider, mpv `--balance`, Android capability gate |
| 4 | Built-in AutoEQ device database | **Full** AutoEq import from GitHub, searchable picker |
| 5 | 64-bit internal processing | Output-quality setting + capability model; engine-gated |
| 6 | Configurable resampler | Output-quality setting + mpv wiring where supported |
| 7 | Dither options | Output-quality setting + mpv wiring where supported |
| 8 | EQ other apps (system-wide) | Android `AudioEffect` bridge on the global session |
| 9 | Advanced Player Tracking | Media-session/notification listener tracking |
| 10 | Per-app presets | package → preset map, applied on active-app change |
| 11 | Audio-session / accessibility hook | Service registration, permissions, opt-in |

### AutoEq import (gap 4)

Pulled **fully** from `github.com/jaakkopasanen/AutoEq` at commit `7ae0f56`:

- source: `results/**/*ParametricEQ.txt` via sparse checkout
- **8,850 presets**, 23 measurement sources (crinacle 2,036; Innerfidelity 933;
  Super Review 885; Rtings 795; oratory1990 736; …)
- generated `assets/autoeq/autoeq.tsv` (2.14 MB), one row per preset:
  `source \t form \t model \t preamp \t type,freq,gain,q;…` (max 10 filters, AutoEQ default)
- loader: `lib/class/autoeq/autoeq_database.dart`
- picker: searchable sheet from the equaliser actions row

---

## 4. Status

| Item | Status | Notes |
|---|---|---|
| Previous 67-file commit | done | `39bc7178` |
| AutoEQ full database | **done** | 8,850 presets, 23 sources, AutoEq `7ae0f56`, searchable picker |
| EQ global frequency range | **done** | model + persistence + curve/editor + range presets |
| Per-band colour | **done** | persisted, swatches, node and chip tint |
| Balance | **partial** | wired through `PlayerConfig`, settings and mpv; Android engine has no per-channel stage, slider hidden |
| 64-bit / resampler / dither | blocked | the just_audio engine exposes no output-format stage; adding one is native work |
| System-wide EQ | blocked | needs an Android `AudioEffect` service + global session; cannot compile/test in this environment |
| Player tracking + per-app presets | blocked | depends on the system-wide service and notification access |
| 4 call sites | **partial** | cast button added; canvas backdrop, recognition action and canvas token setting remain |
| PCM decode path | not done | FFmpeg window → 8 kHz mono `Int16List` still missing |
| Canvas login | not done | no WebView token flow |
| Device test | blocked | no Chromecast, Spotify token or Android device |
| Release build | blocked | `flutter analyze lib` is 0 errors, but no Android SDK/JDK here; FFmpeg native-assets failure unresolved |
| Localization fallback | **done** | 19 bandwidth/cookie keys added as English fallbacks |

### Changed in this session

- `lib/class/autoeq/autoeq_database.dart` (new) + `assets/autoeq/autoeq.tsv`
- `packages_compat/basic_audio_handler/lib/src/player_config.dart` — range, colour, balance
- `packages_compat/basic_audio_handler/lib/src/{av_player,handler}.dart` — balance stage
- `lib/class/custom_mpv_player.dart` — mpv `balance`
- `lib/controller/{settings.player,player_controller}.dart`, `lib/base/audio_handler.dart` — balance plumbing
- `lib/ui/pages/sound_control_page.dart` — balance slider
- `lib/ui/pages/sound_control_page.parametric.dart` — range/colour UI, AutoEQ picker
- `lib/ui/pages/wide_screen_player_page.dart` — cast button
- `lib/core/translations/language.dart` — 19 l10n fallbacks
- `lib/controller/player_controller.dart` — removed invalid `isMainPlayer` ctor args

### Verification

```bash
export PATH=/workspace/flutter/bin:$PATH
flutter analyze lib                 # 0 errors
flutter analyze <touched package files>  # 0 errors
```
