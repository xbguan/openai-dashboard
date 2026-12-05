import Foundation

private struct Case {
    let name: String
    let actual: String?
    let expected: String?
}

@main
struct MenuBarStatusTextTests {
    static func main() {
        let cases = [
            Case(name: "shows both values",
                 actual: MenuBarStatusText.make(apiRemaining: 34.38, weeklyRemainingPercent: 32),
                 expected: "$34.38 / 32%"),
            Case(name: "shows only API balance",
                 actual: MenuBarStatusText.make(apiRemaining: 7, weeklyRemainingPercent: nil),
                 expected: "$7.00"),
            Case(name: "shows only weekly quota",
                 actual: MenuBarStatusText.make(apiRemaining: nil, weeklyRemainingPercent: 0),
                 expected: "0%"),
            Case(name: "hides title without values",
                 actual: MenuBarStatusText.make(apiRemaining: nil, weeklyRemainingPercent: nil),
                 expected: nil),
            Case(name: "rejects invalid values",
                 actual: MenuBarStatusText.make(apiRemaining: -1, weeklyRemainingPercent: 101),
                 expected: nil),
            Case(name: "uses last known balance while current value is absent",
                 actual: MenuBarStatusText.make(currentAPIRemaining: nil,
                                                lastKnownAPIRemaining: 12.51,
                                                weeklyRemainingPercent: 32),
                 expected: "$12.51 / 32%")
        ]

        for item in cases where item.actual != item.expected {
            fputs("FAIL \(item.name): expected \(item.expected ?? "nil"), got \(item.actual ?? "nil")\n", stderr)
            exit(1)
        }
        print("PASS MenuBarStatusTextTests")
    }
}
