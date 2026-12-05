import Foundation

enum MenuBarStatusText {
    static func make(currentAPIRemaining: Double?,
                     lastKnownAPIRemaining: Double?,
                     weeklyRemainingPercent: Int?) -> String? {
        make(apiRemaining: currentAPIRemaining ?? lastKnownAPIRemaining,
             weeklyRemainingPercent: weeklyRemainingPercent)
    }

    static func make(apiRemaining: Double?, weeklyRemainingPercent: Int?) -> String? {
        var values: [String] = []

        if let apiRemaining, apiRemaining.isFinite, apiRemaining >= 0 {
            values.append(String(format: "$%.2f",
                                 locale: Locale(identifier: "en_US_POSIX"),
                                 apiRemaining))
        }
        if let weeklyRemainingPercent, (0...100).contains(weeklyRemainingPercent) {
            values.append("\(weeklyRemainingPercent)%")
        }

        return values.isEmpty ? nil : values.joined(separator: " / ")
    }
}
