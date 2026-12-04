import AppKit
import Foundation
import WebKit

@main
enum PersistentWebSessionTests {
    private static let testIdentifier = UUID(uuidString: "6A799D93-4262-4A91-AE9E-8AD19DDCF054")!

    @MainActor
    static func main() async throws {
        _ = NSApplication.shared
        guard CommandLine.arguments.count == 2 else {
            fatalError("Expected seed, verify, or cleanup")
        }

        precondition(WebSessionDataStores.credit.isPersistent,
                     "API balance must use persistent WebKit storage")
        precondition(WebSessionDataStores.subscription.isPersistent,
                     "ChatGPT subscription must use persistent WebKit storage")

        switch CommandLine.arguments[1] {
        case "seed":
            try? await WKWebsiteDataStore.remove(forIdentifier: testIdentifier)
            let store = WebSessionDataStores.persistent(identifier: testIdentifier)
            let view = makeWebView(store: store)
            view.loadHTMLString("<html></html>", baseURL: URL(string: "https://chatgpt.com"))
            try await Task.sleep(for: .milliseconds(500))
            await store.httpCookieStore.setCookie(try makeCookie())
            let saved = await store.httpCookieStore.allCookies()
            precondition(saved.contains { $0.name == "restart-test" })
            try await Task.sleep(for: .seconds(1))
            print("PASS PersistentWebSessionTests seed")
        case "verify":
            let store = WebSessionDataStores.persistent(identifier: testIdentifier)
            let view = makeWebView(store: store)
            view.loadHTMLString("<html></html>", baseURL: URL(string: "https://chatgpt.com"))
            try await Task.sleep(for: .milliseconds(500))
            let restored = await store.httpCookieStore.allCookies()
            precondition(restored.contains {
                $0.name == "restart-test" && $0.value == "survives-process-restart"
            }, "Persistent WebKit cookie did not survive process restart")
            print("PASS PersistentWebSessionTests verify")
        case "cleanup":
            try await WKWebsiteDataStore.remove(forIdentifier: testIdentifier)
            print("PASS PersistentWebSessionTests cleanup")
        default:
            fatalError("Expected seed, verify, or cleanup")
        }
    }

    private static func makeWebView(store: WKWebsiteDataStore) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = store
        return WKWebView(frame: .zero, configuration: configuration)
    }

    private static func makeCookie() throws -> HTTPCookie {
        guard let cookie = HTTPCookie(properties: [
            .name: "restart-test",
            .value: "survives-process-restart",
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
