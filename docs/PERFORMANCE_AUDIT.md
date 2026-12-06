# Performance & UI audit (Phase 4)

Method: code audit plus simulator UI tests with `XCTHitchMetric` / CPU / memory (informational). **No Instruments
profiling and no physical-device measurement has been done**; simulator numbers are not device numbers. Each item
below is a cause found in the code, not a cosmetic change.

| # | Finding (cause) | Fix |
|---|---|---|
| 1 | Player background: two full-screen circles with 90–100 pt blur, looping 9 s animation and `drawingGroup()` - re-rasterised every frame while the player was open | Static gradients (linear + radial), no blur, no repeating animation, no offscreen pass |
| 2 | `persist()` encoded the whole library (up to 1000 history entries) and wrote it atomically **on the main thread** on every change, including every track start | `LibraryStore.PersistenceMode.debounced`: coalesced, written on a background queue; `flush()` on leaving the foreground. Covered by two new unit tests |
| 3 | 4 Hz playback clock invalidated whole screens (mini player, full player, Home, lyrics list) | Clock readers isolated in tiny views (mini progress bar, scrubber, Home progress, lyric-index probe); controller ignores unchanged values |
| 4 | Artwork requests were never cancelled and were duplicated per size | Ref-counted, cancellable fetch + decode flights (`ImageLoader`) |
| 5 | Drop shadows on every media card (offscreen pass per card in shelves) | Removed |
| 6 | Glass applied to content cards, hero, chips, rows (each a live blur) | Glass limited to floating chrome: tab bar, mini player, player controls, search field, toast; grouped in `GlassEffectContainer` on iOS 26. Content uses flat opaque surfaces |
| 7 | Layout jump when shelves load (small spinner replaced by a tall shelf) | `ShelfSkeleton` with the same footprint |
| 8 | Lyrics: per-line `scaleEffect` and whole-list re-render on every tick | Opacity-only line states; active line computed in a probe that writes only when the line changes |
| 9 | Palette task could run for an obsolete track | Cancelled when the track changes |

Not done / open: no render-count instrumentation, no leak run (Instruments Leaks), no scroll-hitch numbers on a device.
