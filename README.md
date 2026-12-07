# MoonFocus

A native iOS (SwiftUI, iOS 17+) music app: Liquid Glass UI on iOS 26 with a material fallback below it, a real AVFoundation audio engine, and a provider abstraction so multiple legitimate music sources can plug in.

## Verification status — read first

Last full CI run: Codemagic build `6b166dfb` (commit `02aa9ff`, Xcode 26.2, iOS 26.2 simulator).

| Check | Result |
| --- | --- |
| MoonCore unit tests | 106 passed, 0 failed |
| Release device build (unsigned) and IPA | succeeded |
| UI tests (simulator) | 6 passed; 3 playback tests **skipped** (AVPlayer never leaves `unknown` on Codemagic simulators — environment limitation) |
| Audio playback on an iPhone | **Reported working by the project owner** after a manual test; the checklist in `docs/IPHONE_TEST_GUIDE.md` has not been recorded step by step, and nothing was verified by the automated tooling |
| iOS 17–25 appearance / fallback | not observed (no screenshots); no iOS 18-only API is used |
| Instruments / 60 fps measurements | not done |

Changes made after that run (app icon, import cleanup, lyrics cache — see `docs/RELEASE_AUDIT.md`) are not yet covered by a CI run until they are committed and built.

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
| Core logic (no UI) | `Packages/MoonCore` | Models, `MusicProvider` protocol + registry, Deezer and Audius providers, `PlayQueue`, `PlaybackController`, `LibraryStore`, `SearchModel`, lyrics (LRC parser + LRCLIB client), recommendations, stats, JSON persistence. Fully unit-tested. |
| Audio | `App/…/Audio` | `AVPlayerBackend` (AVPlayer streaming), `SystemAudio` (audio session, interruptions, route changes, Now Playing, remote commands). |
| Providers | `MoonCore/DeezerProvider`, `MoonCore/AudiusProvider`, `App/…/Providers/LocalFilesProvider` | Each declares `capabilities` and `limitationsSummary`; unsupported calls throw instead of faking data. |
| Design system | `App/…/DesignSystem` | Tokens, glass modifier, buttons, image pipeline (downsampling + caching), artwork palette. |
| Features | `App/…/Features` | Root/tab bar/mini player, Home, Explore, Search, Library, Detail pages, Player (queue, lyrics), Profile, Settings. |

## What is real

- **Playback**: AVPlayer streaming, queue (shuffle/repeat/play next/reorder/remove), interruption + headphone-unplug handling, Lock Screen / Control Center metadata and remote commands, background audio mode, playback restoration (paused at saved position). Expired signed stream URLs are re-resolved before playback.
- **Deezer** (public API, no login): search (tracks/artists/albums/playlists), charts, genres, new releases, album/artist/playlist pages, related artists.
- **Audius** (public API, no login): full-length streaming of songs that artists uploaded to Audius (mostly independent music, not major-label catalogues), search, trending, artist, album and playlist pages.
- **Themes**: Moon, Ocean, Plum, Forest, Ember (dark) and Paper (light), plus four accent colours, in Settings.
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
- Not tested with VoiceOver/Dynamic Type on a device; performance (60 fps) unmeasured. No privacy manifest (`PrivacyInfo.xcprivacy`) yet, which App Store submission would require; this project is sideloaded only.


## Phase 3 notes (verification & stabilisation)

- Artwork loading is cancellable and de-duplicated: one fetch per URL (shared across sizes), one decode per size,
  work is cancelled when the last view waiting on it disappears.
- 4 Hz playback-clock updates are isolated into small views (mini-player bar, scrubber, Home progress, lyric index)
  so they no longer re-render whole screens.
- First launch shows a discovery hero (play charting tracks, pick a genre, import files) built only from provider data.
- Audio session is activated when playback starts, re-applied after a media-services reset, and mid-playback
  item failures are reported.
- `docs/REAL_DEVICE_TEST_CHECKLIST.md` lists everything that needs a physical iPhone. Only basic playback has been reported working by the owner; the rest is unverified.
- CI: Codemagic runs MoonCore tests + unsigned device build, and the UI tests on the iOS 26 and iOS 18 simulators on every push to `claude/*`.
