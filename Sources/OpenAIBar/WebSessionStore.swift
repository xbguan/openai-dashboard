import CryptoKit
import Foundation

enum WebSessionKind: String {
    case credit
    case subscription

    fileprivate var allowedDomains: [String] {
        switch self {
        case .credit:
            return ["openai.com"]
        case .subscription:
            return ["chatgpt.com", "openai.com"]
        }
    }

    fileprivate func accepts(_ cookie: HTTPCookie) -> Bool {
        let domain = cookie.domain.lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return allowedDomains.contains { domain == $0 || domain.hasSuffix(".\($0)") }
    }
}

/// Encrypted local archive for the cookies needed to restore an OpenAI web session.
/// The random key and ciphertext are owner-readable files and never use Keychain.
struct WebSessionStore {
    let directory: URL
    let kind: WebSessionKind

    var archiveURL: URL { directory.appendingPathComponent("\(kind.rawValue).enc") }
    var keyURL: URL { directory.appendingPathComponent("local.key") }
    var migrationMarkerURL: URL {
        directory.appendingPathComponent("\(kind.rawValue)-legacy-migration-v1")
    }
    var hasArchive: Bool { FileManager.default.fileExists(atPath: archiveURL.path) }
    var hasCompletedMigration: Bool {
        FileManager.default.fileExists(atPath: migrationMarkerURL.path)
    }

    private var authenticatedData: Data {
        Data("openai-dashboard-web-session:\(kind.rawValue):1".utf8)
    }

    func load() throws -> [HTTPCookie] {
        let file: Data
        do {
            file = try Data(contentsOf: archiveURL)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        }
        guard file.first == 1 else { throw CocoaError(.fileReadCorruptFile) }
        let sealed = try AES.GCM.SealedBox(combined: file.dropFirst())
        let data = try AES.GCM.open(sealed, using: readKey(),
                                    authenticating: authenticatedData)
        let archive = try JSONDecoder().decode(WebSessionArchive.self, from: data)
        guard archive.version == 1 else { throw CocoaError(.fileReadCorruptFile) }
        return archive.cookies.compactMap(\.cookie).filter(kind.accepts)
    }

    func save(cookies: [HTTPCookie]) throws {
        let accepted = cookies.filter(kind.accepts)
        guard !accepted.isEmpty else {
            _ = deleteArchive()
            return
        }
        try prepareDirectory()
        let archive = WebSessionArchive(version: 1, cookies: accepted.map(StoredWebCookie.init))
        let data = try JSONEncoder().encode(archive)
        let sealed = try AES.GCM.seal(data, using: try loadOrCreateKey(),
                                      authenticating: authenticatedData)
        guard let combined = sealed.combined else { throw CocoaError(.fileWriteUnknown) }
        try publish(Data([1]) + combined, to: archiveURL, replace: true)
    }

    func markMigrationCompleted() throws {
        try prepareDirectory()
        try publish(Data([1]), to: migrationMarkerURL, replace: true)
    }

    @discardableResult
    func deleteArchive() -> Bool {
        unlink(archiveURL.path) == 0 || errno == ENOENT
    }

    private func prepareDirectory() throws {
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o700],
                                              ofItemAtPath: directory.path)
    }

    private func readKey() throws -> SymmetricKey {
        let data = try Data(contentsOf: keyURL)
        guard data.count == 32 else { throw CocoaError(.fileReadCorruptFile) }
        return SymmetricKey(data: data)
    }

    private func loadOrCreateKey() throws -> SymmetricKey {
        do {
            return try readKey()
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            let bytes = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
            try publish(bytes, to: keyURL, replace: false)
            return try readKey()
        }
    }

    private func publish(_ data: Data, to url: URL, replace: Bool) throws {
        var template = Array(directory.appendingPathComponent(".write.XXXXXX").path.utf8CString)
        let descriptor = mkstemp(&template)
        guard descriptor >= 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        let temporary = String(cString: template)
        defer { unlink(temporary) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        try handle.write(contentsOf: data)
        try handle.synchronize()
        try handle.close()
        let result = replace ? rename(temporary, url.path) : link(temporary, url.path)
        if result != 0 && (replace || errno != EEXIST) {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o600],
                                              ofItemAtPath: url.path)
    }
}

private struct WebSessionArchive: Codable {
    let version: Int
    let cookies: [StoredWebCookie]
}

private struct StoredWebCookie: Codable {
    let name: String
    let value: String
    let domain: String
    let path: String
    let expiresAt: Date?
    let secure: Bool
    let httpOnly: Bool
    let sameSitePolicy: String?

    init(_ cookie: HTTPCookie) {
        name = cookie.name
        value = cookie.value
        domain = cookie.domain
        path = cookie.path
        expiresAt = cookie.expiresDate
        secure = cookie.isSecure
        httpOnly = cookie.isHTTPOnly
        sameSitePolicy = cookie.properties?[.sameSitePolicy] as? String
    }

    var cookie: HTTPCookie? {
        var properties: [HTTPCookiePropertyKey: Any] = [
            .name: name,
            .value: value,
            .domain: domain,
            .path: path
        ]
        if let expiresAt { properties[.expires] = expiresAt }
        if secure { properties[.secure] = "TRUE" }
        if httpOnly { properties[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }
        if let sameSitePolicy { properties[.sameSitePolicy] = sameSitePolicy }
        return HTTPCookie(properties: properties)
    }
}
