import Foundation

private struct UpgradeTestFailure: Error, CustomStringConvertible {
    let description: String
}

@main
enum UpgradePersistenceTests {
    static func main() {
        do {
            try run()
        } catch {
            fputs("FAIL UpgradePersistenceTests: \(error)\n", stderr)
            exit(1)
        }
    }

    private static func run() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let basePath = environment["UPGRADE_TEST_HOME"],
              basePath.hasPrefix("/private/tmp/openai-dashboard-upgrade-") else {
            throw UpgradeTestFailure(description: "Isolated upgrade test home required")
        }

        let configStore = ConfigStore(base: URL(fileURLWithPath: basePath, isDirectory: true))
        switch CommandLine.arguments.last {
        case "seed":
            var config = AppConfig()
            config.appearanceMode = .dark
            config.showInDock = true
            config.refreshMinutes = 30
            config.showCredit = false
            config.showSubscription = false
            config.hasConnectedSubscription = true
            guard configStore.credentials.save("dummy-upgrade-key"), configStore.save(config) else {
                throw UpgradeTestFailure(description: "Failed to seed upgrade fixture")
            }
        case "verify":
            let config = configStore.load()
            guard config.adminKey == "dummy-upgrade-key",
                  !config.credentialReadFailed,
                  config.appearanceMode == .dark,
                  config.showInDock,
                  config.refreshMinutes == 30,
                  !config.showCredit,
                  !config.showSubscription,
                  config.hasConnectedSubscription else {
                throw UpgradeTestFailure(description: "Configuration or credential changed during upgrade")
            }
            try verifyPermissions(configStore, includeEncryptedCredential: true)
        case "replace":
            var config = configStore.load()
            config.appearanceMode = .light
            config.showInDock = false
            config.refreshMinutes = 15
            guard configStore.credentials.save("dummy-replacement-key"),
                  configStore.save(config) else {
                throw UpgradeTestFailure(description: "Failed to replace upgrade fixture")
            }
        case "verify-replacement":
            let config = configStore.load()
            guard config.adminKey == "dummy-replacement-key",
                  !config.credentialReadFailed,
                  config.appearanceMode == .light,
                  !config.showInDock,
                  config.refreshMinutes == 15 else {
                throw UpgradeTestFailure(description: "Replacement credential or settings did not survive restart")
            }
            try verifyPermissions(configStore, includeEncryptedCredential: true)
        case "clear":
            var config = configStore.load()
            guard configStore.credentials.delete() else {
                throw UpgradeTestFailure(description: "Failed to clear upgrade fixture credential")
            }
            config.adminKey = ""
            guard configStore.save(config) else {
                throw UpgradeTestFailure(description: "Failed to save cleared upgrade fixture")
            }
        case "verify-cleared":
            let config = configStore.load()
            let encryptedCredential = configStore.credentials.directory
                .appendingPathComponent("admin.enc")
            guard config.adminKey.isEmpty,
                  !config.credentialReadFailed,
                  config.appearanceMode == .light,
                  !config.showInDock,
                  config.refreshMinutes == 15,
                  !FileManager.default.fileExists(atPath: encryptedCredential.path) else {
                throw UpgradeTestFailure(description: "Cleared credential or settings changed after restart")
            }
            try verifyPermissions(configStore, includeEncryptedCredential: false)
        default:
            throw UpgradeTestFailure(description: "Unknown upgrade test phase")
        }
        print("PASS UpgradePersistenceTests \(CommandLine.arguments.last!)")
    }

    private static func verifyPermissions(_ configStore: ConfigStore,
                                          includeEncryptedCredential: Bool) throws {
        var urls = [configStore.fileURL,
                    configStore.credentials.directory.appendingPathComponent("local.key")]
        if includeEncryptedCredential {
            urls.append(configStore.credentials.directory.appendingPathComponent("admin.enc"))
        }
        for url in urls {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard (attributes[.posixPermissions] as? Int) == 0o600 else {
                throw UpgradeTestFailure(description: "Unexpected permissions for \(url.lastPathComponent)")
            }
        }
    }
}
