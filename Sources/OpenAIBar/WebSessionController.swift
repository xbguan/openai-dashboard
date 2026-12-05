import Foundation
import WebKit

@MainActor
final class WebSessionController: NSObject, WKHTTPCookieStoreObserver {
    let dataStore: WKWebsiteDataStore

    private let store: WebSessionStore
    private let legacyStoreProvider: () -> WKWebsiteDataStore
    private var preparationTask: Task<Void, Error>?
    private var saveTask: Task<Void, Never>?
    private var isPrepared = false
    private var isRestoring = false
    private var isClearing = false

    init(directory: URL, kind: WebSessionKind,
         legacyStoreProvider: @escaping () -> WKWebsiteDataStore) {
        dataStore = .nonPersistent()
        store = WebSessionStore(directory: directory, kind: kind)
        self.legacyStoreProvider = legacyStoreProvider
        super.init()
        dataStore.httpCookieStore.add(self)
    }

    deinit {
        saveTask?.cancel()
    }

    func prepare() async throws {
        guard !isPrepared else { return }
        if let preparationTask {
            try await preparationTask.value
            return
        }

        let task = Task { @MainActor in
            try await self.performPreparation()
        }
        preparationTask = task
        do {
            try await task.value
            preparationTask = nil
        } catch {
            preparationTask = nil
            throw error
        }
    }

    private func performPreparation() async throws {
        isRestoring = true
        defer { isRestoring = false }

        let cookies: [HTTPCookie]
        if store.hasCompletedMigration {
            cookies = try store.load()
        } else {
            let legacyCookies = await legacyStoreProvider().httpCookieStore.allCookies()
            if legacyCookies.isEmpty {
                cookies = try store.load()
            } else {
                try store.save(cookies: legacyCookies)
                cookies = try store.load()
            }
            try store.markMigrationCompleted()
        }

        for cookie in cookies {
            await dataStore.httpCookieStore.setCookie(cookie)
        }
        isPrepared = true
    }

    func persist() async throws {
        guard !isClearing else { return }
        let cookies = await dataStore.httpCookieStore.allCookies()
        try store.save(cookies: cookies)
    }

    func clear() async {
        if let preparationTask {
            _ = try? await preparationTask.value
        }
        isClearing = true
        saveTask?.cancel()
        saveTask = nil
        await withCheckedContinuation { continuation in
            dataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                 modifiedSince: .distantPast) {
                continuation.resume()
            }
        }
        _ = store.deleteArchive()
        do {
            try store.markMigrationCompleted()
        } catch {
            NSLog("OpenAIBar: failed to record cleared web session: \(error)")
        }
        isPrepared = true
        isClearing = false
    }

    func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
        guard !isRestoring, !isClearing else { return }
        scheduleSave()
    }

    private func scheduleSave() {
        guard isPrepared else { return }
        saveTask?.cancel()
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let self else { return }
            do {
                try await persist()
            } catch {
                NSLog("OpenAIBar: failed to persist web session: \(error)")
            }
        }
    }
}
