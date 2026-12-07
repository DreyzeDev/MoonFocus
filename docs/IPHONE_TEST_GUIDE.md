# MoonFocus: test guide for a physical iPhone

**Status of the build under test:** commit `02aa9ff` on `claude/ios-music-streaming-app-oj8h77`
(Codemagic build `6b166dfb`). In CI it passed 106 MoonCore unit tests, the unsigned Release device build and
6 UI tests; **3 playback UI tests were skipped** because AVPlayer never leaves `unknown` on Codemagic simulators.
**Audio playback has not been verified on any device with this code.** Nothing below is a result: each step is a
check you perform, and it only counts once you have seen it on the phone.

Record for every run: iPhone model, iOS version, commit SHA, Wi-Fi or cellular, pass/fail per step.

## 0. Install the unsigned IPA

The IPA is unsigned, so it must be re-signed with your Apple ID.

**Sideloadly (Windows/macOS):**
1. Connect the iPhone by cable, tap "Trust This Computer".
2. Drag `MoonFocus-unsigned.ipa` into Sideloadly, choose the device, enter your Apple ID, press Start.
3. On the phone: Settings → General → VPN & Device Management → your Apple ID → Trust.
4. iOS 16+: Settings → Privacy & Security → Developer Mode → On (the phone restarts).

**AltStore:** install AltServer on a computer, install AltStore on the phone, then in AltStore → My Apps → "+" and
pick the IPA.

*Expected:* the MoonFocus icon appears on the Home Screen.
*Error signs:* "Unable to install" / signing error (free accounts allow only 3 apps and expire after 7 days;
remove an old sideloaded app and retry); icon appears but "Untrusted Developer" on launch (trust step 3 missed);
no Developer Mode switch (connect to Sideloadly once, then re-check).

## 1. First launch

Open MoonFocus on Wi-Fi.
*Expected:* Home with "Start listening", Play/Shuffle buttons and genre chips; after a few seconds
"Trending now" fills with real tracks and artwork; tab bar at the bottom works.
*Error signs:* crash on launch; white/black screen over 5 s; Trending stays as grey placeholders for more than ~15 s
with Wi-Fi on; text cut off or overlapping.

## 2. Search and start a track

Search tab → type an artist or song (e.g. "Daft Punk") → tap a result.
*Expected:* results appear; tapping starts playback; mini player slides up with artwork, title, artist;
the play button briefly shows a spinner, then becomes **pause**; the thin progress bar moves; the full-length
catalogue tracks are 30-second previews and are labelled PREVIEW in the full player.
*Error signs:* nothing happens on tap; spinner for more than 20 s (should then turn into a retry arrow, see step 7);
button stuck on play with no sound; progress bar never moves.

## 3. Sound and basic controls

Turn the volume up. Open the full player (tap the mini player).
*Expected:* you hear audio from the speaker (or headphones); the large play button shows **pause**; elapsed time
counts up and remaining time counts down; the volume slider and hardware volume buttons change loudness.
*Error signs:* progress runs but there is no sound (check the silent switch does not matter for playback, check
route/AirPlay icon); sound stutters repeatedly; time stays at 0:00.

Scrubber: drag it to the middle and release.
*Expected:* audio jumps there and continues. *Error signs:* snaps back, freezes, or restarts the track.

## 4. Pause, resume, next, previous

Pause, wait 5 s, play; tap Next, then Previous (within 3 s of the start goes to the previous track, later it
restarts the current one).
*Expected:* each action responds immediately; metadata and artwork change; no two tracks overlap.
*Error signs:* delay over ~2 s; wrong track highlighted in the Queue page; resume restarts from 0:00 instead of
where you paused.

Tap Play twice quickly while a track is loading.
*Expected:* playback still starts (a second tap must not cancel it).

## 5. Lock screen and background playback

Play a track, press the side button to lock.
*Expected:* audio continues; the lock screen shows title, artist, artwork and a moving progress bar; its
play/pause, next and previous buttons work; the scrubber seeks.
Then press Home / open another app for about a minute (use Repeat One so a 30 s preview does not end), then return.
*Expected:* sound continued without gaps; the app shows the correct state.
*Error signs:* audio stops when the screen locks or the app goes to background; lock-screen widget missing or
stale; buttons there have no effect.

Full-length check: import an MP3/M4A through Library/Home "Import your own files" and play it locked for 5+ minutes.
*Expected:* keeps playing and advances through the queue in the background.

## 6. Interruptions

Play, then receive a call or start a voice memo / another audio app, then end it.
*Expected:* playback pauses on interruption; resumes on its own only if the system says it should.
*Error signs:* audio keeps playing over a call, or the app shows "playing" while silent.

## 7. Error state and Retry

Reproduce by turning on Airplane Mode **before** tapping a track that is not cached (a search result you have not
played), or by starting a track and switching Wi-Fi/cellular off immediately.
*Expected:* the spinner stops by itself within about 20 s (sooner if the system reports an error);
the mini player shows "Couldn't play · tap to retry" with a circular-arrow button; the full player shows the
same arrow on the big button plus a warning line. No endless spinner, UI stays responsive.
Turn the network back on and tap the arrow.
*Expected:* it loads again and plays; the error line disappears.
*Error signs:* spinner longer than ~25 s; tapping retry does nothing; the app freezes or crashes; the next track
starts by itself over and over (queues may skip a few unavailable tracks, then must stop with the error).

## 8. Network loss during playback

Play a preview with Repeat One, then enable Airplane Mode mid-track.
*Expected:* the already-buffered audio may keep playing for a moment; if the track ends or stalls, a buffering
spinner or the retry state appears; the app stays responsive. Re-enable the network: playback resumes or Retry
works.
*Error signs:* UI frozen; permanent spinner after the network returns and you tap play; crash.
Known behaviour: while playing, a stalled buffer waits for the network without a time limit (the 20 s timeout
applies only to starting a track).

## 9. Lyrics and queue (quick look)

Full player → Lyrics: text appears and is readable; preview tracks show it without highlighting; full-length
imported files with synced lyrics highlight the current line, manual scrolling pauses auto-follow and the
"Current line" button brings it back. Queue: reorder, remove, tap a row to jump.
*Error signs:* white text unreadable on light artwork; auto-scroll fighting your finger.

## Reporting

Send: step number, what you saw, iPhone/iOS, SHA `02aa9ff`, and a screen recording if possible. Unticked steps stay
"unverified".
