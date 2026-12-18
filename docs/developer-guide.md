# Developer guide

## Prerequisites

- macOS
- Xcode with Swift toolchain
- Ruby for project generation scripts
- Input Monitoring permission when testing global key capture

## Project generation

`Clackinator.xcodeproj` is generated. Do not hand-edit it unless the generator cannot express the required change.

```bash
ruby ./script/generate_xcodeproj.rb
```

Run the generator after adding or removing Swift files, resources, tests, or targets.

## Build and run

Direct channel:

```bash
./script/build_and_run.sh
```

With log streaming:

```bash
./script/build_and_run.sh --telemetry
```

Both targets attempt a listen-only Quartz event tap after Input Monitoring is granted. AppKit monitors provide a fallback. Use the signed app for background checks. The unsigned debug app is for local preview and development.

The development script explicitly passes `--local-preview`. This mode disables global monitoring, permission prompts and login registration. Quit an existing copy first if you intend to preview a different build. Running `./script/build_and_run.sh --verify` starts the exact binary with `--verify` and exits before app startup. Never use a running copy as evidence that a new build passed.

## Targets

| Target | Purpose |
| --- | --- |
| `ClackinatorCore` | Shared app logic, input, audio, permissions, settings, and UI |
| `ClackinatorDirect` | Developer ID / direct distribution app |
| `ClackinatorAppStore` | Sandboxed App Store build path |
| `ClackinatorCoreTests` | Unit tests for shared core behavior |

## Runtime flow

1. Before SwiftUI starts, the earliest launched Direct or App Store process wins. Opening a second signed copy reopens Settings in the first. Only the primary process creates `ClackinatorCoordinator`.
2. Coordinator loads persisted settings from `UserDefaults`.
3. Coordinator selects a keyboard event source through `KeyboardEventSourceFactory`.
4. Key events are translated into `KeyEvent` values.
5. `KeyClassifier` maps events to key classes.
6. `AudioPlaybackEngine` picks a buffer from the active `SoundPack`.
7. A pooled player node schedules playback at the configured volume.

Keep UI code thin. Product behavior belongs in `Core/` so both distribution channels stay aligned.

## Keyboard permissions

Global capture depends on Input Monitoring. Permission state is managed through `KeyboardPermissionManager` and persisted through `hasRequestedKeyboardPermission` so the UI can distinguish first-run unknown state from a denied state.

When debugging capture issues:

- Confirm the app is listed under System Settings > Privacy & Security > Input Monitoring.
- Check the running build and Show in Finder location. Permissions for two copies with different signing identities are not interchangeable.
- Restart the app after granting access.
- Check whether the running build is using event tap or monitor fallback.

## Tests

Run tests from Xcode or through `xcodebuild` against the generated project. Unit tests currently cover coordinator behavior, sound-pack library behavior, sampled rendering, key classification, and custom sound-pack storage.

Focus new tests on pure core behavior. Avoid depending on system permissions or real keyboard events in unit tests.

### Single-instance checks

Run `python3 script/verify_instances.py` from the repository root in a logged-in Mac session. It briefly shows a QA menu label. The disposable apps use unique bundle identifiers and the production launch code. The fixture has no keyboard listener, updater or login manager. It tests clean launches, duplicate and mixed launches, six simultaneous copies, reopen delivery, preview restrictions and a replacement during shutdown. Only the child processes started by the test are stopped.

The default run checks ad hoc startup rejection and exercises election separately. With a local development identity, run `CLACK_PROBE_IDENTITY="Apple Development" python3 script/verify_instances.py` to test the signed entry point with and without App Sandbox. To check real login behavior, use a separate test account with the signed app. Enable launch at login, sign out and back in, then verify one icon, no unexpected Settings window, and Settings reopening from Finder.

## Release references

Use [release.md](release.md) for direct packaging and Homebrew cask flow. Use [app-store-validation.md](app-store-validation.md) for the App Store channel.

### Recovery checks

Install xcodeproj 1.27.0. Regeneration uses stable project identifiers. After regenerating twice, verify that the second pass changes nothing.

On a Mac with audio output, run the live mixer test along with the suite. It uses synthetic key events at low volume. No microphone, permission grant or text input is needed.

```sh
TEST_RUNNER_CLACK_LIVE_AUDIO=1 xcodebuild -project Clackinator.xcodeproj \
  -scheme ClackinatorDirect -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

The test stops the real engine, invokes the normal playback path, simulates the configuration-change notification, saturates the pool with 100 presses and checks each built-in sound on a fresh mixer for nonzero samples. Another test posts the workspace wake notification and simulates permission changes. These checks complement the [signed Mac checklist](app-store-validation.md). Also try switching physical outputs during playback, resuming after actual sleep, and quitting while a preview is playing.
