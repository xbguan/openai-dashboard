import Foundation

@main
enum WebSessionStoreTests {
    static func main() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("openai-dashboard-web-session-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let token = "secret-session-token"
        let cookie = try makeCookie(name: "__Secure-session", value: token,
                                    domain: ".openai.com", secure: true, httpOnly: true)
        let rejected = try makeCookie(name: "unrelated", value: "do-not-save",
                                      domain: ".example.com", secure: true, httpOnly: true)
        let store = WebSessionStore(directory: root, kind: .credit)

        try store.save(cookies: [cookie, rejected])

        let encrypted = try Data(contentsOf: store.fileURL)
        precondition(encrypted.range(of: Data(token.utf8)) == nil,
                     "The session token must never appear in plaintext")
        let fileAttributes = try FileManager.default.attributesOfItem(atPath: store.fileURL.path)
        let keyAttributes = try FileManager.default.attributesOfItem(atPath: store.keyURL.path)
        precondition((fileAttributes[.posixPermissions] as? Int) == 0o600)
        precondition((keyAttributes[.posixPermissions] as? Int) == 0o600)

        let afterRestart = WebSessionStore(directory: root, kind: .credit)
        let restored = try afterRestart.load()
        precondition(restored.count == 1)
        precondition(restored[0].name == cookie.name)
        precondition(restored[0].value == token)
        precondition(restored[0].domain == cookie.domain)
        precondition(restored[0].path == cookie.path)
        precondition(restored[0].isSecure)
        precondition(restored[0].isHTTPOnly)

        var damaged = encrypted
        damaged[damaged.count - 1] ^= 1
        try damaged.write(to: store.fileURL)
        do {
            _ = try afterRestart.load()
            fatalError("Tampered session data must not decrypt")
        } catch {
        }

        precondition(store.delete())
        let afterDelete = try store.load()
        precondition(afterDelete.isEmpty)

        print("PASS WebSessionStoreTests")
    }

    private static func makeCookie(name: String, value: String, domain: String,
                                   secure: Bool, httpOnly: Bool) throws -> HTTPCookie {
        var properties: [HTTPCookiePropertyKey: Any] = [
            .name: name,
            .value: value,
            .domain: domain,
            .path: "/"
        ]
        if secure { properties[.secure] = "TRUE" }
        if httpOnly { properties[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }
        guard let cookie = HTTPCookie(properties: properties) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return cookie
    }
}
