<p align="center">
  <img src="assets/icon/toki_icon.svg" alt="Toki" width="88">
</p>

<h1 align="center">Toki (解)</h1>

<p align="center">
  An offline Japanese OCR reader and dictionary with sub-10 ms lookups and a minimal <em>Paper &amp; Ink</em> interface.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3-02569B?logo=flutter&logoColor=white" alt="Flutter">
  <img src="https://img.shields.io/badge/Rust-engine-000000?logo=rust&logoColor=white" alt="Rust">
  <img src="https://img.shields.io/badge/Offline--First-no%20network-2E7D32" alt="Offline-First">
  <img src="https://img.shields.io/badge/Android-5.0%2B-3DDC84?logo=android&logoColor=white" alt="Android">
</p>

---

## Key Features

- **Live camera & gallery still scan** — Real-time recognition of horizontal (横書き) and vertical (縦書き) Japanese text, or scan a photo from the gallery. Still images are downscaled to a 2048 px long side before OCR, and bounding boxes are mapped back to screen coordinates precisely.
- **Interactive focus box** — A draggable, resizable viewfinder with a vermilion (`#E5484D`) accent. The center crosshair continuously picks the nearest word, shows its meaning, and drives the camera's focus point. Pausing freezes the current result.
- **Smart noise filtering** — Furigana is detected by comparing the glyph size of kana-only lines against the adjacent kanji line (above it for 横書き, to its right for 縦書き) and attached to its host instead of being looked up. Latin, Hangul and digit-only elements are dropped before they reach the engine.
- **Sub-10 ms offline Rust engine** — Morphological segmentation (lindera, IPADIC), verb/adjective deconjugation (e.g. `使っていない` → `使う`), and full dictionary lookup (JMdict + KANJIDIC2) in a read-only SQLite database, all within a 10 ms budget enforced by a release-mode test.
- **Word detail sheet & kanji breakdown** — A draggable sheet with furigana, part-of-speech labels, numbered definitions, offline `ja-JP` text-to-speech, and a per-kanji breakdown (stroke count, on'yomi, kun'yomi, meanings).
- **History, bookmarks & Anki export** — Stored in a separate read-write `user_data.db`, so dictionary updates never touch user data. Bookmarks export to a CSV with Anki header directives (`#separator`, `#columns`), importable directly in Anki 2.1.55+.

## Architecture

```
camera (CameraX) ──┐
                   ├─► Google ML Kit Text Recognition V2 (Japanese)
image_picker ──────┘                 │
                                     ▼
                coordinate mapper + furigana / non-Japanese filter   (lib/ocr/)
                                     │
                                     ▼  flutter_rust_bridge (FFI)
                        lindera tokenizer ─► deconjugator             (rust/src/core/)
                                     │
                                     ▼
          dictionary.db (read-only)  ·  user_data.db (read-write)     (rust/src/db/)
```

On first launch the bundled `assets/dictionary.db` is copied atomically to app storage (versioned, so updated builds replace it) and opened by the Rust engine. No network calls are made at runtime.

### Tech Stack

| Layer | Technology |
|---|---|
| UI | Flutter / Dart, `CustomPainter` overlays |
| Camera / images | `camera`, `image_picker` |
| OCR | `google_mlkit_text_recognition` 0.17 (Japanese script) |
| FFI | `flutter_rust_bridge` 2.13.0 |
| NLP | Rust, `lindera` 0.30 (IPADIC, embedded) |
| Storage | SQLite via `rusqlite` (bundled) |
| Audio / sharing | `flutter_tts`, `share_plus` |

## Project Structure

```
lib/
├── main.dart                  # App entry, engine bootstrap
├── database_helper.dart       # Versioned atomic copy of the bundled dictionary
├── ocr/
│   ├── camera_session.dart    # Camera stream, throttled OCR, focus control
│   ├── coordinate_mapper.dart # Image ↔ screen coordinate mapping
│   ├── furigana_filter.dart   # Furigana and non-Japanese filtering
│   └── ocr_frame.dart         # OCR result → dictionary words
├── ui/
│   ├── camera_screen.dart     # Live scan screen
│   ├── still_scan_screen.dart # Gallery image scan
│   ├── focus_box_overlay.dart # Draggable / resizable focus box
│   ├── ocr_overlay_painter.dart
│   ├── word_preview.dart
│   ├── word_detail_sheet.dart # Definitions, TTS, kanji breakdown
│   ├── saved_words_screen.dart# History, bookmarks, Anki export
│   ├── lookup_test_screen.dart# Manual text lookup bench
│   ├── pill_button.dart
│   └── theme.dart             # Paper & Ink design tokens
└── src/rust/                  # Generated FFI bindings (do not edit)

rust/src/
├── api/                       # FFI entrypoints exposed to Dart
│   ├── engine.rs              # init_engine, analyze_text, lookup_kanji
│   └── user.rs                # History, bookmarks, CSV export
├── core/                      # Pure NLP logic
│   ├── tokenizer.rs           # lindera IPADIC tokenizer
│   └── deconjugate.rs         # Verb / adjective grouping
├── db/
│   ├── mod.rs                 # Read-only dictionary queries
│   └── user.rs                # Read-write user_data.db
└── frb_generated.rs           # Generated glue (do not edit)

assets/
├── dictionary.db              # Prebuilt JMdict + KANJIDIC2 database
└── icon/                      # App icon sources
```

## Installation

### Download APK (Beta)

Download `app-arm64-v8a-release.apk` from the [GitHub Releases](https://github.com/Richterite/toki/releases) page and install it on an arm64 Android device.

> **Note:** Audio pronunciation uses the device's text-to-speech engine. Install the Japanese voice data in your system TTS settings (e.g. *Settings → Text-to-speech → Speech Services by Google → Install voice data → Japanese*).

### Build from Source

**Prerequisites**

- Flutter SDK (Dart ≥ 3.13)
- Rust stable toolchain with the Android target:
  ```sh
  rustup target add aarch64-linux-android
  ```
- Android SDK + NDK (install the NDK via Android Studio's SDK Manager)

The Rust crate is compiled automatically by Flutter via cargokit. The first build downloads the IPADIC dictionary for lindera, so network access is needed at build time only.

**Run and build**

```sh
flutter pub get
flutter run                                    # debug build on a connected device
flutter build apk --release --split-per-abi    # → build/app/outputs/flutter-apk/
```

**Development**

```sh
flutter_rust_bridge_codegen generate   # after editing rust/src/api/
flutter analyze
flutter test
cd rust && cargo clippy --all-targets && cargo test --release   # includes the <10 ms latency test
```

## Dictionary Data Attribution

This application uses the [JMdict](https://www.edrdg.org/wiki/index.php/JMdict-EDICT_Dictionary_Project) and [KANJIDIC2](https://www.edrdg.org/wiki/index.php/KANJIDIC_Project) dictionary files. These files are the property of the [Electronic Dictionary Research and Development Group](https://www.edrdg.org/) (EDRDG), and are used in conformance with the Group's [licence](https://www.edrdg.org/edrdg/licence.html).

The files are made available under the [Creative Commons Attribution-ShareAlike 4.0 International](https://creativecommons.org/licenses/by-sa/4.0/) licence. The bundled `assets/dictionary.db` is a derived work of these files and is distributed under the same licence.
