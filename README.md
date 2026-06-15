# Gitarstemmer

A small, native **macOS guitar tuner**. Pick your audio input (built-in mic, USB
interface, audio card…), choose a tuning, and tune with Hz-accurate pitch
detection and clear color + arrow feedback — plus an at-a-glance readout in the
macOS menu bar.

> _“Gitarstemmer” is Norwegian for “guitar tuner”. The UI is available in English
> (default) and Norwegian._

No Xcode project, no dependencies — just a `swiftc` build script and the Command
Line Tools.

## Features

- **Input device picker** — enumerates Core Audio inputs (built-in mic, external
  sound cards / audio interfaces) and lets you switch on the fly.
- **Tunings** — Standard E, ½ down (E♭), ½ up (F), Drop D, Drop D ½ down, Drop D
  ½ up, 1 down (D), Drop C, DADGAD, Open G.
- **Hz-accurate detection** — McLeod-style NSDF pitch detection limited to the
  guitar range (60–1100 Hz) with parabolic interpolation for sub-cent precision.
- **Color feedback** — 🟢 green within ±5 cents, 🟡 yellow within ±15, 🔴 red beyond.
- **Arrows** — ▲ when the string is flat (tune up), ▼ when sharp (tune down).
- **Automatic string detection** — finds the nearest string in the active tuning
  and shows its letter + octave (so low E₂ and high E₄ are distinguished).
- **Menu-bar readout** — shows the note plus an angled arrow whose angle encodes
  distance (`—` in tune, `↗/↘` slightly off, `↑/↓` far off). Turns **green** the
  moment you’re in tune, with a short latch so it’s easy to catch.
- **Localized** — English and Norwegian (Bokmål).

## Requirements

- macOS 13 or later (Apple Silicon or Intel).
- Xcode **Command Line Tools** (provides `swiftc`) — a full Xcode install is not
  needed:
  ```sh
  xcode-select --install
  ```

## Build & run

```sh
./build.sh
open build/Gitarstemmer.app
```

`build.sh` compiles the Swift sources, assembles `build/Gitarstemmer.app`, copies
the app icon and localizations into the bundle, and ad-hoc signs it. On first
launch macOS asks for microphone access.

To install it like a normal app, drag `build/Gitarstemmer.app` into
`/Applications`.

## Usage

1. Launch and click **Start** (grant microphone access the first time).
2. Choose your **input device** and **tuning** in the window.
3. Pluck a single open string — the app detects which string it is and shows how
   far off you are (Hz, cents, color, arrow).
4. Glance at the **menu-bar item** for a compact readout while you keep playing.

## Language

English is the development/default language; Norwegian (`nb`) is included. macOS
selects the language from your system settings. To set it explicitly, use
System Settings → General → Language & Region → (app list) → Gitarstemmer, or
launch with an override:

```sh
open build/Gitarstemmer.app --args -AppleLanguages '(en)'   # or '(nb)'
```

## How it works

Audio is captured with `AVAudioEngine` from the selected Core Audio device (set
via the AUHAL `kAudioOutputUnitProperty_CurrentDevice`). Every ~40 ms a 4096-sample
window is analysed with a normalized square difference function (NSDF / McLeod
pitch method), restricted to the guitar range to lock onto the fundamental and
avoid octave errors. The detected frequency is matched to the nearest string in
the active tuning; the cents offset drives the colors, arrows and menu-bar glyph.

## Project layout

| Path | What |
|------|------|
| `Sources/App.swift` | SwiftUI app, main window UI and menu-bar item |
| `Sources/Tuner.swift` | Audio engine, pitch detection, tuning logic |
| `Sources/AudioDevices.swift` | Core Audio input-device enumeration |
| `Sources/Tunings.swift` | Tuning + string definitions |
| `Sources/Localization.swift` | `NSLocalizedString` helper |
| `Localization/{en,nb}.lproj/` | Strings files |
| `tools/MakeIcon.swift` | Generates the app icon (`AppIcon.icns`) |
| `build.sh` | Builds the `.app` |

## License

[MIT](LICENSE) © 2026 Espen Bjørk
