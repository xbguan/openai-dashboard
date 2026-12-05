import Foundation

private struct Case {
    let name: String
    let actual: MenuBarStatusText?
    let expectedText: String?
    let expectedAccessibilityLabel: String?
}

@main
struct MenuBarStatusTextTests {
    static func main() {
        let cases = [
            Case(name: "shows both values",
                 actual: MenuBarStatusText.make(apiRemaining: 34.38, weeklyRemainingPercent: 32),
                 expectedText: "W 32%\n$34.38",
                 expectedAccessibilityLabel: "Codex 本周剩余额度 32%，API 剩余金额 $34.38"),
            Case(name: "shows only API balance",
                 actual: MenuBarStatusText.make(apiRemaining: 7, weeklyRemainingPercent: nil),
                 expectedText: "$7.00",
                 expectedAccessibilityLabel: "API 剩余金额 $7.00"),
            Case(name: "shows only weekly quota",
                 actual: MenuBarStatusText.make(apiRemaining: nil, weeklyRemainingPercent: 0),
                 expectedText: "W 0%",
                 expectedAccessibilityLabel: "Codex 本周剩余额度 0%"),
            Case(name: "hides title without values",
                 actual: MenuBarStatusText.make(apiRemaining: nil, weeklyRemainingPercent: nil),
                 expectedText: nil,
                 expectedAccessibilityLabel: nil),
            Case(name: "rejects invalid values",
                 actual: MenuBarStatusText.make(apiRemaining: -1, weeklyRemainingPercent: 101),
                 expectedText: nil,
                 expectedAccessibilityLabel: nil),
            Case(name: "uses last known balance while current value is absent",
                 actual: MenuBarStatusText.make(currentAPIRemaining: nil,
                                                lastKnownAPIRemaining: 12.51,
                                                weeklyRemainingPercent: 32),
                 expectedText: "W 32%\n$12.51",
                 expectedAccessibilityLabel: "Codex 本周剩余额度 32%，API 剩余金额 $12.51")
        ]

        for item in cases {
            if item.actual?.displayText != item.expectedText {
                fputs("FAIL \(item.name) text: expected \(item.expectedText ?? "nil"), got \(item.actual?.displayText ?? "nil")\n", stderr)
                exit(1)
            }
            if item.actual?.accessibilityLabel != item.expectedAccessibilityLabel {
                fputs("FAIL \(item.name) accessibility: expected \(item.expectedAccessibilityLabel ?? "nil"), got \(item.actual?.accessibilityLabel ?? "nil")\n", stderr)
                exit(1)
            }
        }
        print("PASS MenuBarStatusTextTests")
    }
}
