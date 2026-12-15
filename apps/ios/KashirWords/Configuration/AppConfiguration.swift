import Foundation

/// Build-configuration values (from `apps/ios/Config/*.xcconfig` via Info.plist). Never
/// hard-coded in Swift: Debug points at the local development API, Release has no URL until a
/// real deployment exists, which keeps remote content switched off.
struct AppConfiguration: Equatable, Sendable {
    static let apiBaseURLKey = "KWAPIBaseURL"

    var apiBaseURL: URL?

    init(apiBaseURL: URL?) {
        self.apiBaseURL = apiBaseURL
    }

    init(infoDictionary: [String: Any]) {
        let raw = (infoDictionary[Self.apiBaseURLKey] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        apiBaseURL = raw.isEmpty ? nil : URL(string: raw)
    }

    static func bundled(_ bundle: Bundle = .main) -> AppConfiguration {
        AppConfiguration(infoDictionary: bundle.infoDictionary ?? [:])
    }
}
