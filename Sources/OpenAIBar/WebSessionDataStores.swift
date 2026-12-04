import Foundation
import WebKit

@MainActor
enum WebSessionDataStores {
    private static let subscriptionIdentifier = UUID(
        uuidString: "B27C8B49-EC7A-4E5F-A5D8-2AC31F02773B"
    )!

    static let credit = WKWebsiteDataStore.default()
    static let subscription = persistent(identifier: subscriptionIdentifier)

    static func persistent(identifier: UUID) -> WKWebsiteDataStore {
        WKWebsiteDataStore(forIdentifier: identifier)
    }
}
