import XCTest
@testable import MoonCore

final class PlayQueueTests: XCTestCase {
    private func tracks(_ n: Int) -> [Track] { (1...n).map { makeTrack($0) } }

    func testSetStartsAtIndex() {
        var q = PlayQueue(); q.set(tracks: tracks(5), startAt: 2)
        XCTAssertEqual(q.current?.remoteID, "3")
        XCTAssertEqual(q.upNext.map(\.remoteID), ["4", "5"])
        XCTAssertEqual(q.played.map(\.remoteID), ["1", "2"])
    }

    func testSetClampsOutOfRangeStart() {
        var q = PlayQueue(); q.set(tracks: tracks(3), startAt: 99)
        XCTAssertEqual(q.current?.remoteID, "3")
    }

    func testAdvanceStopsAtEndWhenRepeatOff() {
        var q = PlayQueue(); q.set(tracks: tracks(2))
        XCTAssertEqual(q.advance(userInitiated: false)?.remoteID, "2")
        XCTAssertNil(q.advance(userInitiated: false))
        XCTAssertEqual(q.current?.remoteID, "2")
    }

    func testRepeatAllWraps() {
        var q = PlayQueue(); q.set(tracks: tracks(2)); q.repeatMode = .all
        q.advance(userInitiated: false)
        XCTAssertEqual(q.advance(userInitiated: false)?.remoteID, "1")
    }

    func testRepeatOneReplaysOnAutoAdvanceButSkipsOnUserNext() {
        var q = PlayQueue(); q.set(tracks: tracks(3)); q.repeatMode = .one
        XCTAssertEqual(q.advance(userInitiated: false)?.remoteID, "1")
        XCTAssertEqual(q.advance(userInitiated: true)?.remoteID, "2")
    }

    func testRetreatStaysAtStart() {
        var q = PlayQueue(); q.set(tracks: tracks(3))
        XCTAssertEqual(q.retreat()?.remoteID, "1")
        q.repeatMode = .all
        XCTAssertEqual(q.retreat()?.remoteID, "3")
    }

    func testShuffleKeepsStartTrackFirstAndContainsAll() {
        var q = PlayQueue(); var rng = SeededRNG(state: 7)
        q.set(tracks: tracks(10), startAt: 4, shuffle: true, using: &rng)
        XCTAssertEqual(q.current?.remoteID, "5")
        XCTAssertEqual(Set(q.order.map(\.id)), Set(tracks(10).map(\.id)))
        XCTAssertEqual(q.order.count, 10)
    }

    func testUnshuffleRestoresOriginalOrderAndCurrentPosition() {
        var q = PlayQueue(); var rng = SeededRNG(state: 3)
        q.set(tracks: tracks(8), startAt: 0, shuffle: true, using: &rng)
        q.advance(userInitiated: true); q.advance(userInitiated: true)
        let cur = q.current!
        q.setShuffle(false)
        XCTAssertEqual(q.order.map(\.remoteID), (1...8).map(String.init))
        XCTAssertEqual(q.current, cur)
    }

    func testEnablingShuffleMidQueueKeepsPlayedAndCurrent() {
        var q = PlayQueue(); var rng = SeededRNG(state: 1)
        q.set(tracks: tracks(8), startAt: 3)
        q.setShuffle(true, using: &rng)
        XCTAssertEqual(q.played.map(\.remoteID), ["1", "2", "3"])
        XCTAssertEqual(q.current?.remoteID, "4")
        XCTAssertEqual(Set(q.upNext.map(\.remoteID)), Set(["5", "6", "7", "8"]))
    }

    func testPlayNextAndAppend() {
        var q = PlayQueue(); q.set(tracks: tracks(3))
        q.playNext(makeTrack(10)); q.append(makeTrack(11))
        XCTAssertEqual(q.upNext.map(\.remoteID), ["10", "2", "3", "11"])
    }

    func testAppendToEmptyQueueStartsIt() {
        var q = PlayQueue(); q.append(makeTrack(1))
        XCTAssertEqual(q.current?.remoteID, "1")
    }

    func testRemoveAdjustsIndexAndRefusesCurrent() {
        var q = PlayQueue(); q.set(tracks: tracks(5), startAt: 2)
        XCTAssertFalse(q.remove(orderIndex: 2))
        XCTAssertTrue(q.remove(orderIndex: 0))
        XCTAssertEqual(q.current?.remoteID, "3")
        XCTAssertTrue(q.remove(orderIndex: 2))
        XCTAssertEqual(q.upNext.map(\.remoteID), ["5"])
    }

    func testMoveUpNext() {
        var q = PlayQueue(); q.set(tracks: tracks(5))
        q.moveUpNext(from: 0, to: 2)
        XCTAssertEqual(q.upNext.map(\.remoteID), ["3", "4", "2", "5"])
        q.moveUpNext(from: 9, to: 0) // out of range: ignored
        XCTAssertEqual(q.upNext.count, 4)
    }

    func testClearUpNext() {
        var q = PlayQueue(); q.set(tracks: tracks(5), startAt: 1)
        q.clearUpNext()
        XCTAssertTrue(q.upNext.isEmpty)
        XCTAssertEqual(q.current?.remoteID, "2")
    }

    func testCodableRoundTrip() throws {
        var q = PlayQueue(); q.set(tracks: tracks(4), startAt: 1); q.repeatMode = .all
        let data = try JSONEncoder().encode(q)
        let back = try JSONDecoder().decode(PlayQueue.self, from: data)
        XCTAssertEqual(back, q)
        XCTAssertEqual(back.repeatMode, .all)
    }
}
