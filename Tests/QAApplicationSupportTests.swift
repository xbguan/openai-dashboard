import Foundation

@main
enum QAApplicationSupportTests {
    static func main() throws {
        let temporaryRoot = URL(fileURLWithPath: "/private/tmp/openai-dashboard-qa-\(UUID().uuidString)")
        let temporaryApp = temporaryRoot.appendingPathComponent("app/OpenAI 仪表盘.app")
        let qaBase = temporaryRoot.appendingPathComponent("config").path
        try FileManager.default.createDirectory(at: temporaryApp, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: qaBase, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporaryRoot) }

        let initial = try QAApplicationSupport.resolve(
            arguments: ["OpenAIBar", "--qa-application-support", qaBase],
            bundleURL: temporaryApp,
            markerContents: nil
        )
        let canonicalBase = URL(fileURLWithPath: qaBase, isDirectory: true)
            .standardizedFileURL.resolvingSymlinksInPath().path
        precondition(initial?.baseURL.path == canonicalBase)
        precondition(initial?.shouldPersist == true,
                     "A temporary test app must persist its QA path for Sparkle relaunch")

        let relaunched = try QAApplicationSupport.resolve(
            arguments: ["OpenAIBar"],
            bundleURL: temporaryApp,
            markerContents: qaBase
        )
        precondition(relaunched?.baseURL.path == canonicalBase,
                     "Sparkle relaunch must recover the isolated QA path")
        precondition(relaunched?.shouldPersist == false)

        let productionApp = URL(fileURLWithPath: "/Applications/OpenAI 仪表盘.app")
        let production = try QAApplicationSupport.resolve(
            arguments: ["OpenAIBar"],
            bundleURL: productionApp,
            markerContents: qaBase
        )
        precondition(production == nil,
                     "A production app must never read a neighboring QA marker")

        do {
            _ = try QAApplicationSupport.resolve(
                arguments: ["OpenAIBar"],
                bundleURL: temporaryApp,
                markerContents: "/Users/example/Library/Application Support"
            )
            fatalError("A marker outside the temporary directory must be rejected")
        } catch QAApplicationSupport.ResolutionError.invalidPath {
        }

        print("PASS QAApplicationSupportTests")
    }
}
