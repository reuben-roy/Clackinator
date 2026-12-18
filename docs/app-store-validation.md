# App Store Validation Gate

The App Store target is intentionally separate from the direct/Homebrew target.
Before shipping `ClackinatorAppStore`, validate these behaviors with a signed
sandboxed build on the latest public macOS release:

1. Install the `ClackinatorAppStore` target from Xcode or TestFlight-equivalent internal distribution.
2. Launch the app and confirm the onboarding window explains the keyboard-access flow.
3. Grant keyboard listening access when prompted.
4. Use dummy navigation keys in Chrome, TextEdit, Safari, Terminal and another sandboxed third-party app.
5. For each app, click Reconnect, switch away and press Tab. Verify both audible output and the background-input confirmation. Record which backend started. Verify Preview alone cannot trigger the confirmation.
6. Revoke access and quit fully before reopening the same signed copy. Confirm the local-only warning and that Open Input Monitoring remains available if macOS does not prompt again.
7. Re-enable access in System Settings and verify recovery without reinstalling.

If any of those steps fail, keep the App Store release delayed and ship the
direct/Homebrew channel first.
