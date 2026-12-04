import Foundation

@main
enum MenuBarStatusTextTests {
    static func main() {
        precondition(
            MenuBarStatusText.make(apiRemaining: 34.38, weeklyRemainingPercent: 32) == "$34.38 / 32%",
            "Both values must use the compact menu bar format"
        )
        precondition(
            MenuBarStatusText.make(apiRemaining: 7, weeklyRemainingPercent: nil) == "$7.00",
            "API-only state must omit the separator"
        )
        precondition(
            MenuBarStatusText.make(apiRemaining: nil, weeklyRemainingPercent: 0) == "0%",
            "Subscription-only state must omit the separator"
        )
        precondition(
            MenuBarStatusText.make(apiRemaining: nil, weeklyRemainingPercent: nil) == nil,
            "No values must leave the status item icon-only"
        )
        precondition(
            MenuBarStatusText.make(apiRemaining: -1, weeklyRemainingPercent: 101) == nil,
            "Invalid values must not be shown"
        )
        precondition(
            MenuBarStatusText.make(apiRemaining: .infinity, weeklyRemainingPercent: 32) == "32%",
            "A non-finite API balance must not hide a valid weekly quota"
        )
        precondition(
            MenuBarStatusText.make(
                currentAPIRemaining: 9.87,
                lastKnownAPIRemaining: 7.65,
                weeklyRemainingPercent: 32
            ) == "$9.87 / 32%",
            "The current API balance must take priority"
        )
        precondition(
            MenuBarStatusText.make(
                currentAPIRemaining: nil,
                lastKnownAPIRemaining: 7.65,
                weeklyRemainingPercent: 32
            ) == "$7.65 / 32%",
            "A failed refresh must retain the last successful API balance"
        )

        print("PASS MenuBarStatusTextTests")
    }
}
