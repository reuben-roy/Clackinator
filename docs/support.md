# Clackinator support

Open the keyboard icon in the Mac menu bar. Select a sound, enable keyboard sounds, raise the volume and press **Preview**. The app runs in the menu bar even after you close Settings.

- **Preview is silent** — Check the Mac’s output device, mute switch and volume. Try Linear, click **Reconnect**, then preview again.
- **Preview works but Chrome or another app is silent** — Preview tests the audio output only. Open Clackinator Settings and check the build under Keyboard Access. Choose **Show in Finder** to identify the running copy. If you see a development warning, quit that copy and open the signed app from Applications.
- **No permission prompt** — Choose **Request Access** or **Open Input Monitoring**. In System Settings → Privacy & Security → Input Monitoring, enable the correct copy of Clackinator. If it is missing, use **+** to add it. Follow any macOS prompt to quit and reopen that same copy.
- **Check background input** — Click **Reconnect**, switch to a blank Chrome tab and press Tab. Return to Clackinator and look for “Background input received.” “Sound scheduled” means playback was queued. If it stays silent, check your output. “Audio unavailable” means playback could not start. If it still says it is waiting, close any secure input fields and check the app copy and permission again.
- **A custom pack sounds wrong** — Use a short MP3, M4A, WAV or AIFF with distinct taps in the first 10 seconds. Delete the pack and import a cleaner clip.
- **Launch at login** — Check System Settings → General → Login Items & Extensions if macOS needs approval.

[Report an issue](https://github.com/reuben-roy/Clackinator/issues/new) with the macOS version, app version, selected pack, audio device type and whether Preview works. Issues are public. Do not include typed text, private recordings, passwords or personal data.

[Privacy policy](privacy.md)
