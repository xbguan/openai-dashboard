import Foundation

struct MenuBarStatusText: Equatable {
    let apiRemaining: String?
    let weeklyRemainingPercent: String?

    var displayText: String {
        [weeklyRemainingPercent.map { "W \($0)" }, apiRemaining]
            .compactMap { $0 }
            .joined(separator: "\n")
    }

    var accessibilityLabel: String {
        [weeklyRemainingPercent.map { "Codex 本周剩余额度 \($0)" },
         apiRemaining.map { "API 剩余金额 \($0)" }]
            .compactMap { $0 }
            .joined(separator: "，")
    }

    static func make(currentAPIRemaining: Double?,
                     lastKnownAPIRemaining: Double?,
                     weeklyRemainingPercent: Int?) -> MenuBarStatusText? {
        make(apiRemaining: currentAPIRemaining ?? lastKnownAPIRemaining,
             weeklyRemainingPercent: weeklyRemainingPercent)
    }

    static func make(apiRemaining: Double?,
                     weeklyRemainingPercent: Int?) -> MenuBarStatusText? {
        var apiText: String?
        if let apiRemaining, apiRemaining.isFinite, apiRemaining >= 0 {
            apiText = String(format: "$%.2f",
                             locale: Locale(identifier: "en_US_POSIX"),
                             apiRemaining)
        }

        var weeklyText: String?
        if let weeklyRemainingPercent, (0...100).contains(weeklyRemainingPercent) {
            weeklyText = "\(weeklyRemainingPercent)%"
        }

        guard apiText != nil || weeklyText != nil else { return nil }
        return MenuBarStatusText(apiRemaining: apiText,
                                 weeklyRemainingPercent: weeklyText)
    }
}
