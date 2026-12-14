import Foundation
import Network
import Observation

public enum SyncStatus: Equatable, Sendable {
    case idle
    case syncing
    case offline
    case failed(String)
}

public protocol NetworkMonitoring: Sendable {
    /// Emits `true` when the device is online, `false` when it drops offline.
    func updates() -> AsyncStream<Bool>
}

public final class SystemNetworkMonitor: NetworkMonitoring, @unchecked Sendable {
    public init() {}

    public func updates() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { continuation.yield($0.status == .satisfied) }
            continuation.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: DispatchQueue(label: "spendly.network"))
        }
    }
}

public struct Backoff: Sendable, Equatable {
    public var base: TimeInterval = 1
    public var factor: Double = 2
    public var cap: TimeInterval = 30

    public init(base: TimeInterval = 1, factor: Double = 2, cap: TimeInterval = 30) {
        self.base = base
        self.factor = factor
        self.cap = cap
    }

    /// Delay before retry number `attempt` (0-based): 1s, 2s, 4s ... capped.
    public func delay(forAttempt attempt: Int) -> TimeInterval {
        min(cap, base * pow(factor, Double(attempt)))
    }
}

/// Runs syncs when the device comes online and on demand, retrying with backoff.
/// The UI observes `status` and `pendingCount` to show "Synced" / "3 changes pending".
@MainActor
@Observable
public final class SyncCoordinator {
    public private(set) var status: SyncStatus = .idle
    public private(set) var pendingCount = 0
    public private(set) var lastSyncedAt: Date?

    @ObservationIgnored private let engine: SyncEngine
    @ObservationIgnored private let repository: ExpenseRepository
    @ObservationIgnored private let monitor: NetworkMonitoring
    @ObservationIgnored private let backoff: Backoff
    @ObservationIgnored private let maxAttempts: Int
    @ObservationIgnored private let sleep: @Sendable (TimeInterval) async -> Void
    @ObservationIgnored private var task: Task<Void, Never>?

    public init(engine: SyncEngine, repository: ExpenseRepository,
                monitor: NetworkMonitoring = SystemNetworkMonitor(),
                backoff: Backoff = Backoff(), maxAttempts: Int = 5,
                sleep: @escaping @Sendable (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) }) {
        self.engine = engine
        self.repository = repository
        self.monitor = monitor
        self.backoff = backoff
        self.maxAttempts = maxAttempts
        self.sleep = sleep
    }

    public func start() {
        task?.cancel()
        let updates = monitor.updates()
        task = Task { [weak self] in
            for await online in updates {
                guard let self else { return }
                if online { await self.syncNow() } else { self.status = .offline }
            }
        }
        refreshPending()
    }

    public func stop() {
        task?.cancel()
        task = nil
    }

    /// `SignedInRoot` recreates this on every sign-in/sign-out (`.id(userID)`), so nothing but
    /// this `deinit` is guaranteed to run when the old one is torn down. Without it, the network
    /// listener `Task` — and the `NWPathMonitor` it owns — would keep running until the next
    /// network change let the loop's `[weak self]` guard finally return.
    deinit {
        task?.cancel()
    }

    public func refreshPending() {
        pendingCount = (try? repository.pendingCount()) ?? pendingCount
    }

    public func syncNow() async {
        guard status != .syncing else { return }
        status = .syncing
        for attempt in 0..<maxAttempts {
            do {
                try await engine.sync()
                lastSyncedAt = Date()
                status = .idle
                refreshPending()
                return
            } catch is CancellationError {
                status = .idle
                return
            } catch {
                if attempt == maxAttempts - 1 {
                    status = .failed(error.localizedDescription)
                } else {
                    await sleep(backoff.delay(forAttempt: attempt))
                }
            }
        }
        refreshPending()
    }
}
