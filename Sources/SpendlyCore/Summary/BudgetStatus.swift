import Foundation

/// How one category is doing against its monthly limit. Pure logic, so it is unit-tested without UI.
public struct BudgetStatus: Equatable, Sendable, Identifiable {
    public enum Level: Int, Sendable {
        case ok, warning, over
    }

    /// Show a warning once spending reaches this share of the limit.
    public static let warningThreshold = 0.8

    public let category: ExpenseCategory
    public let limitMinor: Int
    public let spentMinor: Int
    public var id: ExpenseCategory { category }

    public init(category: ExpenseCategory, limitMinor: Int, spentMinor: Int) {
        self.category = category
        self.limitMinor = limitMinor
        self.spentMinor = spentMinor
    }

    /// 0...1 for a progress bar (capped, so an overspend doesn't overflow the bar).
    public var fraction: Double {
        guard limitMinor > 0 else { return 0 }
        return min(1, Double(spentMinor) / Double(limitMinor))
    }

    public var remainingMinor: Int { limitMinor - spentMinor }

    public var level: Level {
        guard limitMinor > 0 else { return .ok }
        if spentMinor > limitMinor { return .over }
        if Double(spentMinor) >= Double(limitMinor) * Self.warningThreshold { return .warning }
        return .ok
    }

    /// One status per budgeted category, most urgent first.
    public static func evaluate(limits: [ExpenseCategory: Int], summary: MonthlySummary) -> [BudgetStatus] {
        let spent = Dictionary(uniqueKeysWithValues: summary.byCategory.map { ($0.category, $0.totalMinor) })
        return limits
            .filter { $0.value > 0 }
            .map { BudgetStatus(category: $0.key, limitMinor: $0.value, spentMinor: spent[$0.key] ?? 0) }
            .sorted {
                $0.level.rawValue != $1.level.rawValue
                    ? $0.level.rawValue > $1.level.rawValue
                    : $0.category.title < $1.category.title
            }
    }
}
