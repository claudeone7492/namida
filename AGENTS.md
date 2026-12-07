# Repository notes

Flutter fork of Namida (Project Boss). Build and toolchain details live in `HANDOVER.md`.

- Analyze: `PUB_CACHE=/workspace/.pub-cache /workspace/flutter/bin/flutter analyze` (only `test/` has pre-existing errors).
- Build: `flutter build apk --release --target-platform android-arm64 --split-per-abi` with `ANDROID_HOME=/workspace/android-sdk` and the Rust toolchain on `PATH`.
- The sandbox wipes `$HOME`, so `PUB_CACHE`, `CARGO_HOME` and `RUSTUP_HOME` are kept under `/workspace`.
- YouTube: InnerTube clients live in `packages_compat/youtipie/lib/src/innertube_client.dart`; the search HTML parser falls back to InnerTube in `packages_compat/youtube_explode_dart`.
