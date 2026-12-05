import AppKit
import Foundation
import WebKit

private struct TestFailure: Error, CustomStringConvertible {
    let description: String
}

@MainActor
private final class NavigationWaiter: NSObject, WKNavigationDelegate {
    private var continuation: CheckedContinuation<Void, Error>?

    func load(_ url: URL, in webView: WKWebView) async throws {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            webView.navigationDelegate = self
            webView.load(URLRequest(url: url))
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        continuation?.resume()
        continuation = nil
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        continuation?.resume(throwing: error)
        continuation = nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        continuation?.resume(throwing: error)
        continuation = nil
    }
}

@main
@MainActor
struct PersistentWebSessionTests {
    private static let testIdentifier = UUID(uuidString: "6A799D93-4262-4A91-AE9E-8AD19DDCF054")!
    private static let port = 18_765

    private enum StoreKind: String {
        case `default`
        case named

        @MainActor
        var store: WKWebsiteDataStore {
            switch self {
            case .default:
                return .default()
            case .named:
                return WKWebsiteDataStore(forIdentifier: testIdentifier)
            }
        }
    }

    static func main() async {
        do {
            try await run()
        } catch {
            fputs("FAIL PersistentWebSessionTests: \(error)\n", stderr)
            exit(1)
        }
    }

    private static func run() async throws {
        _ = NSApplication.shared
        guard CommandLine.arguments.count == 3,
              let kind = StoreKind(rawValue: CommandLine.arguments[2]) else {
            throw TestFailure(description: "Expected seed|verify|cleanup and default|named")
        }

        let store = kind.store
        guard store.isPersistent else {
            throw TestFailure(description: "\(kind.rawValue) WebKit store is not persistent")
        }

        switch CommandLine.arguments[1] {
        case "seed":
            try await withServer {
                let webView = makeWebView(store: store)
                let waiter = NavigationWaiter()
                try await waiter.load(url(path: "/seed"), in: webView)
                try await waiter.load(url(path: "/verify"), in: webView)
                guard try await bodyText(in: webView) == "has-cookie" else {
                    throw TestFailure(description: "Cookie was not available after seeding")
                }
            }
            // WebKit flushes a named store after its last web view is released.
            try await Task.sleep(for: .seconds(2))
            print("PASS PersistentWebSessionTests seed \(kind.rawValue)")
        case "verify":
            try await withServer {
                let webView = makeWebView(store: store)
                let waiter = NavigationWaiter()
                try await waiter.load(url(path: "/verify"), in: webView)
                guard try await bodyText(in: webView) == "has-cookie" else {
                    throw TestFailure(description: "Cookie did not survive process restart")
                }
            }
            print("PASS PersistentWebSessionTests verify \(kind.rawValue)")
        case "cleanup":
            try await cleanup(kind: kind, store: store)
            print("PASS PersistentWebSessionTests cleanup \(kind.rawValue)")
        default:
            throw TestFailure(description: "Expected seed, verify, or cleanup")
        }
    }

    private static func makeWebView(store: WKWebsiteDataStore) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = store
        return WKWebView(frame: NSRect(x: 0, y: 0, width: 320, height: 240),
                         configuration: configuration)
    }

    private static func url(path: String) -> URL {
        URL(string: "http://127.0.0.1:\(port)\(path)")!
    }

    private static func bodyText(in webView: WKWebView) async throws -> String {
        let value = try await webView.evaluateJavaScript("document.body.innerText")
        return (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private static func cleanup(kind: StoreKind, store: WKWebsiteDataStore) async throws {
        switch kind {
        case .default:
            await withCheckedContinuation { continuation in
                store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                 modifiedSince: .distantPast) {
                    continuation.resume()
                }
            }
        case .named:
            try await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<Void, Error>) in
                WKWebsiteDataStore.remove(forIdentifier: testIdentifier) { error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume()
                    }
                }
            }
        }
    }

    private static func withServer(_ operation: () async throws -> Void) async throws {
        let server = Process()
        let output = Pipe()
        server.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        server.arguments = ["-c", serverScript]
        server.standardOutput = output
        server.standardError = output
        try server.run()

        let ready = output.fileHandleForReading.readData(ofLength: 6)
        guard String(data: ready, encoding: .utf8) == "READY\n" else {
            server.terminate()
            throw TestFailure(description: "Local HTTP server did not start")
        }

        defer {
            server.terminate()
            server.waitUntilExit()
        }
        try await operation()
    }

    private static let serverScript = #"""
from http.server import BaseHTTPRequestHandler, HTTPServer

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        if self.path == "/seed":
            self.send_header("Set-Cookie", "restart-test=survives-process-restart; Max-Age=3600; Path=/; SameSite=Lax")
        self.end_headers()
        cookie = self.headers.get("Cookie", "")
        body = b"has-cookie" if "restart-test=survives-process-restart" in cookie else b"no-cookie"
        self.wfile.write(body)

    def log_message(self, format, *args):
        pass

server = HTTPServer(("127.0.0.1", 18765), Handler)
print("READY", flush=True)
server.serve_forever()
"""#
}
