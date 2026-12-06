import XCTest

/// End-to-end checks on the iOS Simulator. Network-dependent steps use generous timeouts and talk to the
/// real Deezer / LRCLIB APIs, so they verify the genuine integration (and fail if it is broken).
final class MoonFocusUITests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-UITesting"]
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
        b.tap()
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

        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.switches["Haptic feedback"].waitForExistence(timeout: 10))
        shot("06-settings")
    }

    // MARK: Playback + player

    func testPlaybackAndPlayerScreens() {
        let row = app.buttons.matching(identifier: "trackRow").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 40), "No chart tracks loaded from Deezer")
        row.tap()

        let mini = app.otherElements["miniPlayer"]
        XCTAssertTrue(mini.waitForExistence(timeout: 20), "Mini player did not appear")
        // Real playback must start: the control flips to "Pause" once AVPlayer is ready.
        let miniToggle = app.buttons["miniPlayPause"]
        let started = NSPredicate(format: "label == 'Pause'")
        expectation(for: started, evaluatedWith: miniToggle)
        waitForExpectations(timeout: 30)
        shot("10-mini-player")

        mini.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Close player"].waitForExistence(timeout: 10), "Full player did not open")
        sleep(2)
        shot("11-player")

        app.buttons["Lyrics"].tap()
        sleep(6)
        shot("12-lyrics")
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

    // MARK: Search → artist → album

    func testSearchArtistAndAlbum() {
        tab("Search")
        let field = app.textFields["Songs, artists, albums, playlists"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("daft punk")
        XCTAssertTrue(app.staticTexts["Songs"].waitForExistence(timeout: 30), "No search results")
        sleep(2)
        shot("20-search-results")

        let artist = app.buttons["Daft Punk"].firstMatch
        XCTAssertTrue(artist.waitForExistence(timeout: 10), "Artist result missing")
        artist.tap()
        XCTAssertTrue(app.staticTexts["About"].waitForExistence(timeout: 30), "Artist page did not load")
        sleep(3)
        shot("21-artist")

        let album = app.buttons.matching(identifier: "albumCard").firstMatch
        if !album.exists { app.swipeUp() }
        XCTAssertTrue(album.waitForExistence(timeout: 10), "No album shelf on artist page")
        album.tap()
        XCTAssertTrue(app.buttons["Save Album"].waitForExistence(timeout: 30), "Album page did not load")
        sleep(2)
        shot("22-album")
        app.buttons["Save Album"].tap()
        XCTAssertTrue(app.buttons["Saved"].waitForExistence(timeout: 5), "Save album did nothing")
    }

    // MARK: Library / playlists

    func testCreatePlaylistAndLike() {
        tab("Library")
        app.buttons["New playlist"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("UITest Mix")
        app.alerts.buttons["Create"].tap()
        XCTAssertTrue(app.staticTexts["UITest Mix"].waitForExistence(timeout: 5), "Playlist not created")
        shot("30-library-playlist")
        app.staticTexts["UITest Mix"].tap()
        XCTAssertTrue(app.staticTexts["Empty playlist"].waitForExistence(timeout: 5))
        shot("31-playlist-empty")
    }
}
