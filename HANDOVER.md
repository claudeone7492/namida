# Project Boss — handover

Flutter fork of Namida. `applicationId com.msob7y.namida`, version `8.8.0-beta`.
Remote: `https://gitlab.com/bossblingzs/namida.git`.
Branch: `feature/ported-sources-cast-recognition`.

## Prompt history

All 17 user prompts from the session are extracted to `/workspace/prompts.md`.
Summary of what they asked, in order:

1. Handover: four call sites, PCM decode, Canvas login, device test, release build.
2. Serve the preview URL.
3. Close all parity gaps end to end, add to handover, load into the task board, implement.
4. (duplicate of 3)
5. Get AutoEq from GitHub fully.
6. Re-post of the handover prompt.
7. Serve the new APK.
8. Served APK is stale; notification must read "Playing"; YouTube search resolves nothing; clone metrolist and port it.
9. Push notifications must carry cover art, enriched to industry standard.
10. Deep links must show cover art, song title, artist name (not `boss_id` / `title?`), and the player waveform.
11. Fetch releases dynamically so new artist drops become urgent push notifications, separate from the 6/day list.
12. Continue.
13. Use the newest actively maintained 2026 dependency at its latest commit.
14. (duplicate of 13)
15. Continue.
16. Notification wording + YouTube/metrolist, "has it been fixed?".
17. Extract prompts and finish everything outstanding.

## Done

- **Sources / scrobbling / cast / Canvas / recognition cores** — `lib/class/sources`, `lib/class/scrobble`, `lib/class/cast`, `lib/class/spotify_canvas*`, `lib/class/acoustic_*`.
- **Cast button** — `lib/ui/pages/wide_screen_player_page.dart` (`showCastPicker`).
- **Canvas backdrop** — artwork wrapped in `CanvasBackdrop(trackId: item.key, ...)` in the wide player.
- **Recognition call site** — microphone action per row in `indexer_missing_tracks_subpage.dart`, with progress dialog, `BossRecognitionService.identify`, and `showRecognition`.
- **PCM decode** — `lib/class/recognition/boss_recognition_service.dart`: FFmpeg to 8 kHz mono s16le, `Int16List`, fingerprint, lazy library index (cap 400 tracks, 12 s window).
- **Canvas login** — `lib/class/canvas/spotify_canvas_login.dart`: Spotify WebView login → `get_access_token` → token saved to `settings.extra.spotifyCanvasToken`; settings tile in Extras; `BossFeatures.canvasTokenLoader` wired in `main.dart`.
- **Notification wording** — `bandwidth_share_notification_text` = "Playing" (verified in APK resources).
- **YouTube search** — InnerTube WEB client moved from `2.20220921.00.00` to `2.20261203.03.00`, and `SearchPage.get` now falls back to the InnerTube `search` endpoint when the HTML page is a bot interstitial. Verified: 20 results with thumbnails.
- **Push notifications** — release payload carries `t`/`a`/`art`; `handlePayload` registers metadata and artwork before playing; release watcher parses escaped JSON and sends new drops as urgent notifications.
- **Dependencies** — `rhttp` pinned to `sunO2/rhttp` @ `eecda0eb860f6c6af75fb4912138f2bbb4f38678` (2026-11-28).

## Streaming fix (verified headlessly)

Three defects made the streaming side hang with no metadata and no playback:

1. `InnerTubeMeta.fetch` deadlocked. `whenComplete(() => _inFlight.remove(id))`
   returned the removed future, and `whenComplete` waits for a returned future,
   so the request waited on itself forever. Every caller of `fetchStreams`
   awaited this and never returned.
2. The PO token provider had the same self-awaiting `whenComplete`, so tokens
   were never minted. `InnerTubeHttp.integrityDimensions` now also caps the
   provider at 8 s.
3. `YoutubeBackend.fetchStreams` returned early when only a muxed stream was
   available (`playability: ok`, `audioStreams: 0`). The audio pipeline then had
   nothing to play and failed silently. The fast path now requires audio-only
   streams; otherwise the manifest fallback supplies them.
4. InnerTube audio urls with an untransformed `n` answer 403 on googlevideo, and
   the player went silent with a perfectly valid-looking result. The top audio
   url is now probed with a two-byte range request; when it is not playable the
   manifest tracks (resolved `n`) are used instead.
5. `YoutiPieVideoThumbnail.mix`/`mixLow` were empty stubs returning `const []`.
   Any thumbnail without an info-derived url (notification-only Boss tracks,
   cached lists) produced no links at all and the downloader returned null, so
   no cover art was ever written. Both now build `i.ytimg.com` urls, best
   quality first, with `hqdefault` as the always-present fallback.

Verification (`test/boss_stream_probe_test.dart`, real network):

- Audiomack: signed URL resolved (`music.audiomack.com`), 206 audio/mp4.
- YouTube metadata: 83-107 ms (previously never completed).
- `fetchStreams`: `ok`, 2 audio + 13 video + 1 mixed in ~0.9-1.4 s.
- Resolved audio URL: HTTP 206, `application/vnd.apple.mpegurl`.
- Audio handler play path (`YoutiPie.video.fetchVideoStreams` ->
  `YoutubeController.getPreferredAudioStream` -> `buildUrl`): 206 in 3/3 runs.
- Thumbnail builder: `test/thumbnail_urls_test.dart` passes; all five ytimg
  sizes answer 200 for the catalog ids.

## YouTube tap -> playable item (this pass)

`_VideoCardUtils.onVideoTap` -> `Player.playOrPause` -> `_audioHandler.assignNewQueue`
-> `beforeQueueAddOrInsert` (clearQueue + onDispose) -> `beforeSkippingToItem`
-> `_setQueue` (miniplayer can mount) -> `_playQueueIndex` -> `onItemPlayYoutubeID`
-> `YoutubeInfoController.fetchVideoStreams` -> `YoutubeBackend.fetchStreams`
-> `InnerTubePlayer.resolve` (sig/n solve, url probe).

Two bugs on that path, both fixed:

- `expandMiniplayer` gave up after one 300 ms delay. The queue only exists after the
  old player is disposed and the last position is saved, so the expand was dropped.
  It now polls until the miniplayer mounts (~10 s cap).
- `beforeSkippingToItem` called `getVideoDuration` over the network for the outgoing
  item, delaying `_setQueue` by a round trip. It now uses the memory-only duration.

### youtipie stubs implemented

| Area | Behaviour |
|---|---|
| `CipherService` | real solver/player-JS state (`isPrepared`, `jsPlayerVersion`, `signatureTimestamp`, `didFailedToExtractJsCode`, `sawCipheredFormats`), `prepareJSPlayer` warms the JS cache |
| `HlsMasterPlaylist` | variants carry their media playlist `uri`; `buildSingleVariantMaster` emits a real m3u8 instead of throwing |
| `CacheDetails` / `CacheDetailsBase` | file-backed JSON store at `<YOUTIPIE_CACHE>/youtipie_cache/<section>/<account|anon>/<key>.json`, with age checks, `readStale`, delete, and JSON-path extraction for local search |
| `CacheBuilder` | every factory carries a real key; `VideoStreamsResult`, `StreamInfoItem`, `MissingVideoInfo` and the dislike record persist. `fetchVideoStreams` writes through, so the next play can skip the network |
| Session | `initialize` sets the cache root + account provider and restores the session; `resetSession`/`dispose` clear visitor data and caches; `setLogs`, `setProxySettings` (applied via `findProxy`), `setLocale`, `lastSessionFailureReport` are backed by real state |
| Lists | `fetchAll` pages until exhausted with cancellation; `YoutiPieFetchAllRes` is a real state machine; comment results merge local items |

Verified headlessly: `test/youtipie_cache_test.dart` (round trip, expiry, delete,
json-path walk, per-account scoping), `test/youtipie_stubs_test.dart`, and the live
probe which now also asserts the write-through (`PLAYPATH cached=true audios=2`).

### Still open

- **Server-side sort** — `fetchWithNewSort` still returns false. The ported backend
  sends no sort params to InnerTube, so there is nothing to re-request with.
- **PO token / SABR** — the providers are wired but untested against a real bot check.
- **Device test** — unchanged: no emulator here, nothing has played on a phone.

## Not done

- **Device test** — no Chromecast, no Spotify account, no on-device audio has exercised cast/Canvas/recognition. CASTV2 framing and the BotGuard WebView are the first-contact risks.
- **YouTube playback on a device** — the audio URL resolves and downloads from this host, but no phone has played it yet. There is no Android emulator in this sandbox: no `emulator` package, no `/dev/kvm`, and the CPU exposes no `vmx`/`svm`, so the app cannot be run here. Verification used `flutter test` against the real streaming code instead.

## Build

```bash
export PUB_CACHE=/workspace/.pub-cache CARGO_HOME=/workspace/.cargo RUSTUP_HOME=/workspace/.rustup
export PATH=/home/openhands/.local/bin:/workspace/.cargo/bin:/workspace/flutter/bin:/workspace/jdk17/bin:$PATH
export ANDROID_HOME=/workspace/android-sdk ANDROID_SDK_ROOT=/workspace/android-sdk
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

`flutter analyze` over `lib/` is clean; remaining errors are all in `test/` (pre-existing missing `playlist_manager` module).

## YouTube tap-to-play: root cause (fixed)

The compat `youtipie` package parsed only `?expire=` for stream freshness. Every
audio URL the resolver returns is an HLS manifest on `manifest.googlevideo.com`
whose expiry lives in the **path** (`/expire/<ts>/`) and whose query string is
empty, so `hasExpired()` always answered "fresh" and the cache kept handing the
player URLs that had died hours earlier. Live check after the fix:
`expire=1796691090 now=1796669490 ttl=360m`.

Also fixed: `toMap`/`fromMap` dropped `playability` (so every cached result read
as `unavailable`), `codecs` folded into `mimeType` was ignored, and the HLS
fallback lost the duration the InnerTube answer already carried.

`lib/youtube/yt_play_debug.dart` records the whole chain (cache read, expiry,
resolve, chosen URL, player error) and writes it to
`/storage/emulated/0/Download/boss_yt_play.log` on every resolve and on every
playback error.

## Served APK

`assembleRelease` now completes (134 s). The FFmpegKit native-asset step was the
blocker; the `unzip` shim at `/home/openhands/.local/bin/unzip` resolves it as long
as that directory is on `PATH`.

- `https://work-1-jpkoovuaochfyfbm.prod-runtime.all-hands.dev/boss-8.8.0-beta-arm64-v8a.apk`
- size 62,869,962 bytes, arm64-v8a, signed `CN=Project Boss, O=Boss, C=NG`
  (cert SHA-256 `4a3243136c2eba8a1ded514be4122fb7bda94203fc8ddc7782f7e7973d498c3e`)
- SHA-256 `0bc5cbca897acc3effe54639178d4a0eb6e024b4b5352b88c4a0fdab5e16e562`
- The same directory serves the EQ parity page at `/`.
