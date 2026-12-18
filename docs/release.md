# Release Notes

## Local development

1. Regenerate the project after adding or removing Swift files:
   `ruby ./script/generate_xcodeproj.rb`
2. Build and run the direct target locally:
   `./script/build_and_run.sh`
3. Stream app logs:
   `./script/build_and_run.sh --telemetry`

## Direct releases

The direct target pins Sparkle 2.11.0. Only the elected primary process starts it. Checks are opt-in and downloads require user action. The original v1.0 release (build 2) has no updater and needs one manual installation. Never publish an older build as latest to roll back. Ship a corrected build with a higher number.

### Signing Mac

Use a Developer ID Application certificate and a notarytool Keychain profile. The Sparkle Ed25519 private key stays in the login Keychain under account `com.clackinator.direct`. Only its public key belongs in the Direct Info.plist. Verify that key with the pinned Sparkle `bin/generate_keys --account com.clackinator.direct -p`. A missing key requires recovery from secure backup. Generating a replacement would break installed clients. See [Sparkle signing guidance](https://sparkle-project.org/documentation/).

1. Check all previously allocated builds and GitHub tags. Raise the direct marketing version and build in `script/generate_xcodeproj.rb`, regenerate and review the diff. Keep the package resolution file pinned.
2. Run CI tests and inspect both products with `script/check_update_channels.sh APP direct` and `script/check_update_channels.sh APP appstore`.
3. Set `DEVELOPER_ID_APPLICATION` to the signing identity and `NOTARY_KEYCHAIN_PROFILE` to the Keychain profile name. Run `./script/package_direct_release.sh 1.0 5` for version 1.0 build 6 following internal build 5. The script creates a fresh candidate under `build/`, signs nested helpers first, notarizes and staples both app and disk image, validates the mounted copy, then generates and verifies a signed single-item appcast. Keep the JSON receipts and symbols privately.
4. Before release, use a disposable older Sparkle-enabled copy with the same identifier and key. Serve a separately signed test feed pointing at the exact candidate DMG over loopback. Verify a bad signature fails, the valid update installs, and a second check offers no downgrade. Never upload the test feed.

### After QA and release approval

Create a draft GitHub release for the exact tested commit with a fresh tag of the form `vVERSION-build.BUILD`, such as `v1.0-build.6`. Keep previous tags and assets intact. Sparkle orders updates by the increasing CFBundleVersion even when the marketing version stays the same. Attach all three files in the candidate export directory together. Preserve their names and bytes. Confirm the assets before publishing as the latest stable release. Every latest release must include `appcast.xml` because clients use [the latest feed](https://github.com/reuben-roy/Clackinator/releases/latest/download/appcast.xml). The enclosure URL must use the immutable version tag. Never publish a source-only or App Store release as latest.

Run the read-only **Verify published direct release** workflow with the published version and build. It downloads the public feed and DMG and checks both signatures against the committed public key. Validate the checksum and try an installed update on a test Mac. For Homebrew, render the cask with `./script/render_homebrew_cask.rb VERSION BUILD DMG_SHA256 reuben-roy Clackinator build/clackinator.rb`.

## App Store release flow

1. Open the generated Xcode project and select the `ClackinatorAppStore` target.
2. Set the appropriate team, provisioning, and archive signing settings.
3. Run the validation gate from [docs/app-store-validation.md](app-store-validation.md).
4. Archive the target, upload it to App Store Connect, and include reviewer notes that explain the keyboard-listening permission flow.
