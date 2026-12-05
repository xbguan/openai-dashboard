import AppKit
import Foundation

private func fail(_ message: String) -> Never {
    fputs("FAIL \(message)\n", stderr)
    exit(1)
}

private func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fail(message)
    }
}

private func requireClose(_ actual: CGFloat,
                          _ expected: CGFloat,
                          tolerance: CGFloat = 0.001,
                          _ message: String) {
    if abs(actual - expected) > tolerance {
        fail("\(message): expected \(expected), got \(actual)")
    }
}

private func requireInside(_ rect: NSRect, height: CGFloat, _ message: String) {
    require(rect.minY >= 0, "\(message) extends below the canvas")
    require(rect.maxY <= height, "\(message) extends above the canvas")
}

@main
struct MenuBarStatusImageRendererTests {
    static func main() {
        let iconSize = NSSize(width: 22.95, height: 17)
        let both = MenuBarStatusText.make(apiRemaining: 100,
                                          weeklyRemainingPercent: 34)!
        let layout = MenuBarStatusImageRenderer.layout(
            iconSize: iconSize,
            status: both,
            statusBarThickness: 22
        )

        requireClose(layout.scale, 1, "default scale")
        requireClose(layout.size.height, 20, "default content height")
        requireClose(layout.iconRect.minX, 0, "icon x")
        requireClose(layout.iconRect.minY, 0, "icon y")
        requireClose(layout.iconRect.width, 27, "icon width")
        requireClose(layout.iconRect.height, 20, "icon height")

        guard let weeklyRect = layout.weeklyRect,
              let apiRect = layout.apiRect else {
            fail("both values must receive text rectangles")
        }
        requireInside(weeklyRect, height: 20, "weekly text")
        requireInside(apiRect, height: 20, "API text")
        requireClose(weeklyRect.minX - layout.iconRect.maxX, 3,
                     "weekly icon-to-text gap")
        requireClose(apiRect.minX - layout.iconRect.maxX, 3,
                     "API icon-to-text gap")
        require(!layout.iconRect.intersects(weeklyRect),
                "weekly text must not overlap the icon")
        require(!layout.iconRect.intersects(apiRect),
                "API text must not overlap the icon")
        require(weeklyRect.minY >= apiRect.maxY,
                "weekly quota must be above the API balance")

        let weeklyOnly = MenuBarStatusText.make(apiRemaining: nil,
                                                weeklyRemainingPercent: 0)!
        let weeklyOnlyLayout = MenuBarStatusImageRenderer.layout(
            iconSize: iconSize,
            status: weeklyOnly,
            statusBarThickness: 22
        )
        guard let weeklyOnlyRect = weeklyOnlyLayout.weeklyRect else {
            fail("weekly-only status must receive a text rectangle")
        }
        require(weeklyOnlyLayout.apiRect == nil,
                "weekly-only status must not reserve an API rectangle")
        requireClose(weeklyOnlyRect.midY, 10, "weekly-only vertical center")

        let apiOnly = MenuBarStatusText.make(apiRemaining: 123456.78,
                                             weeklyRemainingPercent: nil)!
        let apiOnlyLayout = MenuBarStatusImageRenderer.layout(
            iconSize: iconSize,
            status: apiOnly,
            statusBarThickness: 22
        )
        guard let apiOnlyRect = apiOnlyLayout.apiRect else {
            fail("API-only status must receive a text rectangle")
        }
        require(apiOnlyLayout.weeklyRect == nil,
                "API-only status must not reserve a weekly rectangle")
        requireClose(apiOnlyRect.midY, 10, "API-only vertical center")

        let iconOnlyLayout = MenuBarStatusImageRenderer.layout(
            iconSize: iconSize,
            status: nil,
            statusBarThickness: 22
        )
        require(iconOnlyLayout.weeklyRect == nil && iconOnlyLayout.apiRect == nil,
                "icon-only layout must not create text rectangles")
        requireClose(iconOnlyLayout.size.width, 27, "icon-only width")

        let largeLayout = MenuBarStatusImageRenderer.layout(
            iconSize: iconSize,
            status: both,
            statusBarThickness: 26
        )
        let largeScale: CGFloat = 26 / 22
        requireClose(largeLayout.scale, largeScale, "large status-bar scale")
        requireClose(largeLayout.size.height, 20 * largeScale,
                     "large content height")
        requireClose(largeLayout.iconRect.width, 27 * largeScale,
                     "large icon width")
        requireClose(largeLayout.weeklyRect!.minX - largeLayout.iconRect.maxX,
                     3 * largeScale,
                     "large icon-to-text gap")
        requireClose(largeLayout.apiRect!.midY / largeScale,
                     apiRect.midY,
                     tolerance: 0.01,
                     "large API vertical position")

        let extreme = MenuBarStatusText.make(apiRemaining: 999_999_999.99,
                                             weeklyRemainingPercent: 100)!
        let extremeLayout = MenuBarStatusImageRenderer.layout(
            iconSize: iconSize,
            status: extreme,
            statusBarThickness: 22
        )
        guard let extremeWeeklyRect = extremeLayout.weeklyRect,
              let extremeAPIRect = extremeLayout.apiRect else {
            fail("extreme double-value status must receive both text rectangles")
        }
        requireInside(extremeWeeklyRect, height: 20, "W 100% text")
        requireInside(extremeAPIRect, height: 20, "large API text")
        require(extremeWeeklyRect.maxX <= extremeLayout.size.width,
                "W 100% text must fit the output image width")
        require(extremeAPIRect.maxX <= extremeLayout.size.width,
                "large API text must fit the output image width")

        let stateIcons = [MenuBarIcon.dial(), MenuBarIcon.idle(), MenuBarIcon.alert()]
        let renderedImages = stateIcons.map {
            MenuBarStatusImageRenderer.render(icon: $0,
                                              status: both,
                                              statusBarThickness: 22)
        }
        for (index, image) in renderedImages.enumerated() {
            require(image.isTemplate, "state image \(index) must use system template tinting")
            requireClose(image.size.width, layout.size.width,
                         "state image \(index) width")
            requireClose(image.size.height, layout.size.height,
                         "state image \(index) height")
        }
        require(stateIcons.map(\.size).dropFirst().allSatisfy { $0 == stateIcons[0].size },
                "all status icons must keep identical geometry")

        let button = NSButton()
        button.title = "stale"
        button.attributedTitle = NSAttributedString(string: "stale")
        MenuBarStatusButtonPresentation.apply(
            to: button,
            icon: MenuBarIcon.dial(),
            status: both,
            statusBarThickness: 22
        )
        require(button.imagePosition == .imageOnly,
                "status button must let AppKit position one composite image")
        require(button.imageScaling == .scaleNone,
                "status button must not rescale the adaptive composite image")
        require(button.title.isEmpty,
                "status button must clear stale plain titles")
        require(button.attributedTitle.string.isEmpty,
                "status button must clear stale attributed titles")
        require(button.image?.isTemplate == true,
                "status button must receive a template image")

        let doubleWidth = button.image!.size.width
        MenuBarStatusButtonPresentation.apply(
            to: button,
            icon: MenuBarIcon.dial(),
            status: weeklyOnly,
            statusBarThickness: 22
        )
        let singleWidth = button.image!.size.width
        MenuBarStatusButtonPresentation.apply(
            to: button,
            icon: MenuBarIcon.dial(),
            status: nil,
            statusBarThickness: 22
        )
        require(doubleWidth > singleWidth && singleWidth > button.image!.size.width,
                "one reused button must shrink from double value to single value to icon only")
        require(button.title.isEmpty && button.attributedTitle.string.isEmpty,
                "reused status button must never restore a title")

        print("PASS MenuBarStatusImageRendererTests")
    }
}
