# Screenshots

Captured by `testVisualTour` on the Codemagic **iOS 26.2 simulator** (Xcode 26.2), build `6b165686`, code commit `7eb1c11`.
Simulator images only; not a physical device, and iOS 17–25 fallback visuals were not captured.

Known state limits of these images:
- Player, Lyrics and Queue (`t12`–`t14`), the mini player and the album-playing shot show the **loading** state:
  on Codemagic simulators AVPlayer never leaves `unknown` (even for a local WAV). After 20 s the app now moves to
  `failed` with a retry button (covered by a unit test), but the tour captures earlier than that.
- Lyrics show unsynced text with the "30-second preview" note (preview tracks are not time-synced); the
  highlighted current-line state could not be captured without real playback.
- Library/Profile are empty because the UI-test data directory is fresh (not fake data).
