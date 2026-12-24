import Foundation

/// The language of app-owned copy. VITÆ ships in English only.
enum AppLanguage {
    /// English words with the device's regional conventions (24-hour clock, date order, decimal
    /// separator): a German device gets `en_DE`.
    static var activeLocale: Locale {
        guard let region = Locale.autoupdatingCurrent.region?.identifier else { return Locale(identifier: "en") }
        return Locale(identifier: "en_\(region)")
    }
}
