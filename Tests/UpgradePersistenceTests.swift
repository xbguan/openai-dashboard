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
            for url in [configStore.fileURL,
                        configStore.credentials.directory.appendingPathComponent("admin.enc"),
                        configStore.credentials.directory.appendingPathComponent("local.key")] {
                let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
                guard (attributes[.posixPermissions] as? Int) == 0o600 else {
                    throw UpgradeTestFailure(description: "Unexpected permissions for \(url.lastPathComponent)")
                }
            }
        default:
            throw UpgradeTestFailure(description: "Expected seed or verify")
        }
        print("PASS UpgradePersistenceTests \(CommandLine.arguments.last!)")
    }
}
