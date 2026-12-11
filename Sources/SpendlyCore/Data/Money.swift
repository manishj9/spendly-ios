import Foundation

public enum Money {
    public static func format(minor: Int, currencyCode: String = "INR",
                              locale: Locale = Locale(identifier: "en_IN")) -> String {
        (Decimal(minor) / 100).formatted(.currency(code: currencyCode).locale(locale))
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
