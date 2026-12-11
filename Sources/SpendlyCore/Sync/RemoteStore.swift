import Foundation

/// The only thing the sync engine knows about the backend. Firestore implements it in the app target;
/// tests use `InMemoryRemoteStore`.
public protocol RemoteStore: Sendable {
    /// Upserts records and returns the backend's own authoritative `updatedAt` for each,
    /// keyed by id — its clock, not the device's, which is what makes conflict resolution
    /// immune to a device with a wrong clock. See `SyncEngine`.
    func push(_ records: [ExpenseDTO]) async throws -> [UUID: Date]
    /// Records with `updatedAt >= since` (all records when nil).
    func fetch(since: Date?) async throws -> [ExpenseDTO]
}

public enum RemoteError: Error, Equatable {
    case offline
}

/// Remembers how far we have pulled, so each sync only fetches what changed.
public protocol SyncCheckpointStore: AnyObject {
    var lastPulledAt: Date? { get set }
}

public final class InMemoryCheckpointStore: SyncCheckpointStore {
    public var lastPulledAt: Date?
    public init() {}
}

public final class UserDefaultsCheckpointStore: SyncCheckpointStore {
    private let defaults: UserDefaults
    private let key: String

    /// Use one key per signed-in user so accounts never share a cursor.
    public init(userID: String, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.key = "spendly.lastPulledAt.\(userID)"
    }

    public var lastPulledAt: Date? {
        get { defaults.object(forKey: key) as? Date }
        set { defaults.set(newValue, forKey: key) }
    }
}

/// Fake backend for unit tests and SwiftUI previews. Assigns its own authoritative timestamp
/// on every push, exactly as Firestore does with `FieldValue.serverTimestamp()` — a device's
/// own `updatedAt` on the incoming record is never trusted, only used as a payload field.
public actor InMemoryRemoteStore: RemoteStore {
    private var records: [UUID: ExpenseDTO] = [:]
    private var offline = false
    /// Advances on every push, so two pushes can never land on the same "server time" and
    /// whichever push happens later always gets a strictly later timestamp.
    private var nextServerTime: Date

    public init(startingAt: Date = Date()) {
        nextServerTime = startingAt
    }

    public func setOffline(_ value: Bool) { offline = value }
    public func snapshot() -> [ExpenseDTO] { Array(records.values) }

    public func push(_ incoming: [ExpenseDTO]) async throws -> [UUID: Date] {
        if offline { throw RemoteError.offline }
        let serverTime = nextServerTime
        nextServerTime = nextServerTime.addingTimeInterval(1)

        var stamped: [UUID: Date] = [:]
        for record in incoming {
            var stored = record
            stored.updatedAt = serverTime
            records[record.id] = stored
            stamped[record.id] = serverTime
        }
        return stamped
    }

    public func fetch(since: Date?) async throws -> [ExpenseDTO] {
        if offline { throw RemoteError.offline }
        return records.values
            .filter { since == nil || $0.updatedAt >= since! }
            .sorted { $0.updatedAt < $1.updatedAt }
    }
}
