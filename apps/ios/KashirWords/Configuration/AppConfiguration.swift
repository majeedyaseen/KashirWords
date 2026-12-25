import Foundation

/// Build-configuration values (from `apps/ios/Config/*.xcconfig` via Info.plist). Never
/// hard-coded in Swift: Debug points at the local development API, Release has no URL until a
/// real deployment exists, which keeps remote content switched off.
struct AppConfiguration: Equatable, Sendable {
    static let apiBaseURLKey = "KWAPIBaseURL"
    static let contentSyncKey = "KWContentSync"
    static let progressSyncKey = "KWProgressSync"

    var apiBaseURL: URL?
    /// Lessons published by the server replace the bundled ones. Off unless the build says `YES`.
    var usesServedContent: Bool
    /// Progress events are sent. They are queued either way. Off unless the build says `YES`.
    var sendsProgress: Bool

    init(apiBaseURL: URL?, usesServedContent: Bool = false, sendsProgress: Bool = false) {
        self.apiBaseURL = apiBaseURL
        self.usesServedContent = usesServedContent
        self.sendsProgress = sendsProgress
    }

    init(infoDictionary: [String: Any]) {
        let raw = (infoDictionary[Self.apiBaseURLKey] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        apiBaseURL = raw.isEmpty ? nil : URL(string: raw)
        usesServedContent = infoDictionary[Self.contentSyncKey] as? String == "YES"
        sendsProgress = infoDictionary[Self.progressSyncKey] as? String == "YES"
    }

    static func bundled(_ bundle: Bundle = .main) -> AppConfiguration {
        AppConfiguration(infoDictionary: bundle.infoDictionary ?? [:])
    }
}
