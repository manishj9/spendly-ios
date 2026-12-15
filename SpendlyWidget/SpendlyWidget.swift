import WidgetKit
import SwiftUI
import SwiftData
import UIKit
import SpendlyCore

struct SpendEntry: TimelineEntry {
    let date: Date
    let totalMinor: Int
    let byCategory: [MonthlySummary.CategoryTotal]
}

struct SpendProvider: TimelineProvider {
    func placeholder(in context: Context) -> SpendEntry {
        let sample = MonthlySummary(entries: [(Date(), .food, 250_00), (Date(), .transport, 202_00)],
                                    month: Date())
        return SpendEntry(date: Date(), totalMinor: sample.totalMinor, byCategory: sample.byCategory)
    }

    func getSnapshot(in context: Context, completion: @escaping (SpendEntry) -> Void) {
        completion(Self.loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SpendEntry>) -> Void) {
        let entry = Self.loadEntry()
        // The home screen widget budget is limited anyway, so an hourly nudge is enough — the
        // system coalesces refreshes further based on how often the widget is actually seen.
        let next = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date().addingTimeInterval(3600)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    /// Opens its own short-lived container each refresh rather than keeping one around — widget
    /// extensions are relaunched fresh for most refreshes anyway, so there's nothing to reuse.
    private static func loadEntry() -> SpendEntry {
        guard let container = try? SpendlyStore.makeContainer() else {
            return SpendEntry(date: Date(), totalMinor: 0, byCategory: [])
        }
        let context = ModelContext(container)
        let expenses = (try? context.fetch(FetchDescriptor<Expense>())) ?? []
        let summary = MonthlySummary(expenses: expenses, month: Date())
        return SpendEntry(date: Date(), totalMinor: summary.totalMinor, byCategory: summary.byCategory)
    }
}

private extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

/// Mirrors `SpendlyUI.DesignSystem`'s brand colors — duplicated rather than imported, since this
/// extension has no reason to link the whole SwiftUI screen layer, just these two constants.
private extension Color {
    static var widgetBackground: Color { Color(light: 0xFFFFFF, dark: 0x0F1512) }
    static var widgetBrand: Color { Color(light: 0x005139, dark: 0x86D7B3) }
}

struct SpendlyWidgetEntryView: View {
    var entry: SpendEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Spent this month").font(.caption).foregroundStyle(.secondary)
            Text(Money.format(minor: entry.totalMinor))
                .font(.title2.bold()).monospacedDigit()
                .minimumScaleFactor(0.7).lineLimit(1)

            if family == .systemMedium {
                Spacer(minLength: 4)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(entry.byCategory.prefix(3)) { item in
                        HStack {
                            Label(item.category.title, systemImage: item.category.symbol)
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            Spacer()
                            Text(Money.format(minor: item.totalMinor))
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                Spacer(minLength: 0)
                if let top = entry.byCategory.first {
                    Label(top.category.title, systemImage: top.category.symbol)
                        .font(.caption2).foregroundStyle(Color.widgetBrand).lineLimit(1)
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(for: .widget) { Color.widgetBackground }
    }
}

struct SpendlyWidget: Widget {
    let kind = "SpendlyWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SpendProvider()) { entry in
            SpendlyWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Monthly Spend")
        .description("See this month's total spend at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#Preview(as: .systemSmall) {
    SpendlyWidget()
} timeline: {
    let sample = MonthlySummary(entries: [(Date(), .food, 250_00)], month: Date())
    SpendEntry(date: .now, totalMinor: sample.totalMinor, byCategory: sample.byCategory)
}
