import Foundation

private let isFrench: Bool = {
    // Bundle.main follows the per-app language chosen in System Settings.
    let app = Bundle.main.bundleIdentifier == nil ? nil : Bundle.main.preferredLocalizations.first
    return (app ?? Locale.preferredLanguages.first ?? "en").hasPrefix("fr")
}()

/// Interface text: English first, then French.
public func tr(_ english: String, _ french: String) -> String { isFrench ? french : english }

/// A count and its noun. French keeps the singular for zero, English does not.
public func plural(_ n: Int, _ one: String, _ many: String, _ un: String, _ plusieurs: String) -> String {
    "\(n.formatted()) " + (isFrench ? (n < 2 ? un : plusieurs) : (n == 1 ? one : many))
}
