import SwiftUI
import SpendlyCore
#if os(iOS)
import UIKit
#endif

/// Shared visual language for every screen, including the App target's auth/account screens
/// (hence `public`): spacing/corner tokens, card grouping, and the interaction styles (subtle
/// press-scale, primary CTA) used everywhere instead of ad hoc ones per screen. Kept deliberately
/// small — a few tokens and two button styles, not a framework.
public enum Metrics {
    /// Grouped list cards and input containers.
    public static let cardCorner: CGFloat = 14
    /// Buttons and category icon badges.
    public static let chipCorner: CGFloat = 12
    public static let rowSpacing: CGFloat = 12
    public static let sectionSpacing: CGFloat = 24
    /// Fixed horizontal margin for every screen's content, so left/right breathing room never
    /// drifts between screens.
    public static let pageMargin: CGFloat = 20
    /// Space every tab's own scroll content must reserve at the bottom so its last row clears
    /// the floating `AnimatedTabBar`. `TabView` doesn't forward a `.safeAreaInset` applied
    /// outside it down into each tab's own `NavigationStack`, so each tab adds this itself
    /// rather than relying on that propagation.
    public static let floatingTabBarClearance: CGFloat = 92
}

/// Card grouping used in place of List/Form section backgrounds, so related content reads as one
/// tappable/scannable unit against the screen's plain background. Depth comes from a crisp 1px
/// hairline border rather than a shadow, matching the rest of the app's flat, grounded surfaces.
public struct CardBackground: ViewModifier {
    var padding: CGFloat = 16

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Color.cardSurface, in: RoundedRectangle(cornerRadius: Metrics.cardCorner, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.cardCorner, style: .continuous)
                    .strokeBorder(Color.hairline, lineWidth: 1)
            }
    }
}

public extension View {
    func cardStyle(padding: CGFloat = 16) -> some View { modifier(CardBackground(padding: padding)) }
}

/// A fixed-RGB color that stays the same hex in every context, light or dark mode — used for the
/// handful of brand tokens below, which are the app's own palette and never meant to be read from
/// (or overridden by) the system's own dynamic colors.
private extension Color {
    init(light: UInt32, dark: UInt32) {
        #if os(iOS)
        self = Color(uiColor: UIColor(dynamicProvider: { trait in
            trait.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        }))
        #else
        self = Color(hex: light)
        #endif
    }

    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

#if os(iOS)
private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}
#endif

public extension Color {
    /// The screen background every card sits on: plain white, matching the card surface so the
    /// whole app reads as one flat white canvas, cards separated only by their hairline border.
    static var appBackground: Color { Color(light: 0xFFFFFF, dark: 0x0F1512) }

    /// The card surface itself: crisp white against the mint background, stepping up cleanly.
    static var cardSurface: Color { Color(light: 0xFFFFFF, dark: 0x171D1B) }

    /// The 1px hairline that frames every card and input instead of a drop shadow.
    static var hairline: Color { Color(light: 0xBEC9C1, dark: 0x3F4943) }

    /// The app's accent — botanical emerald — read directly from the asset catalog by name.
    /// `Color.accentColor` can silently fall back to system blue in some UIKit-bridged contexts
    /// (toolbar items, Swift Charts marks) depending on how the app's Info.plist is built; naming
    /// the asset explicitly avoids that, so every screen reads one reliable green instead of a mix.
    static var brand: Color {
        Color("AccentColor", bundle: .main)
    }

    /// Reserved strictly for the "all changes synced" confirmation — never reused for anything else,
    /// so green only ever means "this succeeded."
    static var success: Color { Color(light: 0x006D30, dark: 0x79DB8D) }

    /// Destructive actions and validation errors.
    static var dangerColor: Color { Color(light: 0xBA1A1A, dark: 0xFFB4AB) }
}

public extension Font {
    /// The installed Lato named instance for a given weight (the app's only typeface). Lato is a
    /// humanist sans with a neutral, business-appropriate voice — distinct letterforms at small
    /// sizes and a full weight range, which is what the hierarchy below relies on.
    static func lato(_ size: CGFloat, weight: Weight = .regular, relativeTo textStyle: TextStyle = .body) -> Font {
        .custom(latoPostScriptName(weight), size: size, relativeTo: textStyle)
    }

    private static func latoPostScriptName(_ weight: Weight) -> String {
        switch weight {
        case .black, .heavy: "Lato-Black"
        case .bold: "Lato-Bold"
        case .semibold: "Lato-SemiBold"
        case .medium: "Lato-Medium"
        case .light, .ultraLight, .thin: "Lato-Light"
        default: "Lato-Regular"
        }
    }
}

/// The app's whole type scale — every text style used anywhere in the app, all on Lato, all
/// scaling with Dynamic Type via `relativeTo`. Screens reach for these instead of ad hoc
/// `.font()` calls so the hierarchy stays consistent and a type change happens in one place.
///
/// Five tiers, each with one job, so two labels on screen together are never ambiguous about
/// which one matters more:
/// 1. **Display** — the one hero figure a screen exists to show (amount fields, dashboard total).
/// 2. **Title** — screen/app identity and section headers.
/// 3. **Body** — primary reading text (row titles, form values).
/// 4. **Support** — secondary/metadata text (dates, subtitles, helper copy).
/// 5. **Micro** — the smallest labels (badges, tab bar, timestamps).
public enum Typography {
    // MARK: Display — the figure a screen is built around.

    /// Amount-entry fields (add/edit expense, recurring rule).
    public static let display = Font.lato(43, weight: .bold, relativeTo: .largeTitle)
    /// The dashboard's "spent this month" figure.
    public static let heroNumber = Font.lato(36, weight: .bold, relativeTo: .largeTitle)
    /// The budget editor's overall-amount field.
    public static let budgetNumber = Font.lato(32, weight: .bold, relativeTo: .largeTitle)

    // MARK: Title — identity and section structure.

    /// App name / screen title.
    public static let largeTitle = Font.lato(25, weight: .bold, relativeTo: .title)
    /// The currency symbol/code beside an amount field.
    public static let currencyPrefix = Font.lato(21, weight: .medium, relativeTo: .title2)
    /// The splash screen's cascading "SPENDLY" wordmark.
    public static let wordmark = Font.lato(19, weight: .bold, relativeTo: .title3)
    /// Section headers ("Budget", "Last 6 months", …).
    public static let headline = Font.lato(16, weight: .semibold, relativeTo: .headline)

    // MARK: Body — primary reading text.

    public static let body = Font.lato(15, weight: .regular, relativeTo: .body)
    public static let bodyMedium = Font.lato(15, weight: .medium, relativeTo: .body)
    public static let bodySemibold = Font.lato(15, weight: .semibold, relativeTo: .body)

    // MARK: Support — secondary and metadata text.

    public static let subheadline = Font.lato(13, weight: .medium, relativeTo: .subheadline)
    public static let subheadlineSemibold = Font.lato(13, weight: .semibold, relativeTo: .subheadline)
    public static let footnote = Font.lato(12, weight: .regular, relativeTo: .footnote)
    public static let footnoteMedium = Font.lato(12, weight: .medium, relativeTo: .footnote)
    public static let footnoteSemibold = Font.lato(12, weight: .semibold, relativeTo: .footnote)

    // MARK: Micro — the smallest labels.

    public static let caption = Font.lato(11, weight: .medium, relativeTo: .caption)
    public static let caption2 = Font.lato(10, weight: .medium, relativeTo: .caption2)

    /// Navigation bar titles and tab bar labels are UIKit chrome SwiftUI's `Font` can't reach;
    /// this puts them on Lato too, so the one call from `SpendlyApp.init()` finishes the type
    /// system everywhere, not just on screen content.
    public static func configureGlobalAppearance() {
        #if os(iOS)
        // A custom UIKit appearance object stops inheriting the window's tint for its "selected"
        // state, so the accent color has to be named explicitly here or both bars fall back to
        // system blue instead of AccentColor.
        let tint = UIColor(named: "AccentColor") ?? .systemGreen
        let largeTitleFont = UIFont(name: "Lato-Bold", size: 30) ?? .systemFont(ofSize: 30, weight: .bold)
        let titleFont = UIFont(name: "Lato-SemiBold", size: 15) ?? .systemFont(ofSize: 15, weight: .semibold)
        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithDefaultBackground()
        navAppearance.titleTextAttributes = [.font: titleFont]
        navAppearance.largeTitleTextAttributes = [.font: largeTitleFont]
        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
        UINavigationBar.appearance().compactAppearance = navAppearance
        UINavigationBar.appearance().tintColor = tint

        let tabFont = UIFont(name: "Lato-Medium", size: 10) ?? .systemFont(ofSize: 10, weight: .medium)
        let itemAppearance = UITabBarItemAppearance()
        itemAppearance.normal.titleTextAttributes = [.font: tabFont]
        itemAppearance.selected.titleTextAttributes = [.font: tabFont, .foregroundColor: tint]
        itemAppearance.selected.iconColor = tint
        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithDefaultBackground()
        tabAppearance.stackedLayoutAppearance = itemAppearance
        tabAppearance.inlineLayoutAppearance = itemAppearance
        tabAppearance.compactInlineLayoutAppearance = itemAppearance
        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance
        UITabBar.appearance().tintColor = tint
        #endif
    }
}

/// The one "tap feedback" animation used across rows, chips and icon buttons: a fast, small
/// scale-down. Deliberately understated rather than bouncy, per the brief for minimal animation.
public struct PressableStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Filled, full-width call-to-action button (Save, Sign in, …). Kept deliberately compact —
/// full width for a confident tap target, but no taller or heavier than it needs to be.
public struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color
    @Environment(\.isEnabled) private var isEnabled

    public init(tint: Color = .brand) { self.tint = tint }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.subheadlineSemibold)
            .foregroundStyle(.white)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(isEnabled ? tint : Color.gray.opacity(0.4),
                       in: RoundedRectangle(cornerRadius: Metrics.chipCorner, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Full-width, same footprint as `PrimaryButtonStyle`, but tonal rather than filled — for a
/// screen's one secondary action (Sign out) that shouldn't compete with the primary CTA.
public struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color

    public init(tint: Color = .brand) { self.tint = tint }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.subheadlineSemibold)
            .foregroundStyle(tint)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: Metrics.chipCorner, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Compact, capsule-shaped button that hugs its content instead of stretching full-width — used
/// for secondary actions inside empty states ("Clear filter", "Add recurring expense") where a
/// full-width `PrimaryButtonStyle` would be too heavy.
public struct PillButtonStyle: ButtonStyle {
    var tint: Color
    var filled: Bool

    public init(tint: Color = .brand, filled: Bool = true) {
        self.tint = tint
        self.filled = filled
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.footnoteSemibold)
            .foregroundStyle(filled ? Color.white : tint)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(filled ? tint : tint.opacity(0.12), in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// A round icon-only button (close, chevrons, …) with a soft background instead of a bare glyph.
public struct IconButtonStyle: ButtonStyle {
    var size: CGFloat

    public init(size: CGFloat = 32) { self.size = size }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size * 0.44, weight: .semibold))
            .frame(width: size, height: size)
            .background(Color.cardSurface, in: Circle())
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// A color per category, used sparingly (icon circles, chart series) so the rest of the app stays
/// to one accent — enough to scan a list or chart by color without the whole UI turning into a
/// rainbow. Drawn from the same botanical/ocean/amber family as the brand palette.
public extension ExpenseCategory {
    var color: Color {
        switch self {
        case .food: Color(light: 0x7C5800, dark: 0xF5C25C)
        case .transport: Color(light: 0x004B73, dark: 0x94CCFD)
        case .shopping: Color(light: 0x0F6B4E, dark: 0x86D7B3)
        case .bills: Color(light: 0x51625A, dark: 0xB8CBC1)
        case .health: Color(light: 0x8C3A3A, dark: 0xE8A6A6)
        case .entertainment: Color(light: 0x6B4C9A, dark: 0xC9B6ED)
        case .other: Color(light: 0x707B74, dark: 0xC2C8C4)
        }
    }
}

/// Category icon in its own tinted circle — the one recurring "glyph" used on expense rows,
/// recurring-rule rows and the category picker.
public struct CategoryIcon: View {
    let category: ExpenseCategory
    var size: CGFloat

    public init(category: ExpenseCategory, size: CGFloat = 40) {
        self.category = category
        self.size = size
    }

    public var body: some View {
        Image(systemName: category.symbol)
            .font(.system(size: size * 0.42, weight: .medium))
            .foregroundStyle(category.color)
            .frame(width: size, height: size)
            .background(category.color.opacity(0.15), in: Circle())
    }
}

/// A consistent "nothing here yet" state used across every list/chart screen: icon in a tinted
/// circle, title, description, and an optional call to action — so every empty screen in the app
/// reads the same way instead of each one improvising its own layout.
public struct EmptyStateCard: View {
    let symbol: String
    let title: String
    let description: String
    var actionTitle: String?
    var action: (() -> Void)?

    public init(symbol: String, title: String, description: String,
               actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.symbol = symbol
        self.title = title
        self.description = description
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Color.brand)
                .frame(width: 56, height: 56)
                .background(Color.brand.opacity(0.12), in: Circle())
            Text(title).font(Typography.bodySemibold)
            Text(description)
                .font(Typography.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(PillButtonStyle())
                    .padding(.top, 4)
            }
        }
        .padding(.vertical, 32).padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .cardStyle()
    }
}

/// A minimal, theme-matched error banner — used everywhere an operation fails instead of a mix
/// of the system's default `.alert` styling and plain red text, so every failure reads the same
/// way across the app.
public struct ErrorBanner: View {
    let message: String
    var dismiss: (() -> Void)?

    public init(_ message: String, dismiss: (() -> Void)? = nil) {
        self.message = message
        self.dismiss = dismiss
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .medium))
                .padding(.top, 1)
            Text(message)
                .font(Typography.footnoteMedium)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let dismiss {
                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(PressableStyle())
            }
        }
        .foregroundStyle(Color.dangerColor)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.dangerColor.opacity(0.12), in: RoundedRectangle(cornerRadius: Metrics.chipCorner, style: .continuous))
    }
}
