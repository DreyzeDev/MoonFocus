# MoonFocus

A native iOS (SwiftUI, iOS 17+) music app: Liquid Glass UI on iOS 26 with a material fallback below it, a real AVFoundation audio engine, and a provider abstraction so multiple legitimate music sources can plug in.

## ⚠️ Verification status — read first

This code was written in a Linux sandbox with **no Swift toolchain or Xcode**. It has been:

- ✅ parsed with a Swift grammar (no syntax errors in any file)
- ❌ **not compiled**, **not unit-tested**, **not run on a simulator or device**

Expect a first round of compiler fixes. CI (`.github/workflows/ci.yml`) runs `swift test` on the core package and an `xcodebuild` simulator build on macOS; that is the first real verification.

## Build

```sh
brew install xcodegen
xcodegen generate            # creates MoonFocus.xcodeproj from project.yml
open MoonFocus.xcodeproj     # set your signing team, run on iPhone
cd Packages/MoonCore && swift test
```

Liquid Glass (`glassEffect`) is compiled only with Xcode 26+ (`#if compiler(>=6.2)`) and used only on iOS 26+; otherwise a material-based fallback is used.

## Architecture

| Layer | Where | Notes |
|---|---|---|
| Core logic (no UI) | `Packages/MoonCore` | Models, `MusicProvider` protocol + registry, Deezer provider, `PlayQueue`, `PlaybackController`, `LibraryStore`, `SearchModel`, lyrics (LRC parser + LRCLIB client), recommendations, stats, JSON persistence. Fully unit-tested. |
| Audio | `App/…/Audio` | `AVPlayerBackend` (AVPlayer streaming), `SystemAudio` (audio session, interruptions, route changes, Now Playing, remote commands). |
| Providers | `MoonCore/DeezerProvider`, `App/…/Providers/LocalFilesProvider` | Each declares `capabilities` and `limitationsSummary`; unsupported calls throw instead of faking data. |
| Design system | `App/…/DesignSystem` | Tokens, glass modifier, buttons, image pipeline (downsampling + caching), artwork palette. |
| Features | `App/…/Features` | Root/tab bar/mini player, Home, Explore, Search, Library, Detail pages, Player (queue, lyrics), Profile, Settings. |

## What is real

- **Playback**: AVPlayer streaming, queue (shuffle/repeat/play next/reorder/remove), interruption + headphone-unplug handling, Lock Screen / Control Center metadata and remote commands, background audio mode, playback restoration (paused at saved position). Expired signed stream URLs are re-resolved before playback.
- **Deezer** (public API, no login): search (tracks/artists/albums/playlists), charts, genres, new releases, album/artist/playlist pages, related artists.
- **My Files**: import audio you own; plays in full and offline.
- **Library**: likes, saved albums, followed artists, playlists (create/rename/describe/reorder/remove/custom cover), history, stats, sort/filter. Persisted to JSON on device.
- **Search**: debounced, cancellable, history/suggestions.
- **Lyrics**: LRCLIB (open database). Synced lyrics only when the database has them; never generated.
- **Made for you**: mixes built from your most-played/liked artists via the provider's top-tracks and related-artist endpoints (no ML).

## Honest limitations

- **Deezer only exposes 30-second previews** to third-party apps. The UI labels this everywhere. Synced-lyric highlighting is disabled for previews because the clip is an excerpt of the song and wouldn't line up with timestamps.
- **Spotify**: no provider. Its API doesn't permit streaming audio in third-party apps.
- **Apple Music / MusicKit**: not implemented. Needs the MusicKit entitlement/developer token and a separate playback path (`ApplicationMusicPlayer`). The provider layer is ready for it.
- **SoundCloud**: not implemented. Needs an approved API application and OAuth. No credentials exist in this project.
- **No** crossfade or equalizer (needs an AVAudioEngine pipeline), accounts/sync backend, followers/public playlists, podcasts, track comments, user uploads, "independent artist" tagging, downloads of catalogue content, premium/subscription features. None are faked in the UI.
- **Artwork request cancellation**: image loads are de-duplicated and cached but not cancelled when a view disappears.
- No app icon yet; not tested with VoiceOver/Dynamic Type on a device; performance (60 fps) unmeasured.


## Phase 3 notes (verification & stabilisation)

- Artwork loading is cancellable and de-duplicated: one fetch per URL (shared across sizes), one decode per size,
  work is cancelled when the last view waiting on it disappears.
- 4 Hz playback-clock updates are isolated into small views (mini-player bar, scrubber, Home progress, lyric index)
  so they no longer re-render whole screens.
- First launch shows a discovery hero (play charting tracks, pick a genre, import files) built only from provider data.
- Audio session is activated when playback starts, re-applied after a media-services reset, and mid-playback
  item failures are reported.
- `docs/REAL_DEVICE_TEST_CHECKLIST.md` lists everything that needs a physical iPhone. **None of it is verified yet.**
- CI: Codemagic runs MoonCore tests + unsigned device build, and the UI tests on the iOS 26 and iOS 18 simulators on every push to `claude/*`.
