import XCTest
import SwiftData
@testable import SpendlyCore

final class TestClock: @unchecked Sendable {
    var current = Date(timeIntervalSince1970: 1_800_000_000)
    func advance(_ seconds: TimeInterval = 10) { current = current.addingTimeInterval(seconds) }
}

/// One simulated device: its own local database, sharing a backend with other devices.
@MainActor
final class Device {
    let context: ModelContext
    let repo: ExpenseRepository
    let engine: SyncEngine
    let container: ModelContainer

    init(remote: RemoteStore, clock: TestClock) throws {
        container = try SpendlyStore.makeContainer(inMemory: true)
        context = ModelContext(container)
        repo = ExpenseRepository(context: context, now: { clock.current })
        engine = SyncEngine(context: context, remote: remote, checkpoints: InMemoryCheckpointStore())
    }
}

@MainActor
final class SyncEngineTests: XCTestCase {
    var clock: TestClock!
    var remote: InMemoryRemoteStore!

    override func setUp() async throws {
        clock = TestClock()
        remote = InMemoryRemoteStore()
    }

    func testOfflineAddStaysPendingThenSyncs() async throws {
        let phone = try Device(remote: remote, clock: clock)
        try phone.repo.add(amountMinor: 25_000, category: .food, note: "Lunch")
        XCTAssertEqual(try phone.repo.pendingCount(), 1)

        let report = try await phone.engine.sync()

        XCTAssertEqual(report.pushed, 1)
        XCTAssertEqual(try phone.repo.pendingCount(), 0)
        let stored = await remote.snapshot()
        XCTAssertEqual(stored.count, 1)
        XCTAssertEqual(stored.first?.note, "Lunch")
    }

    func testFailedPushLeavesRecordPendingAndRecoversLater() async throws {
        let phone = try Device(remote: remote, clock: clock)
        try phone.repo.add(amountMinor: 10_000, category: .bills)
        await remote.setOffline(true)

        do { try await phone.engine.sync(); XCTFail("expected failure") } catch {}
        XCTAssertEqual(try phone.repo.pendingCount(), 1)

        await remote.setOffline(false)
        try await phone.engine.sync()
        XCTAssertEqual(try phone.repo.pendingCount(), 0)
    }

    func testNewDevicePullsExistingData() async throws {
        let phone = try Device(remote: remote, clock: clock)
        try phone.repo.add(amountMinor: 5_000, category: .transport, note: "Cab")
        try await phone.engine.sync()

        let tablet = try Device(remote: remote, clock: clock)
        let report = try await tablet.engine.sync()

        XCTAssertEqual(report.pulled, 1)
        let expenses = try tablet.repo.activeExpenses()
        XCTAssertEqual(expenses.map(\.note), ["Cab"])
        XCTAssertEqual(expenses.first?.syncState, .synced)
    }

    /// Conflicts are resolved by when a write actually reaches the backend, not by comparing the
    /// devices' own edit timestamps — so whichever device syncs its edit *last* wins, even if its
    /// on-device edit happened earlier. This is what the clock-skew fix below depends on.
    func testLastPushToReachTheServerWinsRegardlessOfEditOrder() async throws {
        let phone = try Device(remote: remote, clock: clock)
        let tablet = try Device(remote: remote, clock: clock)
        let item = try phone.repo.add(amountMinor: 1_000, category: .other, note: "original")
        try await phone.engine.sync()
        try await tablet.engine.sync()

        // Phone edits first on-device, tablet edits second — but phone syncs second, so
        // phone's push is the one that lands on the server last.
        try phone.repo.update(item, amountMinor: 1_000, category: .other, note: "phone edit", date: item.date)
        let onTablet = try XCTUnwrap(try tablet.repo.activeExpenses().first)
        try tablet.repo.update(onTablet, amountMinor: 1_000, category: .other, note: "tablet edit", date: onTablet.date)
        try await tablet.engine.sync()
        try await phone.engine.sync()   // lands on the server after tablet's push

        let afterPhoneSync = await remote.snapshot().first?.note
        XCTAssertEqual(afterPhoneSync, "phone edit")
        try await tablet.engine.sync()
        XCTAssertEqual(try tablet.repo.activeExpenses().first?.note, "phone edit")
    }

    /// The bug this fix closes: a device whose clock is badly wrong used to be able to win every
    /// future conflict forever, because conflict resolution trusted the device's own `updatedAt`.
    /// Now the backend assigns the authoritative timestamp on push, so a bogus device clock can't
    /// make a genuinely older write beat a genuinely newer one.
    func testDeviceWithWrongClockDoesNotWinWithAnOlderEdit() async throws {
        let skewedClock = TestClock()
        skewedClock.current = Date(timeIntervalSince1970: 4_000_000_000) // clock set decades fast
        let skewed = try Device(remote: remote, clock: skewedClock)
        let normal = try Device(remote: remote, clock: TestClock())

        let item = try skewed.repo.add(amountMinor: 1_000, category: .other, note: "original")
        try await skewed.engine.sync()
        try await normal.engine.sync()

        // The skewed device edits and pushes first; its bogus future "updatedAt" is what would,
        // under the old client-clock scheme, let it beat any edit that follows.
        try skewed.repo.update(item, amountMinor: 1_000, category: .other, note: "skewed device's edit", date: item.date)
        try await skewed.engine.sync()

        // The normal device edits afterward, with an ordinary clock, and pushes.
        let onNormal = try XCTUnwrap(try normal.repo.activeExpenses().first)
        try normal.repo.update(onNormal, amountMinor: 1_000, category: .other, note: "normal device's edit", date: onNormal.date)
        try await normal.engine.sync()

        // The normal device's edit genuinely reached the server after the skewed one's, so it
        // must win — the skewed device's wall-clock fiction should have no say in the outcome.
        try await skewed.engine.sync()

        let remoteNote = await remote.snapshot().first?.note
        XCTAssertEqual(try skewed.repo.activeExpenses().first?.note, "normal device's edit")
        XCTAssertEqual(remoteNote, "normal device's edit")
    }

    /// `pushPending` must replace the local device-clock guess with the backend-confirmed
    /// timestamp, or the whole fix above is a no-op.
    func testPushReplacesLocalTimestampWithServerConfirmedValue() async throws {
        let phone = try Device(remote: remote, clock: clock)
        let item = try phone.repo.add(amountMinor: 1_000, category: .other, note: "expense")
        let localGuess = item.updatedAt

        try await phone.engine.sync()
        let remoteUpdatedAt = await remote.snapshot().first?.updatedAt

        XCTAssertNotEqual(item.updatedAt, localGuess)
        XCTAssertEqual(item.updatedAt, try XCTUnwrap(remoteUpdatedAt))
    }

    func testSoftDeletePropagatesToOtherDevice() async throws {
        let phone = try Device(remote: remote, clock: clock)
        let tablet = try Device(remote: remote, clock: clock)
        let item = try phone.repo.add(amountMinor: 2_000, category: .shopping)
        try await phone.engine.sync()
        try await tablet.engine.sync()
        XCTAssertEqual(try tablet.repo.activeExpenses().count, 1)

        clock.advance()
        try phone.repo.delete(item)
        try await phone.engine.sync()
        try await tablet.engine.sync()

        XCTAssertTrue(try tablet.repo.activeExpenses().isEmpty)
        XCTAssertTrue(try phone.repo.activeExpenses().isEmpty)
    }

    func testSecondSyncIsIdempotent() async throws {
        let phone = try Device(remote: remote, clock: clock)
        try phone.repo.add(amountMinor: 700, category: .health)
        try await phone.engine.sync()

        let again = try await phone.engine.sync()

        XCTAssertEqual(again, SyncReport(pushed: 0, pulled: 0))
        XCTAssertEqual(try phone.repo.activeExpenses().count, 1)
    }

    func testRejectsNonPositiveAmounts() throws {
        let phone = try Device(remote: remote, clock: clock)
        XCTAssertThrowsError(try phone.repo.add(amountMinor: 0, category: .food)) {
            XCTAssertEqual($0 as? ExpenseError, .invalidAmount)
        }
    }
}
