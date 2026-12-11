import Foundation
import SwiftData

public struct SyncReport: Equatable, Sendable {
    public var pushed: Int
    public var pulled: Int
}

/// Push local changes, then pull remote ones. Conflicts are resolved last-write-wins on `updatedAt` —
/// but `updatedAt` is the backend's own timestamp, assigned when a push commits (see `RemoteStore.push`),
/// not the device's clock. Until a record's first successful push, its `updatedAt` is only a local,
/// device-clock guess (set by `ExpenseRepository` so there's *something* to sort by while offline);
/// `pushPending` immediately replaces it with the backend-confirmed value below. That's what keeps a
/// device with a wrong clock from winning, or losing, a conflict it shouldn't.
@MainActor
public final class SyncEngine {
    private let context: ModelContext
    private let remote: RemoteStore
    private let checkpoints: SyncCheckpointStore

    public init(context: ModelContext, remote: RemoteStore, checkpoints: SyncCheckpointStore) {
        self.context = context
        self.remote = remote
        self.checkpoints = checkpoints
    }

    @discardableResult
    public func sync() async throws -> SyncReport {
        let pushed = try await pushPending()
        let pulled = try await pullRemote()
        return SyncReport(pushed: pushed, pulled: pulled)
    }

    private func pushPending() async throws -> Int {
        let pendingRaw = SyncState.pending.rawValue
        let pending = try context.fetch(FetchDescriptor<Expense>(
            predicate: #Predicate { $0.syncStateRaw == pendingRaw }))
        guard !pending.isEmpty else { return 0 }

        // Remember what we sent: if the user edits a row while the request is in flight,
        // it must stay pending so the newer edit is pushed next time.
        let sentVersions = Dictionary(uniqueKeysWithValues: pending.map { ($0.id, $0.updatedAt) })
        let confirmed = try await remote.push(pending.map(\.dto))

        for expense in pending where expense.updatedAt == sentVersions[expense.id] {
            expense.syncState = .synced
            // Replace the device-clock guess with the backend's own timestamp for this write,
            // so every later conflict this record is in gets resolved on server time, not ours.
            if let serverTime = confirmed[expense.id] { expense.updatedAt = serverTime }
        }
        try context.save()
        return pending.count
    }

    private func pullRemote() async throws -> Int {
        let changes = try await remote.fetch(since: checkpoints.lastPulledAt)
        var applied = 0

        for dto in changes {
            let id = dto.id
            let local = try context.fetch(FetchDescriptor<Expense>(
                predicate: #Predicate { $0.id == id })).first

            if let local {
                // Newest write wins. Equal timestamps: keep local (already identical or about to be pushed).
                if dto.updatedAt > local.updatedAt {
                    local.apply(dto)
                    applied += 1
                }
            } else if !dto.isDeleted {
                context.insert(Expense(dto: dto))
                applied += 1
            }
        }

        try context.save()
        // Cursor only moves after the merge is saved, and `fetch` is inclusive (>=), so a crash
        // between the two re-applies changes instead of losing them. Merging is idempotent.
        if let newest = changes.map(\.updatedAt).max() {
            checkpoints.lastPulledAt = newest
        }
        return applied
    }
}
