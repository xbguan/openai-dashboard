import Foundation

enum QAApplicationSupport {
    static let argument = "--qa-application-support"
    static let markerName = ".openai-dashboard-qa-application-support"

    enum ResolutionError: Error {
        case missingPath
        case invalidPath
    }

    struct Selection {
        let baseURL: URL
        let shouldPersist: Bool
    }

    static func resolve(arguments: [String],
                        bundleURL: URL,
                        markerContents: String?) throws -> Selection? {
        if let index = arguments.firstIndex(of: argument) {
            guard index + 1 < arguments.count else { throw ResolutionError.missingPath }
            let baseURL = try validatedBase(arguments[index + 1])
            return Selection(baseURL: baseURL, shouldPersist: isTemporary(bundleURL))
        }

        guard isTemporary(bundleURL), let markerContents else { return nil }
        let path = markerContents.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !path.isEmpty else { throw ResolutionError.invalidPath }
        return Selection(baseURL: try validatedBase(path), shouldPersist: false)
    }

    static func markerURL(for bundleURL: URL) -> URL {
        bundleURL.deletingLastPathComponent().appendingPathComponent(markerName)
    }

    private static func validatedBase(_ path: String) throws -> URL {
        let url = URL(fileURLWithPath: path, isDirectory: true)
            .standardizedFileURL.resolvingSymlinksInPath()
        guard isTemporary(url) else { throw ResolutionError.invalidPath }
        return url
    }

    private static func isTemporary(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.resolvingSymlinksInPath().path
        let temporaryRoot = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
            .standardizedFileURL.resolvingSymlinksInPath().path
        return path == temporaryRoot || path.hasPrefix("\(temporaryRoot)/")
    }
}
