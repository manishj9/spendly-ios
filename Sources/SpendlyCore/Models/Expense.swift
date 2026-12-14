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
    public var currencyCode: String

    public init(id: UUID, amountMinor: Int, category: String, note: String,
                date: Date, createdAt: Date, updatedAt: Date, isDeleted: Bool,
                currencyCode: String = Money.homeCurrency) {
        self.id = id
        self.amountMinor = amountMinor
        self.category = category
        self.note = note
        self.date = date
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isDeleted = isDeleted
        self.currencyCode = currencyCode
    }

    // Records synced before currency support shipped have no `currencyCode` field at all;
    // default them to the home currency instead of failing to decode.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        amountMinor = try c.decode(Int.self, forKey: .amountMinor)
        category = try c.decode(String.self, forKey: .category)
        note = try c.decode(String.self, forKey: .note)
        date = try c.decode(Date.self, forKey: .date)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        isDeleted = try c.decode(Bool.self, forKey: .isDeleted)
        currencyCode = try c.decodeIfPresent(String.self, forKey: .currencyCode) ?? Money.homeCurrency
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
    /// ISO 4217 code. Defaults to `Money.homeCurrency`; only monthly totals/budgets are scoped
    /// to the home currency, this field tracks what each individual expense was actually in.
    /// The `= Money.homeCurrency` default (not just the initializer's) lets SwiftData's
    /// lightweight migration backfill it on a database created before this field existed.
    public var currencyCode: String = Money.homeCurrency
    /// Last-write-wins clock. Bumped on every local edit, but that's only a provisional,
    /// device-clock guess — `SyncEngine` overwrites it with the backend's own timestamp as
    /// soon as the edit is pushed, which is what conflicts are actually resolved on.
    public var updatedAt: Date
    /// Soft delete (tombstone) so a deletion can sync to other devices.
    public var isDeleted: Bool
    public var syncStateRaw: Int

    public init(id: UUID = UUID(), amountMinor: Int, category: ExpenseCategory, note: String = "",
                date: Date, createdAt: Date, updatedAt: Date, isDeleted: Bool = false,
                syncState: SyncState = .pending, currencyCode: String = Money.homeCurrency) {
        self.id = id
        self.amountMinor = amountMinor
        self.categoryRaw = category.rawValue
        self.note = note
        self.date = date
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isDeleted = isDeleted
        self.syncStateRaw = syncState.rawValue
        self.currencyCode = currencyCode
    }

    public convenience init(dto: ExpenseDTO) {
        self.init(id: dto.id, amountMinor: dto.amountMinor,
                  category: ExpenseCategory(rawValue: dto.category) ?? .other,
                  note: dto.note, date: dto.date, createdAt: dto.createdAt,
                  updatedAt: dto.updatedAt, isDeleted: dto.isDeleted, syncState: .synced,
                  currencyCode: dto.currencyCode)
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
                   date: date, createdAt: createdAt, updatedAt: updatedAt, isDeleted: isDeleted,
                   currencyCode: currencyCode)
    }

    /// Overwrite local fields with a remote record and mark it as in sync.
    func apply(_ dto: ExpenseDTO) {
        amountMinor = dto.amountMinor
        categoryRaw = dto.category
        note = dto.note
        date = dto.date
        updatedAt = dto.updatedAt
        isDeleted = dto.isDeleted
        currencyCode = dto.currencyCode
        syncState = .synced
    }
}
