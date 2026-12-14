import Foundation

public enum Money {
    /// The currency monthly totals and budgets are scoped to — this app doesn't fetch exchange
    /// rates, so cross-currency amounts are never summed together. Foreign-currency expenses are
    /// still logged and shown correctly in their own currency; they just sit outside those totals.
    public static let homeCurrency = "INR"

    /// Curated, not exhaustive: the currencies someone mostly spending in `homeCurrency` is likely
    /// to need occasionally (travel, a foreign subscription), offered in the currency picker.
    public static let supportedCurrencyCodes = ["INR", "USD", "EUR", "GBP", "JPY", "AED", "SGD", "AUD"]

    /// Indian numbering (lakh/crore grouping) for the home currency; standard international
    /// grouping for everything else, so a USD amount doesn't render with INR-style commas.
    private static func defaultLocale(for currencyCode: String) -> Locale {
        currencyCode == homeCurrency ? Locale(identifier: "en_IN") : Locale(identifier: "en_US")
    }

    public static func format(minor: Int, currencyCode: String = homeCurrency, locale: Locale? = nil) -> String {
        (Decimal(minor) / 100).formatted(.currency(code: currencyCode).locale(locale ?? defaultLocale(for: currencyCode)))
    }

    /// Parses user input such as "250", "1,250.50" into minor units. Returns nil if invalid or not positive.
    public static func minorUnits(from text: String) -> Int? {
        let cleaned = text.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)
        guard cleaned.range(of: #"^\d+(\.\d{1,2})?$"#, options: .regularExpression) != nil,
              let value = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")),
              value > 0 else { return nil }
        var scaled = value * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        return NSDecimalNumber(decimal: rounded).intValue
    }
}
