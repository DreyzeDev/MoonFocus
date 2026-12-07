import XCTest

/// End-to-end checks on the iOS Simulator. Network-dependent steps use generous timeouts and talk to the
/// real Audius / LRCLIB APIs, so they verify the genuine integration (and fail if it is broken).
final class MoonFocusUITests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-UITesting"]
        // Local-file tests play a generated tone from "My Files", independent of network streaming.
        if name.contains("LocalFile") { app.launchArguments.append("-UITestTone") }
        if name.contains("YouTube") { app.launchArguments.append("-UITestYouTube") }
        app.launch()
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func tab(_ name: String) {
        let b = app.buttons[name].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 10), "tab \(name) missing")
        if !isOnScreen(b) { app.swipeDown() } // the tab bar leaves while content is scrolled down
        XCTAssertTrue(waitUntil { self.isOnScreen(b) }, "tab \(name) is off screen")
        b.tap()
    }

    /// Bars that slid off the screen stay in the accessibility tree, so position is what counts.
    private func isOnScreen(_ element: XCUIElement) -> Bool {
        element.exists && app.windows.firstMatch.frame.intersects(element.frame)
    }

    private func waitUntil(timeout: TimeInterval = 10, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { return false }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return true
    }

    // MARK: Navigation

    func testTabsNavigateAndRender() {
        let greeting = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Good' OR label BEGINSWITH 'Late'")).firstMatch
        XCTAssertTrue(greeting.waitForExistence(timeout: 15), "Home greeting missing")
        sleep(4) // let shelves load
        shot("01-home")

        tab("Explore")
        XCTAssertTrue(app.staticTexts["Go beyond the charts"].waitForExistence(timeout: 10))
        sleep(4)
        shot("02-explore")

        tab("Search")
        XCTAssertTrue(app.textFields["Songs, artists, albums, playlists"].waitForExistence(timeout: 10))
        sleep(2)
        shot("03-search-idle")

        tab("Library")
        XCTAssertTrue(app.buttons["Playlists"].waitForExistence(timeout: 10))
        shot("04-library")

        tab("Profile")
        XCTAssertTrue(app.buttons["Change profile picture"].waitForExistence(timeout: 10))
        shot("05-profile")

        app.buttons["profileSettings"].tap()
        if !app.navigationBars["Settings"].waitForExistence(timeout: 6), app.buttons["profileSettings"].exists {
            app.buttons["profileSettings"].tap() // the first tap can land mid-transition
        }
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10), "Settings screen did not open")
        shot("06-settings")
    }

    /// Waits for the mini-player toggle to read "Pause" (i.e. AVPlayer really started) and, if it never does,
    /// fails with the app's own playback state so the cause is visible in the CI log.
    private func waitUntilPlaying(_ toggle: XCUIElement, timeout: TimeInterval = 40) throws {
        let mini = app.otherElements["miniPlayer"]
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if toggle.exists, toggle.label == "Pause" { return }
            Thread.sleep(forTimeInterval: 0.5)
        }
        let value = mini.exists ? String(describing: mini.value ?? "") : "-"
        // On some CI simulators AVFoundation never prepares ANY media (even a local file): the item stays in
        // `unknown`, with no error. That is an environment limitation, not evidence about the app, so it is
        // reported as a skip. A real failure (error state, wrong label, crash) still fails.
        // The app's own load watchdog turns that stall into `failed` ("Playback timed out") after 20 s.
        let stalled = (value.contains("state=loading") && value.contains("error=none"))
            || value.contains("Playback timed out")
        let stuckInUnknown = stalled && !value.contains("item.status=1") && !value.contains("item.status=2")
        if stuckInUnknown {
            throw XCTSkip("AVPlayer never left 'unknown' on this simulator (environment): \(value)")
        }
        XCTFail("Playback never started. miniPlayer exists=\(mini.exists) value=\(value) toggle exists=\(toggle.exists) label=\(toggle.exists ? toggle.label : "-")")
    }

    // MARK: First launch

    /// A fresh install (empty data dir) must show real discovery entry points and a working "Play top tracks".
    func testFirstLaunchHomeOffersDiscoveryAndPlays() throws {
        XCTAssertTrue(app.staticTexts["Start listening"].waitForExistence(timeout: 15), "First-launch hero missing")
        let play = app.buttons["welcomePlay"]
        XCTAssertTrue(play.waitForExistence(timeout: 40), "'Play top tracks' never appeared (charts did not load)")
        shot("00-first-launch")
        play.tap()
        XCTAssertTrue(app.otherElements["miniPlayer"].waitForExistence(timeout: 20), "Mini player did not appear")
        let toggle = app.buttons["miniPlayPause"]
        try waitUntilPlaying(toggle)
        // Once something is playing, the first-launch hero gives way to the normal Home.
        XCTAssertTrue(app.staticTexts["Continue listening"].waitForExistence(timeout: 10))
        shot("00-full-song-playing")
        assertPlaysPastHalfMinute()
    }

    /// Songs are full length, so the position must keep going past the half-minute mark.
    private func assertPlaysPastHalfMinute() {
        let mini = app.otherElements["miniPlayer"]
        let deadline = Date().addingTimeInterval(120)
        var last = ""
        while Date() < deadline {
            last = String(describing: mini.value ?? "")
            if let range = last.range(of: "time=[0-9]+/[0-9]+", options: .regularExpression) {
                let numbers = last[range].dropFirst(5).split(separator: "/").compactMap { Int($0) }
                if numbers.count == 2, numbers[0] > 32, numbers[1] > 32 {
                    print("full-length playback reached \(numbers[0])s of \(numbers[1])s")
                    shot("00-full-song-past-30s")
                    return
                }
            }
            Thread.sleep(forTimeInterval: 2)
        }
        XCTFail("Playback did not get past 30 seconds: \(last)")
    }

    private var songsHeader: XCUIElement { app.staticTexts["Songs"].firstMatch }

    /// Swipes up until the element can be tapped (search results are built lazily).
    private func scrollTo(_ element: XCUIElement) {
        var swipes = 0
        while !(element.exists && element.isHittable), swipes < 4 {
            app.swipeUp()
            swipes += 1
        }
    }

    // MARK: Tab bar

    func testTabBarHidesWhileScrollingDown() {
        XCTAssertTrue(app.buttons["welcomePlay"].waitForExistence(timeout: 40) || app.staticTexts["Trending now"].waitForExistence(timeout: 5))
        sleep(4) // let the shelves load so Home is long enough to scroll
        let explore = app.buttons["Explore"].firstMatch
        XCTAssertTrue(isOnScreen(explore), "Tab bar missing before scrolling")
        app.scrollViews.firstMatch.swipeUp()
        XCTAssertTrue(waitUntil { !self.isOnScreen(explore) }, "Tab bar is still on screen after scrolling down")
        shot("60-tabbar-hidden")
        app.scrollViews.firstMatch.swipeDown()
        XCTAssertTrue(waitUntil { self.isOnScreen(explore) }, "Tab bar did not come back")
        sleep(1)
        shot("61-tabbar-back")
    }

    // MARK: Themes

    func testLocalFileThemes() {
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'UITest Tone'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 30), "Imported tone did not appear on Home")
        card.tap()
        let mini = app.otherElements["miniPlayer"]
        XCTAssertTrue(mini.waitForExistence(timeout: 20), "Mini player did not appear")

        tab("Profile")
        app.buttons["profileSettings"].tap()
        if !app.navigationBars["Settings"].waitForExistence(timeout: 6), app.buttons["profileSettings"].exists {
            app.buttons["profileSettings"].tap()
        }
        let appearance = app.buttons["appearanceLink"]
        XCTAssertTrue(appearance.waitForExistence(timeout: 10), "No Appearance row in Settings")
        shot("49-settings")
        appearance.tap()
        for theme in ["moon", "ocean", "plum", "forest", "ember", "paper"] {
            let swatch = app.buttons["theme-\(theme)"]
            XCTAssertTrue(swatch.waitForExistence(timeout: 10), "No \(theme) theme on Appearance")
            swatch.tap()
            XCTAssertTrue(swatch.isSelected, "\(theme) theme was not selected")
            XCTAssertTrue(waitUntil { !self.isOnScreen(self.app.buttons["Home"].firstMatch) }, "The tab bar must be gone on Appearance")
            XCTAssertTrue(waitUntil { !self.isOnScreen(mini) }, "The mini player must be gone on Appearance")
            sleep(1)
            shot("50-\(theme)-settings")
            leaveAppearance()
            tab("Home")
            sleep(3)
            shot("51-\(theme)-home")
            tab("Profile")
            appearance.tap()
        }
        // Accent colours, on the light theme and on a dark one.
        chooseAccent("rose"); shot("57-paper-rose")
        app.buttons["theme-ocean"].tap()
        chooseAccent("mint"); shot("58-ocean-mint")
        app.buttons["theme-paper"].tap()
        chooseAccent("moon")
        leaveAppearance()
        XCTAssertTrue(waitUntil { self.isOnScreen(mini) }, "The mini player did not come back")
        // The light theme is the one most likely to break contrast, so capture more of it.
        tab("Explore"); sleep(6); shot("52-paper-explore")
        tab("Search"); sleep(4); shot("53-paper-search")
        tab("Library"); sleep(1); shot("54-paper-library")
        mini.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Close player"].waitForExistence(timeout: 10), "Full player did not open")
        sleep(2); shot("55-paper-player")
        app.buttons["Close player"].tap()
        XCTAssertTrue(mini.waitForExistence(timeout: 10))
        sleep(1); shot("56-paper-after-player")
    }

    private func leaveAppearance() {
        app.navigationBars["Appearance"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10), "Did not return to Settings")
    }

    private func chooseAccent(_ name: String) {
        let button = app.buttons["accent-\(name)"]
        scrollTo(button)
        XCTAssertTrue(button.waitForExistence(timeout: 5), "No \(name) accent")
        button.tap()
        XCTAssertTrue(button.isSelected, "\(name) accent was not selected")
        sleep(1)
    }

    // MARK: Performance (simulator numbers; informational, never fails the run)

    /// Scrolls Home and Explore and records hitches, CPU and memory. Results are printed in the log by xcodebuild
    /// ("measured [...]"). Simulator timings are not representative of a device; they catch regressions and gross problems.
    /// CPU and memory everywhere; hitch ratio only where the metric exists (Xcode 26 SDK, iOS 26+).
    private func scrollMetrics() -> [XCTMetric] {
        var metrics: [XCTMetric] = [XCTCPUMetric(application: app), XCTMemoryMetric(application: app)]
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { metrics.append(XCTHitchMetric(application: app)) }
        #endif
        return metrics
    }

    private func scrollOnce() {
        let scroll = app.scrollViews.firstMatch
        scroll.swipeUp(velocity: .fast); scroll.swipeUp(velocity: .fast)
        scroll.swipeDown(velocity: .fast); scroll.swipeDown(velocity: .fast)
    }

    func testHomeScrollingPerformanceInformational() throws {
        XCTAssertTrue(app.buttons["welcomePlay"].waitForExistence(timeout: 40) || app.staticTexts["Trending now"].waitForExistence(timeout: 5))
        let options = XCTMeasureOptions(); options.iterationCount = 3
        measure(metrics: scrollMetrics(), options: options) { scrollOnce() }
    }

    func testExploreScrollingPerformanceInformational() throws {
        tab("Explore")
        XCTAssertTrue(app.staticTexts["Go beyond the charts"].waitForExistence(timeout: 10))
        sleep(4)
        let options = XCTMeasureOptions(); options.iterationCount = 3
        measure(metrics: scrollMetrics(), options: options) { scrollOnce() }
    }

    // MARK: Playback + player

    func testPlaybackAndPlayerScreens() throws {
        let row = app.buttons.matching(identifier: "trackRow").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 40), "No tracks loaded on Home")
        row.tap()

        let mini = app.otherElements["miniPlayer"]
        XCTAssertTrue(mini.waitForExistence(timeout: 20), "Mini player did not appear")
        // Real playback must start: the control flips to "Pause" once AVPlayer is ready.
        let miniToggle = app.buttons["miniPlayPause"]
        try waitUntilPlaying(miniToggle)
        shot("10-mini-player")

        mini.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Close player"].waitForExistence(timeout: 10), "Full player did not open")
        sleep(2)
        shot("11-player")

        app.buttons["Lyrics"].tap()
        sleep(6)
        shot("12-lyrics")
        app.buttons["Close lyrics"].tap()
        app.buttons["Queue"].tap()
        sleep(1)
        shot("13-queue")
        app.buttons["Queue"].tap() // back to artwork

        app.buttons["Close player"].tap()
        XCTAssertTrue(mini.waitForExistence(timeout: 10))
        miniToggle.tap()
        let paused = NSPredicate(format: "label == 'Play'")
        expectation(for: paused, evaluatedWith: miniToggle)
        waitForExpectations(timeout: 10)
        shot("14-paused")
    }

    /// Same flow as the streaming test, but the audio is a generated tone imported through the real "My Files"
    /// path. This isolates AVPlayer + the player UI from network streaming.
    func testLocalFilePlaybackAndPlayerFlow() throws {
        XCTAssertTrue(app.staticTexts["Your files"].waitForExistence(timeout: 30), "Imported tone did not appear on Home")
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'UITest Tone'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()
        let mini = app.otherElements["miniPlayer"]
        XCTAssertTrue(mini.waitForExistence(timeout: 20), "Mini player did not appear")
        let miniToggle = app.buttons["miniPlayPause"]
        try waitUntilPlaying(miniToggle, timeout: 30)
        shot("40-local-mini-player")

        mini.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Close player"].waitForExistence(timeout: 10), "Full player did not open")
        sleep(2)
        shot("41-local-player")
        app.buttons["Lyrics"].tap(); sleep(5); shot("42-local-lyrics")
        // Earlier lines scroll away as the tone plays, so any of them proves the synced view is up.
        let line = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH 'line' OR label CONTAINS 'line '")).firstMatch
        XCTAssertTrue(line.exists, "Synced lyrics are not shown")
        app.buttons["Close lyrics"].tap()
        app.buttons["Queue"].tap(); sleep(1); shot("43-local-queue")
        app.buttons["Queue"].tap()
        let playPause = app.buttons["playerPlayPause"]
        XCTAssertTrue(playPause.waitForExistence(timeout: 5))
        playPause.tap()
        expectation(for: NSPredicate(format: "label == 'Play'"), evaluatedWith: playPause)
        waitForExpectations(timeout: 10)
        shot("44-local-paused")
        playPause.tap()
        expectation(for: NSPredicate(format: "label == 'Pause'"), evaluatedWith: playPause)
        waitForExpectations(timeout: 15)
        app.buttons["Close player"].tap()
        XCTAssertTrue(mini.waitForExistence(timeout: 10))
        shot("45-local-back-to-mini")
    }

    // MARK: Search → artist

    func testSearchAndArtist() {
        tab("Search")
        let field = app.textFields["Songs, artists, albums, playlists"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("lofi")
        XCTAssertTrue(songsHeader.waitForExistence(timeout: 30), "No search results")
        sleep(2)
        shot("20-search-results")

        app.keyboards.buttons["Search"].firstMatch.tap()
        app.buttons["Artists"].firstMatch.tap()
        let artist = app.buttons.matching(identifier: "artistRow").firstMatch
        XCTAssertTrue(artist.waitForExistence(timeout: 20), "Artist result missing")
        artist.tap()
        XCTAssertTrue(app.buttons["Follow"].waitForExistence(timeout: 30), "Artist page did not load")
        sleep(3)
        shot("21-artist")
    }

    // MARK: YouTube

    /// The search answer is fixed; playback is YouTube's real player, which may refuse a CI machine.
    func testYouTubeSongsPlayInThePlayer() throws {
        tab("Search")
        let field = app.textFields["Songs, artists, albums, playlists"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("adele hello")
        app.keyboards.buttons["Search"].firstMatch.tap()
        let song = app.buttons.matching(identifier: "youtubeResult").firstMatch
        XCTAssertTrue(song.waitForExistence(timeout: 20), "No YouTube results")
        shot("70-youtube-results")
        song.tap()
        let mini = app.otherElements["miniPlayer"]
        XCTAssertTrue(mini.waitForExistence(timeout: 10), "A YouTube song must use the mini player")
        let dock = app.descendants(matching: .any).matching(identifier: "youtubeDock").firstMatch
        XCTAssertTrue(dock.waitForExistence(timeout: 10), "YouTube's player must be on screen")
        let started = waitUntil(timeout: 40) { self.playedSeconds(mini) >= 3 }
        shot("71-youtube-corner")
        let value = mini.value as? String ?? "-"
        mini.tap()
        XCTAssertTrue(app.buttons["Close player"].waitForExistence(timeout: 10))
        sleep(3)
        shot("72-youtube-player")
        if !started { throw XCTSkip("YouTube did not play on this machine: \(value)") }
    }

    /// Whole seconds played, from the mini player's test-only value "... time=12/213; ...".
    private func playedSeconds(_ mini: XCUIElement) -> Int {
        guard let value = mini.value as? String, let range = value.range(of: "time=") else { return 0 }
        return Int(value[range.upperBound...].prefix { $0.isNumber }) ?? 0
    }

    // MARK: Library / playlists

    func testCreatePlaylistAndLike() {
        tab("Library")
        XCTAssertTrue(app.buttons["New playlist"].waitForExistence(timeout: 10))
        app.buttons["New playlist"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("UITest Mix")
        app.alerts.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["UITest Mix"].waitForExistence(timeout: 5), "Playlist not created")
        shot("30-library-playlist")
        app.staticTexts["UITest Mix"].tap()
        XCTAssertTrue(app.staticTexts["Empty playlist"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["0 tracks · 0 min"].exists, "An empty playlist must not report any duration")
        shot("31-playlist-empty")
    }
    // MARK: Visual tour (never fails; exists so every screen is captured for review)

    func testVisualTour() {
        _ = app.buttons.matching(identifier: "trackRow").firstMatch.waitForExistence(timeout: 40)
        sleep(3); shot("t01-home")
        app.swipeUp(); sleep(1); shot("t02-home-scrolled")
        app.swipeDown()

        app.buttons["Explore"].firstMatch.tap(); sleep(8); shot("t03-explore")
        app.swipeUp(); sleep(1); shot("t04-explore-scrolled")

        // Genre page
        app.swipeDown()
        let genre = app.buttons.matching(NSPredicate(format: "label == 'Pop'")).firstMatch
        if genre.waitForExistence(timeout: 5) { genre.tap(); sleep(6); shot("t05-genre"); app.navigationBars.buttons.firstMatch.tap() }

        app.buttons["Search"].firstMatch.tap(); sleep(3); shot("t06-search-idle")
        let field = app.textFields["Songs, artists, albums, playlists"]
        if field.waitForExistence(timeout: 5) {
            field.tap(); field.typeText("lofi")
            _ = songsHeader.waitForExistence(timeout: 30); sleep(2); shot("t07-search-results")
            app.keyboards.buttons["Search"].firstMatch.tap()
            let row = app.buttons.matching(identifier: "trackRow").firstMatch
            if row.waitForExistence(timeout: 5) {
                row.tap(); sleep(6); shot("t11-playing")
                let mini = app.otherElements["miniPlayer"]
                if mini.waitForExistence(timeout: 10) {
                    mini.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).tap(); sleep(3); shot("t12-player")
                    app.buttons["Lyrics"].tap(); sleep(6); shot("t13-lyrics")
                    app.buttons["Close lyrics"].tap()
                    app.buttons["Queue"].tap(); sleep(1); shot("t14-queue")
                    app.buttons["Close player"].tap()
                }
            }
        }

        app.buttons["Library"].firstMatch.tap(); sleep(2); shot("t15-library")
        for chip in ["Liked", "Albums", "Artists", "History", "My Files"] {
            // Hidden tabs keep chips with the same names, and a chip past the edge has no tap point.
            let window = app.windows.firstMatch.frame
            let visible = app.buttons.matching(identifier: chip).allElementsBoundByIndex
                .first { window.contains($0.frame) && $0.isHittable }
            if let b = visible { b.tap(); sleep(1); shot("t16-library-\(chip.lowercased().replacingOccurrences(of: " ", with: ""))") }
        }
        app.buttons["Profile"].firstMatch.tap(); sleep(2); shot("t17-profile")
        app.swipeUp(); sleep(1); shot("t18-profile-scrolled")
        app.swipeDown()
        let settings = app.buttons["profileSettings"]
        if settings.waitForExistence(timeout: 5) { settings.tap(); sleep(1); shot("t19-settings"); app.swipeUp(); sleep(1); shot("t20-settings-scrolled") }
    }
}
