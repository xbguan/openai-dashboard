import AppKit
import Foundation
import WebKit

@main
enum WebSessionControllerTests {
    @MainActor
    static func main() async throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("openai-dashboard-web-controller-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        _ = NSApplication.shared

        let first = WebSessionController(directory: root, kind: .subscription)
        let firstConfiguration = WKWebViewConfiguration()
        firstConfiguration.websiteDataStore = first.dataStore
        let firstView = WKWebView(frame: .zero, configuration: firstConfiguration)
        firstView.loadHTMLString("<html></html>", baseURL: URL(string: "https://chatgpt.com"))
        try await Task.sleep(for: .milliseconds(500))
        precondition(!first.dataStore.isPersistent,
                     "WebKit must not create a persistent WebCrypto master key")
        let cookie = try makeCookie()
        await first.dataStore.httpCookieStore.setCookie(cookie)
        let inMemory = await first.dataStore.httpCookieStore.allCookies()
        precondition(inMemory.count == 1, "Expected one in-memory cookie, got \(inMemory.count)")
        try await Task.sleep(for: .milliseconds(600))
        let saved = try WebSessionStore(directory: root, kind: .subscription).load()
        precondition(saved.count == 1,
                     "Cookie changes must be encrypted automatically, got \(saved.count)")

        let relaunched = WebSessionController(directory: root, kind: .subscription)
        let relaunchedConfiguration = WKWebViewConfiguration()
        relaunchedConfiguration.websiteDataStore = relaunched.dataStore
        let relaunchedView = WKWebView(frame: .zero, configuration: relaunchedConfiguration)
        relaunchedView.loadHTMLString("<html></html>", baseURL: URL(string: "https://chatgpt.com"))
        try await Task.sleep(for: .milliseconds(500))
        try await relaunched.prepare()
        let restored = await relaunched.dataStore.httpCookieStore.allCookies()
        precondition(restored.count == 1,
                     "Expected one restored cookie, got \(restored.map { "\($0.name)@\($0.domain)" })")
        precondition(restored[0].name == cookie.name)
        precondition(restored[0].value == cookie.value)

        await relaunched.clear()
        let afterClear = await relaunched.dataStore.httpCookieStore.allCookies()
        precondition(afterClear.isEmpty)
        let stored = try WebSessionStore(directory: root, kind: .subscription).load()
        precondition(stored.isEmpty)

        print("PASS WebSessionControllerTests")
    }

    private static func makeCookie() throws -> HTTPCookie {
        guard let cookie = HTTPCookie(properties: [
            .name: "session-test",
            .value: "restart-safe-token",
            .domain: "chatgpt.com",
            .path: "/",
            .expires: Date().addingTimeInterval(86_400),
            .secure: "TRUE",
            HTTPCookiePropertyKey("HttpOnly"): "TRUE"
        ]) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return cookie
    }

}
