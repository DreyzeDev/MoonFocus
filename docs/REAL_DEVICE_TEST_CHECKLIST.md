# Real-device test checklist (physical iPhone)

> A step-by-step version with expected results and failure signs is in [IPHONE_TEST_GUIDE.md](IPHONE_TEST_GUIDE.md).

None of these can be verified in the Simulator or in CI. Until someone ticks a box on a real device, the
feature is **unverified**. Record iOS version, device model and build (commit SHA) next to each result.

Setup: install the build, play any chart track (30 s preview) or an imported full-length file. For
background tests use an imported file or loop the preview with Repeat One so the track does not end mid-test.

## Lock Screen and Control Center
- [ ] Start playback, lock the phone: title, artist, artwork and a moving progress bar appear.
- [ ] Lock Screen play/pause, next, previous work; the app's mini player reflects the change on unlock.
- [ ] Drag the Lock Screen scrubber: playback seeks, elapsed time stays in sync afterwards.
- [ ] Control Center now-playing tile shows the same info and controls.
- [ ] Skip ±15 s (where the surface offers it) works.
- [ ] Pause for >1 min with the screen locked, then resume from the Lock Screen: works, no stale metadata.
- [ ] Change track from the app while locked-screen metadata is showing: title and artwork update (artwork may lag briefly).

## Background audio
- [ ] Playing, press Home / switch app: audio continues without a gap.
- [ ] Leave the app in the background for 10+ min of continuous playback of a full-length file: still playing.
- [ ] Queue advance happens in the background (use a short queue): next track starts with no user action.
- [ ] Force-quit while playing: audio stops, Lock Screen widget disappears. Relaunch: the previous queue is restored **paused**.
- [ ] Opening MoonFocus does **not** pause other apps' audio until you press play (session is activated lazily).

## Headphones (wired or USB-C)
- [ ] Unplug while playing: playback pauses (does not blast from the speaker).
- [ ] Plug in while paused: nothing starts by itself.

## Bluetooth
- [ ] Connect while playing: audio moves to the device, no restart of the track.
- [ ] Disconnect / walk out of range while playing: playback pauses.
- [ ] Headset buttons: play/pause, next, previous.
- [ ] Car/Bluetooth now-playing display shows title/artist/artwork where supported.

## Incoming calls, Siri and other interruptions
- [ ] Incoming call (let it ring, decline): playback pauses at ring start; after the call ends it resumes only if the system says it should.
- [ ] Answer the call, hang up: no unexpected auto-resume when iOS does not request it.
- [ ] "Hey Siri, what time is it" (and a longer Siri request): music pauses/ducks, then resumes afterwards.
- [ ] Alarm / timer going off, then dismissed: music handles it as above.
- [ ] Start a video in another app while paused: MoonFocus does not auto-resume afterwards.
- [ ] FaceTime / WhatsApp call ringing: same expectations as a phone call.

## AirPlay
- [ ] Route to an AirPlay speaker/TV from the player's route button and from Control Center: audio switches.
- [ ] Skip, pause, seek while on AirPlay: all respond.
- [ ] Leave AirPlay (switch back to iPhone): playback pauses or continues on the phone speaker as iOS decides; no crash, UI state matches.

## Other
- [ ] Hardware volume buttons change volume; the in-app volume slider matches (invisible in Simulator).
- [ ] Airplane mode mid-preview: error toast, no stuck spinner; recover when back online.
- [ ] Low Power Mode, 20 min of scrolling + playback: no overheating, no dropped frames you can see.
- [ ] VoiceOver and Dynamic Type at the largest sizes: Home, player and queue remain usable.
- [ ] Memory: Xcode Instruments (Allocations) while scrolling Home/Explore for 2 min: footprint stays flat.
