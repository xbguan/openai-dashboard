import Foundation
import WebKit

@MainActor
final class WebSessionController: NSObject, WKHTTPCookieStoreObserver {
    let dataStore: WKWebsiteDataStore

    private let storage: WebSessionStore
    private var prepared = false
    private var restoring = false
    private var clearing = false
    private var autosaveTask: Task<Void, Never>?

    init(directory: URL, kind: WebSessionKind) {
        dataStore = .nonPersistent()
        storage = WebSessionStore(directory: directory, kind: kind)
        super.init()
        dataStore.httpCookieStore.add(self)
    }

    func prepare() async throws {
        guard !prepared else { return }
        restoring = true
        defer { restoring = false }
        for cookie in try storage.load() {
            await dataStore.httpCookieStore.setCookie(cookie)
        }
        prepared = true
    }

    func persist() async throws {
        guard !clearing else { return }
        let cookies = await dataStore.httpCookieStore.allCookies()
        try storage.save(cookies: cookies)
    }

    func clear() async {
        clearing = true
        autosaveTask?.cancel()
        autosaveTask = nil
        await withCheckedContinuation { continuation in
            dataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                 modifiedSince: .distantPast) {
                continuation.resume()
            }
        }
        _ = storage.delete()
        prepared = true
        clearing = false
    }

    func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
        guard !restoring, !clearing else { return }
        autosaveTask?.cancel()
        autosaveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled, let self else { return }
            do {
                try await self.persist()
            } catch {
                NSLog("OpenAIBar: failed to persist web session: \(error)")
            }
        }
    }
}
