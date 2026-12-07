# Agent memory

## YouTube stack (packages_compat/youtipie)

- `lib/src/core/innertube_api.dart` — signed-in InnerTube transport: `InnerTubeSession` (cookies → SAPISIDHASH), `InnerTubeApi.post/browse/next/search/getJson/getJsonText`, JSON helpers (`walkJson`, `findNode`, `findText`, `findContinuation`, `textOf`).
  - Use `textOf(value)` instead of `value.textValue` whenever the receiver is `dynamic` (extension methods are skipped on dynamic dispatch).
- `lib/src/core/renderers.dart` — InnerTube renderers → models. Handles legacy (`videoRenderer`, `commentRenderer`) and current (`lockupViewModel`, `commentViewModel` + `commentEntityPayload`) shapes, plus WEB_REMIX (`musicTwoRowItemRenderer`, `musicResponsiveListItemRenderer`).
- `lib/src/services.dart` — every `YoutiPie.*` service is implemented against InnerTube; account-scoped calls pass `auth: true`.
- `lib/managers/account_manager.dart` — session persistence (`youtipie_session.json` under `CacheManager.directory`), sign-in through `NamicoLoginManager.launchLogin`.
- Sign-in WebView lives in the app: `lib/youtube/functions/yt_login_webview.dart` (installed from `main.dart`); `namico_login_manager` only exposes `loginRunner`.

## Pagination

`YoutiPieListWrapper` carries `paging: PagingState(token)` + `nextPage`, so `fetchNext()` appends in place. Result constructors forward `super.paging, super.nextPage`.

## Verification

- `flutter analyze lib` in `packages_compat/youtipie`, `packages_compat/namico_login_manager` and the app must stay error-free.
- Anonymous InnerTube endpoints (comments, channel tabs, search, hashtag, music, SponsorBlock, RYD, oEmbed) were verified live; account-only endpoints (likes, playlists, subscriptions, notifications, history, feedback, comment writes) need a signed-in session.

## Stream resolution (youtipie)

- `InnerTubePlayer.resolve()` rotates clients through `ClientHealth.order()` (preferred first, then healthiest, cooling-down clients last), records every outcome, and retries with session cookies when playability says `loginRequired`/`ageRestricted`.
- `ClientHealth` cooldowns: bot check 20 min, rate limit 10 min, sign-in/age 45 min, unknown 3 min; entries decay after 6 h.
- `PlayerJsCache` caches the `assets.js` bundle in memory and on disk (`configureCache(dir)`); `SigTransform` applies the classic reverse/splice/swap/rotate transform in pure Dart.
- `LocalSigChallengeSolver` is the registered solver: local `sig` when the player still uses the classic shape, otherwise it delegates both `sig` and `n` to the app's `WebViewEJSSolver` (`lib/youtube/functions/yt_js_challenge.dart`).
- Live metadata: `InnerTubeStreams.isLive/liveStart/liveEnd/dvrWindow`; `InnerTubePlayer.refresh(videoId)` drops the cache entry and re-resolves.
- Most replayed: `YoutiPie.video.fetchMostReplayed(videoId)` → `Renderers.heatmap`.

## Client catalog & content-aware rotation

- `innerTubeClients` holds 14 profiles; ANDROID_VR and VISIONOS are the ones verified returning streams from a datacenter IP (4 audio + 22 video on a live check), the rest are fallbacks that fail independently.
- `VideoContentKind` (general/music/live/shorts/embedded) drives the starting order via `ClientSelection.preferredNames`; `resolve` also re-aims mid-flight when the first player response says the video is live (`isLiveContent`) or music (`musicVideoType`).
- `resolve` caps at 6 attempts inside a 15 s budget, so a 14-client catalog cannot stall playback.
- `test/client_rotation_test.dart` covers the ordering and does one live resolve.

## Vendored Metrolist client catalog (38 profiles)

- Source of truth: `MetrolistGroup/innertubex` `src/commonMain/kotlin/com/metrolist/innertubex/models/YouTubeClient.kt`. Parsed with `/tmp/extract_full.py` (handles `val X = YouTubeClient(...)`, `val Y = X.copy(...)` and `X.userAgent` references).
- `InnerTubeClient` now carries the full Metrolist model: profileId, os/device fields, loginSupported/loginRequired, useSignatureTimestamp, isEmbedded, useWebPoTokens/requirePoToken/poTokenBinding, includeUserAgentInContext, useSabr, useMusicPlayerEndpoint, skipPlayerResponseValidation.
- Health and ordering key on `client.id` (profileId), not `client.name` — four ANDROID_VR versions share one wire name.
- Live probe of all 38 (2026-12-07): working = ANDROID, ANDROID_SABR, ANDROID_VR 1.65.10/1.61.48/1.43.32/NO_AUTH/SABR, VISIONOS/0_1/SABR, IOS/SABR, IPADOS, ANDROID_KIDS, IOS_PRODUCER. Login walls = WEB_CREATOR, ANDROID_CREATOR, IOS_MUSIC, ANDROID_PRODUCER. Bot check = all WEB*/MWEB*/TVHTML5*. HTTP = ANDROID_MUSIC 400, MEDIA_CONNECT_FRONTEND 403.
- Without a JS solver installed, these profiles return ~29 of 30 formats as `signatureCipher`; the apps
## Vendored Metrolist client catalog (38 profiles)

- Source of truth: MetrolistGroup/innertubex, file src/commonMain/kotlin/com/metrolist/innertubex/models/YouTubeClient.kt. Parsed with /tmp/extract_full.py, which handles val X = YouTubeClient(...), val Y = X.copy(...) and X.userAgent references.
- InnerTubeClient now carries the full Metrolist model: profileId, os/device fields, loginSupported/loginRequired, useSignatureTimestamp, isEmbedded, useWebPoTokens/requirePoToken/poTokenBinding, includeUserAgentInContext, useSabr, useMusicPlayerEndpoint, skipPlayerResponseValidation.
- Health and ordering key on client.id (profileId), not client.name: four ANDROID_VR versions share one wire name.
- Live probe of all 38: working = ANDROID, ANDROID_SABR, ANDROID_VR 1.65.10/1.61.48/1.43.32/NO_AUTH/SABR, VISIONOS/0_1/SABR, IOS/SABR, IPADOS, ANDROID_KIDS, IOS_PRODUCER. Login walls = WEB_CREATOR, ANDROID_CREATOR, IOS_MUSIC, ANDROID_PRODUCER. Bot check = every WEB*/MWEB*/TVHTML5* profile. HTTP = ANDROID_MUSIC 400, MEDIA_CONNECT_FRONTEND 403.
- Without a JS solver installed these profiles return ~29 of 30 formats as signatureCipher; the app's WebView EJS solver is what makes them playable, so headless tests only see the one direct-URL format.
