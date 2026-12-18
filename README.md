# Clackinator

Clackinator is a native macOS menu bar utility that plays mechanical-style keyboard sounds while you type. Choose from five original sounds or import your own audio. No account is needed. Input Monitoring is optional for preview and required for background typing.

[Setup and troubleshooting](docs/support.md) · [Privacy policy](docs/privacy.md)

## Direct updates

If your menu has no update button, [download the latest DMG](https://github.com/reuben-roy/Clackinator/releases/latest) and install it once. Starting with version 1.0 build 6, use **Check for Updates…** in the menu bar. Periodic checks are optional and off by default. The [privacy policy](docs/privacy.md) describes GitHub requests. The Mac App Store build uses Apple’s update system.

## Building from source

The repository contains two targets sharing one framework:

| Target | Bundle ID | Distribution |
|--------|-----------|--------------|
| `ClackinatorDirect` | `com.clackinator.direct` | Developer ID signing, notarized DMG, signed Sparkle updates |
| `ClackinatorAppStore` | `com.clackinator.appstore` | Sandboxed Mac App Store validation path |

Shared behavior lives in the **`ClackinatorCore`** framework: global key capture, sound packs, low-latency playback, onboarding, permissions, and launch-at-login.

## Getting started

1. Install the generator dependency with `gem install xcodeproj -v 1.27.0`. Regenerate the Xcode project (required after adding or removing Swift files):
   ```bash
   ruby ./script/generate_xcodeproj.rb
   ```
2. Build and run the direct target:
   ```bash
   ./script/build_and_run.sh
   ```
3. Preview sounds locally. For cross-app tests use a team-signed release build. The default unsigned debug build shows a development warning. See [support](docs/support.md).

Optional: stream unified logs while developing:

```bash
./script/build_and_run.sh --telemetry
```

## Documentation

Developer-facing docs live in [`docs/`](docs/README.md):

- [`docs/developer-guide.md`](docs/developer-guide.md) covers project generation, targets, local debugging, permissions, and tests.
- [`docs/customization.md`](docs/customization.md) covers sound packs, settings, channel-specific behavior, and privacy boundaries.
- Existing release docs remain in [`docs/release.md`](docs/release.md) and [`docs/app-store-validation.md`](docs/app-store-validation.md).

## High-level architecture

The app shells are thin SwiftUI `MenuBarExtra` wrappers. All product logic runs in `ClackinatorCoordinator`, which wires input, audio, permissions, and UI together.

```mermaid
flowchart TB
    subgraph Apps["App targets"]
        Direct["ClackinatorDirect<br/>channel: .direct"]
        AppStore["ClackinatorAppStore<br/>channel: .appStore"]
    end

    subgraph Shell["App shell"]
        Delegate["NSApplicationDelegate"]
        MenuBar["MenuBarExtra + MenuBarContentView"]
        Settings["SettingsWindowController"]
    end

    subgraph Core["ClackinatorCore"]
        Coord["ClackinatorCoordinator"]
        Input["Keyboard event sources"]
        Audio["AudioPlaybackEngine"]
        Catalog["SoundPackCatalog"]
        Perm["KeyboardPermissionManager"]
        Login["LaunchAtLoginManager"]
    end

    Direct --> Delegate
    AppStore --> Delegate
    Delegate --> Coord
    MenuBar --> Coord
    Settings --> Coord
    Coord --> Input
    Coord --> Audio
    Coord --> Catalog
    Coord --> Perm
    Coord --> Login
    Catalog --> Audio
```

## Runtime: from keystroke to sound

The engine starts on demand, drops busy repeats, and interrupts the voice nearest completion under saturation. After an output configuration change it discards stale players. Failed starts are visible in the UI and retry on a subsequent event after one second. The graph is released after 15–30 seconds of inactivity.

When typing sounds are enabled and a key event arrives, the coordinator forwards it to the audio engine. The engine classifies the key, picks a sample for the active pack and phase (down/up), and schedules playback on one of several pooled `AVAudioPlayerNode` instances.

```mermaid
flowchart TD
    Start([User types a key]) --> Enabled{isEnabled?}
    Enabled -->|no| End([No sound])
    Enabled -->|yes| Capture["KeyboardEventSource<br/>global + local monitors or event tap"]
    Capture --> Translate["Translate to KeyEvent<br/>keyCode, phase, isRepeat, modifiers"]
    Translate --> Handler["ClackinatorCoordinator.handleKeyEvent"]
    Handler --> Play["AudioPlaybackEngine.play"]
    Play --> Classify["KeyClassifier → KeyClass<br/>standard, space, return, delete, …"]
    Classify --> Sample["SoundPack.randomBuffer<br/>for key class + phase"]
    Sample --> Pool["Pick AVAudioPlayerNode slot<br/>skip repeats when pool is busy"]
    Pool --> Schedule["scheduleBuffer + play<br/>volume = masterVolume × pack.gain"]
    Schedule --> End2([Sound heard])
```

## Keyboard capture backends

Both channels prefer a listen-only Quartz event tap after Input Monitoring is granted. AppKit monitors are the fallback if tap creation fails. Registration alone does not prove sound delivery. Reconnect, press Tab in another app and return to check whether Clackinator received background input. This check keeps one Boolean in memory until the listener restarts. Preview does not change it.

```mermaid
flowchart TD
    Factory([KeyboardEventSourceFactory.make]) --> Perm{Input Monitoring allowed?}
    Perm -->|no| Local[Local events only]
    Perm -->|yes| Tap{Listen-only event tap started?}
    Tap -->|yes| UseTap[Use Quartz event tap]
    Tap -->|no| Monitor[Try global and local AppKit monitors]
```

The app checks permission at startup, on activation, after a workspace wake and periodically while enabled. If a request leaves access unavailable, Clackinator opens the Input Monitoring pane and explains how to enable the correct copy. The app checks again before installing a global listener.

## Sound packs

The five built-in packs are synthesized locally. Burst and Workbench retain their original selection IDs and use new synthesized sounds. Custom packs slice the first ten seconds of a local audio file. See [customization](docs/customization.md).

```mermaid
flowchart LR
    subgraph BuiltIn["Built-in packs"]
        Synth["SoundSynthesizer<br/>Linear, Tactile, Clicky, Burst, Workbench"]
        end

    subgraph Custom["Custom packs"]
        Import["NSOpenPanel<br/>mp3, m4a, wav, aiff"]
        Store["CustomSoundPackStore<br/>~/Library/Application Support/..."]
        Slice["SampledSoundPackRenderer<br/>transient detection + buffers"]
    end

    Library["SoundPackLibrary.all"] --> Catalog["SoundPackCatalog"]
    Synth --> Library
    Import --> Store --> Slice --> Catalog
    Catalog --> Engine["AudioPlaybackEngine<br/>replacePacks / activatePack"]
```

Each `SoundPack` holds `AVAudioPCMBuffer` groups keyed by `(KeyClass, KeyPhase)`. At playback time, the engine requests a random buffer for the classified key; missing classes fall back to `.standard`.

| Pack ID | Source | Character |
|---------|--------|-----------|
| `linear` | Synthesis | Soft, low-resonance taps |
| `tactile` | Synthesis | Mid bump, woody click |
| `clicky` | Synthesis | Bright, short decay |
| `burst` | Synthesis | Fast, dry snaps |
| `workbench` | Synthesis | Deep wooden resonance |
| *(custom)* | User import | Sliced from one audio file |

## Coordinator and settings

`ClackinatorCoordinator` is the central `@MainActor` `ObservableObject`. It persists preferences to `UserDefaults`, drives the menu bar UI, and owns the keyboard source lifecycle.

```mermaid
stateDiagram-v2
    [*] --> Idle: init + load UserDefaults
    Idle --> Listening: start() → restartKeyboardEventSource
    Listening --> Listening: permission / wake / enable changes
    Listening --> SettingsOpen: presentSettings()
    SettingsOpen --> Listening: close window
    Listening --> [*]: shutdown() stops event source
```

| UserDefaults key | Purpose |
|------------------|---------|
| `isEnabled` | Master on/off for typing sounds |
| `selectedSoundPackID` | Active pack |
| `masterVolume` | 0…1 gain multiplier |
| `launchAtLoginEnabled` | `SMAppService.mainApp` registration |
| `hasCompletedOnboarding` | First-run settings prompt |
| `hasRequestedKeyboardPermission` | Distinguishes unknown vs denied permission |

On first launch, if onboarding is incomplete, settings open automatically after a short delay.

## Xcode project layout

`Clackinator.xcodeproj` is **generated** by `script/generate_xcodeproj.rb` (not hand-edited). CI fails if regeneration produces a diff—always commit the updated project after file changes.

```mermaid
flowchart TB
    subgraph Targets
        CoreFW["ClackinatorCore.framework"]
        DirectApp["ClackinatorDirect.app"]
        StoreApp["ClackinatorAppStore.app"]
        Tests["ClackinatorCoreTests.xctest"]
    end

    DirectApp --> CoreFW
    StoreApp --> CoreFW
    Tests --> CoreFW

    subgraph Folders
        AppDir["App/Direct, App/AppStore"]
        CoreDir["Core/App, Audio, Input, Models, Support, UI"]
        ConfigDir["Config/*.plist, entitlements"]
        TestDir["Tests/ClackinatorCoreTests"]
    end

    CoreFW --- CoreDir
    DirectApp --- AppDir
    StoreApp --- AppDir
```

| Path | Contents |
|------|----------|
| `App/Direct/` | `ClackinatorDirectApp`, `DirectAppDelegate` |
| `App/AppStore/` | `ClackinatorAppStoreApp`, `AppStoreAppDelegate` |
| `Core/App/` | `ClackinatorCoordinator`, `SettingsWindowController` |
| `Core/Audio/` | Playback, packs, synthesis, imported audio renderer |
| `Core/Input/` | Event tap, monitors, classifier, factory |
| `Core/Models/` | `KeyEvent`, `KeyClass`, `AppChannel` |
| `Core/Support/` | Permissions, logging, launch-at-login |
| `Core/UI/` | Menu bar and settings SwiftUI views |
| `Tests/ClackinatorCoreTests/` | Unit tests for coordinator, audio, classifier, custom packs |
| `Config/` | Per-target Info.plist and App Store entitlements |
| `script/` | Project generation, local build, release packaging, Homebrew cask template |
| `Homebrew/Casks/` | ERB template for `clackinator.rb` |
| `.github/workflows/` | CI and manual direct-release workflow |
| `docs/` | [Release guide](docs/release.md), [App Store validation gate](docs/app-store-validation.md) |

**Deployment target:** macOS 14.0 · **Swift:** 5.0 with minimal strict concurrency

## CI and release automation

```mermaid
flowchart TD
    subgraph CI["CI workflow (push/PR)"]
        Checkout --> Gen["generate_xcodeproj.rb"]
        Gen --> Diff["git diff --exit-code"]
        Diff --> TestDirect["xcodebuild test<br/>ClackinatorDirect"]
        TestDirect --> BuildStore["xcodebuild build<br/>ClackinatorAppStore"]
    end

    BuildStore --> Channels["Verify updater isolation"]
```

| Workflow | Trigger | What it does |
|----------|---------|--------------|
| [`.github/workflows/ci.yml`](.github/workflows/ci.yml) | Push to `main`, all PRs | Regenerate project, verify commit is clean, test Direct, build App Store (unsigned) |
| [`.github/workflows/direct-release.yml`](.github/workflows/direct-release.yml) | Manual | Verify the published appcast and DMG without write access |

Local direct release steps are documented in [docs/release.md](docs/release.md). App Store sandbox validation is in [docs/app-store-validation.md](docs/app-store-validation.md).

## Local development scripts

| Script | Purpose |
|--------|---------|
| `script/generate_xcodeproj.rb` | Rebuild `Clackinator.xcodeproj` from filesystem layout |
| `script/build_and_run.sh` | Build Debug `ClackinatorDirect`, open app (`--debug`, `--logs`, `--telemetry`) |
| `script/package_direct_release.sh <version> <previous-build>` | Sign, notarize and verify a local DMG and appcast |
| `script/render_homebrew_cask.rb` | Fill `Homebrew/Casks/clackinator.rb.erb` for a tap |

## Logging

Structured logging uses `os.Logger` via `ClackinatorLogger` categories: `app`, `audio`, `input`, and `permissions`. Filter in Console.app or `./script/build_and_run.sh --telemetry`.

## Testing

Run unit tests through Xcode or CI:

```bash
xcodebuild \
  -project Clackinator.xcodeproj \
  -scheme ClackinatorDirect \
  -destination "platform=macOS" \
  CODE_SIGNING_ALLOWED=NO \
  test
```

Tests cover the coordinator, sound pack library/catalog, key classification, sampled renderer behavior, and custom pack storage—without requiring real global keyboard access in most cases.

## Further reading

- [docs/release.md](docs/release.md) — local dev, Homebrew/direct release, App Store archive flow
- [docs/app-store-validation.md](docs/app-store-validation.md) — sandbox permission and cross-app typing checklist before MAS ship
