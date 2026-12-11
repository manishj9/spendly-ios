import Foundation
import SwiftData

/// Whether a local record has been confirmed by the backend.
public enum SyncState: Int, Codable, Sendable {
    case pending = 0
    case synced = 1
}

public enum ExpenseCategory: String, CaseIterable, Codable, Sendable, Identifiable {
    case food, transport, shopping, bills, health, entertainment, other

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .food: "Food"
        case .transport: "Transport"
        case .shopping: "Shopping"
        case .bills: "Bills"
        case .health: "Health"
        case .entertainment: "Entertainment"
        case .other: "Other"
        }
    }

    public var symbol: String {
        switch self {
        case .food: "fork.knife"
        case .transport: "car.fill"
        case .shopping: "bag.fill"
        case .bills: "doc.text.fill"
        case .health: "cross.case.fill"
        case .entertainment: "film.fill"
        case .other: "ellipsis.circle.fill"
        }
    }
}

/// Plain value sent to / received from the backend. Keeps SwiftData out of the network layer.
public struct ExpenseDTO: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var amountMinor: Int
    public var category: String
    public var note: String
    public var date: Date
    public var createdAt: Date
    public var updatedAt: Date
    public var isDeleted: Bool

    public init(id: UUID, amountMinor: Int, category: String, note: String,
                date: Date, createdAt: Date, updatedAt: Date, isDeleted: Bool) {
        self.id = id
        self.amountMinor = amountMinor
        self.category = category
        self.note = note
        self.date = date
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isDeleted = isDeleted
    }
}

/// Local source of truth. Every screen reads and writes this; the network is secondary.
@Model
public final class Expense {
    @Attribute(.unique) public var id: UUID
    /// Amount in minor units (paise / cents) so we never do money maths in floating point.
    public var amountMinor: Int
    public var categoryRaw: String
    public var note: String
    public var date: Date
    public var createdAt: Date
    /// Last-write-wins clock. Bumped on every local edit, but that's only a provisional,
    /// device-clock guess — `SyncEngine` overwrites it with the backend's own timestamp as
    /// soon as the edit is pushed, which is what conflicts are actually resolved on.
    public var updatedAt: Date
    /// Soft delete (tombstone) so a deletion can sync to other devices.
    public var isDeleted: Bool
    public var syncStateRaw: Int

    public init(id: UUID = UUID(), amountMinor: Int, category: ExpenseCategory, note: String = "",
                date: Date, createdAt: Date, updatedAt: Date,
                isDeleted: Bool = false, syncState: SyncState = .pending) {
        self.id = id
        self.amountMinor = amountMinor
        self.categoryRaw = category.rawValue
        self.note = note
        self.date = date
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isDeleted = isDeleted
        self.syncStateRaw = syncState.rawValue
    }

    public convenience init(dto: ExpenseDTO) {
        self.init(id: dto.id, amountMinor: dto.amountMinor,
                  category: ExpenseCategory(rawValue: dto.category) ?? .other,
                  note: dto.note, date: dto.date, createdAt: dto.createdAt,
                  updatedAt: dto.updatedAt, isDeleted: dto.isDeleted, syncState: .synced)
    }

    public var category: ExpenseCategory {
        get { ExpenseCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    public var syncState: SyncState {
        get { SyncState(rawValue: syncStateRaw) ?? .pending }
        set { syncStateRaw = newValue.rawValue }
    }

    public var dto: ExpenseDTO {
        ExpenseDTO(id: id, amountMinor: amountMinor, category: categoryRaw, note: note,
                   date: date, createdAt: createdAt, updatedAt: updatedAt, isDeleted: isDeleted)
    }

    /// Overwrite local fields with a remote record and mark it as in sync.
    func apply(_ dto: ExpenseDTO) {
        amountMinor = dto.amountMinor
        categoryRaw = dto.category
        note = dto.note
        date = dto.date
        updatedAt = dto.updatedAt
        isDeleted = dto.isDeleted
        syncState = .synced
    }
}
