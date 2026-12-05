import Foundation

@main
enum WebSessionStoreTests {
    static func main() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("openai-dashboard-web-session-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let token = "secret-session-token"
        let accepted = try makeCookie(name: "__Secure-session", value: token,
                                      domain: ".openai.com", secure: true,
                                      httpOnly: true, sameSite: "Lax")
        let rejected = try makeCookie(name: "unrelated", value: "do-not-save",
                                      domain: ".example.com", secure: true,
                                      httpOnly: true, sameSite: nil)
        let store = WebSessionStore(directory: root, kind: .credit)

        try store.save(cookies: [accepted, rejected])

        precondition(store.hasArchive)
        let encrypted = try Data(contentsOf: store.archiveURL)
        precondition(encrypted.range(of: Data(token.utf8)) == nil,
                     "The session token must never appear in plaintext")
        let directoryPermissions = try permissions(of: root)
        let archivePermissions = try permissions(of: store.archiveURL)
        let keyPermissions = try permissions(of: store.keyURL)
        precondition(directoryPermissions == 0o700)
        precondition(archivePermissions == 0o600)
        precondition(keyPermissions == 0o600)

        let restored = try WebSessionStore(directory: root, kind: .credit).load()
        precondition(restored.count == 1)
        precondition(restored[0].name == accepted.name)
        precondition(restored[0].value == token)
        precondition(restored[0].domain == accepted.domain)
        precondition(restored[0].path == accepted.path)
        precondition(restored[0].isSecure)
        precondition(restored[0].isHTTPOnly)
        let restoredProperties: [HTTPCookiePropertyKey: Any] = restored[0].properties ?? [:]
        let restoredSameSite = restoredProperties[.sameSitePolicy] as? String
        precondition(restoredSameSite?.lowercased() == "lax")

        try store.markMigrationCompleted()
        precondition(store.hasCompletedMigration)
        let markerPermissions = try permissions(of: store.migrationMarkerURL)
        precondition(markerPermissions == 0o600)

        var damaged = encrypted
        damaged[damaged.count - 1] ^= 1
        try damaged.write(to: store.archiveURL)
        do {
            _ = try store.load()
            fatalError("Tampered session data must not decrypt")
        } catch {
        }

        precondition(store.deleteArchive())
        precondition(!store.hasArchive)
        precondition(store.hasCompletedMigration,
                     "Logout must not allow legacy cookies to be imported again")
        let cookiesAfterDelete = try store.load()
        precondition(cookiesAfterDelete.isEmpty)

        print("PASS WebSessionStoreTests")
    }

    private static func permissions(of url: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return attributes[.posixPermissions] as? Int ?? 0
    }

    private static func makeCookie(name: String, value: String, domain: String,
                                   secure: Bool, httpOnly: Bool,
                                   sameSite: String?) throws -> HTTPCookie {
        var properties: [HTTPCookiePropertyKey: Any] = [
            .name: name,
            .value: value,
            .domain: domain,
            .path: "/",
            .expires: Date().addingTimeInterval(86_400)
        ]
        if secure { properties[.secure] = "TRUE" }
        if httpOnly { properties[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }
        if let sameSite { properties[.sameSitePolicy] = sameSite }
        guard let cookie = HTTPCookie(properties: properties) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return cookie
    }
}
