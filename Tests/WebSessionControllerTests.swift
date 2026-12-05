import AppKit
import Foundation
import WebKit

@main
enum WebSessionControllerTests {
    @MainActor
    static func main() async throws {
        _ = NSApplication.shared
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("openai-dashboard-web-controller-\(UUID().uuidString)", isDirectory: true)
        let legacyID = UUID()
        let legacyStore = WKWebsiteDataStore(forIdentifier: legacyID)
        defer {
            try? FileManager.default.removeItem(at: root)
            Task { try? await WKWebsiteDataStore.remove(forIdentifier: legacyID) }
        }

        let legacyCookie = try makeCookie(name: "legacy-session", value: "migrated-token")
        await legacyStore.httpCookieStore.setCookie(legacyCookie)

        var legacyProviderCalls = 0
        let first = WebSessionController(directory: root, kind: .subscription) {
            legacyProviderCalls += 1
            return legacyStore
        }
        precondition(!first.dataStore.isPersistent,
                     "Runtime WebKit must not create or access a WebCrypto master key")
        async let firstPreparation: Void = first.prepare()
        async let concurrentPreparation: Void = first.prepare()
        try await firstPreparation
        try await concurrentPreparation
        let migrated = await first.dataStore.httpCookieStore.allCookies()
        precondition(migrated.contains { $0.name == "legacy-session" && $0.value == "migrated-token" })
        precondition(legacyProviderCalls == 1)
        precondition(WebSessionStore(directory: root, kind: .subscription).hasCompletedMigration)

        let currentCookie = try makeCookie(name: "current-session", value: "restart-safe-token")
        await first.dataStore.httpCookieStore.setCookie(currentCookie)
        try await Task.sleep(for: .milliseconds(700))

        let second = WebSessionController(directory: root, kind: .subscription) {
            legacyProviderCalls += 1
            return legacyStore
        }
        try await second.prepare()
        let restored = await second.dataStore.httpCookieStore.allCookies()
        precondition(restored.contains { $0.name == "legacy-session" && $0.value == "migrated-token" })
        precondition(restored.contains { $0.name == "current-session" && $0.value == "restart-safe-token" })
        precondition(legacyProviderCalls == 1,
                     "Completed migration must never reopen the persistent WebKit store")

        await second.clear()
        let third = WebSessionController(directory: root, kind: .subscription) {
            legacyProviderCalls += 1
            return legacyStore
        }
        try await third.prepare()
        let afterLogout = await third.dataStore.httpCookieStore.allCookies()
        precondition(afterLogout.isEmpty)
        precondition(legacyProviderCalls == 1,
                     "Logout must not import cookies from the legacy store again")

        let preemptiveRoot = root.appendingPathComponent("preemptive-logout", isDirectory: true)
        var preemptiveProviderCalls = 0
        let preemptiveLogout = WebSessionController(directory: preemptiveRoot, kind: .subscription) {
            preemptiveProviderCalls += 1
            return legacyStore
        }
        await preemptiveLogout.clear()
        let afterPreemptiveLogout = WebSessionController(directory: preemptiveRoot,
                                                         kind: .subscription) {
            preemptiveProviderCalls += 1
            return legacyStore
        }
        try await afterPreemptiveLogout.prepare()
        let preemptiveCookies = await afterPreemptiveLogout.dataStore.httpCookieStore.allCookies()
        precondition(preemptiveCookies.isEmpty)
        precondition(preemptiveProviderCalls == 0,
                     "Logout before preparation must permanently suppress legacy import")

        print("PASS WebSessionControllerTests")
    }

    private static func makeCookie(name: String, value: String) throws -> HTTPCookie {
        guard let cookie = HTTPCookie(properties: [
            .name: name,
            .value: value,
            .domain: ".chatgpt.com",
            .path: "/",
            .expires: Date().addingTimeInterval(86_400),
            .secure: "TRUE",
            HTTPCookiePropertyKey("HttpOnly"): "TRUE",
            .sameSitePolicy: "Lax"
        ]) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return cookie
    }
}
