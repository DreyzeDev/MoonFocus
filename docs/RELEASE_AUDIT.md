# Pre-release audit

Scope: whole repository at `1fd327b` (code `02aa9ff`). Method: code reading plus the CI results listed in the
README. Nothing here was run on a device by the tooling; "owner reported" means the project owner said so.

## Findings and what was done

| # | Finding | Severity | Action |
| --- | --- | --- | --- |
| 1 | No app icon: the asset catalog did not exist, the app would show the default blank icon | real, cosmetic | Added `Assets.xcassets/AppIcon` (single 1024 px universal icon) and `ASSETCATALOG_COMPILER_APPICON_NAME` in `project.yml` |
| 2 | Importing a file that copies but then fails to load (e.g. unsupported/corrupt audio) left an orphaned copy in the sandbox | real, disk leak | `LocalFilesProvider.importOne` now removes the copy on any failure after the copy |
| 3 | Reopening the Lyrics page re-requested LRCLIB every time (model is recreated per open) | real, repeated request | Definite lyric answers cached in memory (max 30, errors never cached) |
| 4 | Retry/timeouts, double-tap on Play, late "ready" after timeout | fixed earlier (`02aa9ff`), covered by unit tests | none now |

## Checked, no change needed

- Concurrency: tasks capture `self` weakly (search, library write, watchdog, artwork); the library debounced write
  has `flush()` on leaving the foreground; stale search results cannot overwrite newer ones (cancellation check
  before assignment); image loader flights are reference counted and cancelled with their last waiter.
- Memory: image cache is cost-limited (80 MB), URL cache 24 MB memory / 300 MB disk; AVPlayer observers are
  removed per item; no timers or repeating animations.
- View updates: 4 Hz playback time is read only by the scrubber, mini progress bar, Home progress and lyric
  index probe; other player views read state that changes rarely.
- iOS 17 compatibility: no iOS 18+ SwiftUI API is used; Liquid Glass is behind `#if compiler(>=6.2)` and
  `#available(iOS 26.0, *)` with a material fallback.
- Configuration: bundle id `dev.moonfocus.app`, version 0.1.0 (1), iPhone only, portrait, dark, background mode
  `audio`, photo-library usage string present, `ITSAppUsesNonExemptEncryption` false, deployment target 17.0.
- Network: Deezer and LRCLIB requests have 20 s / 15 s timeouts; failures surface as error states with retry.

## Known limitations (not changed)

- UI tests use launch arguments (`-UITesting`, `-UITestTone`) and extra diagnostics that also exist in the Release
  binary; they only activate when those arguments are passed, which cannot happen on a normal install.
- Removing an imported file that is in the queue leaves a dangling queue entry; playing it fails cleanly and the
  queue skips it.
- Repeat One reloads the track at the end instead of seeking to 0 (small gap, one extra resolve).
- A stalled buffer during playback waits for the network with no time limit (the 20 s timeout is for starting).
- Image failures are not remembered, so a broken artwork URL is retried when it scrolls into view again.
- No privacy manifest, no VoiceOver/Dynamic Type pass on a device, no Instruments profiling, no iOS 17–25
  visual check, no signed build or App Store metadata. Not suitable for store submission as is.
