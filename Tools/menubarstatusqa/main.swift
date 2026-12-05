import AppKit
import Foundation

private struct Scenario {
    let name: String
    let icon: NSImage
    let status: MenuBarStatusText?
}

private struct ButtonCapture {
    let name: String
    let size: NSSize
    let image: NSImage
    let contentBounds: NSRect
}

@MainActor
private func capture(_ scenario: Scenario,
                     appearance: NSAppearance) -> (NSStatusItem, ButtonCapture) {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    guard let button = item.button else {
        fatalError("Unable to create NSStatusBarButton")
    }
    button.appearance = appearance
    MenuBarStatusButtonPresentation.apply(
        to: button,
        icon: scenario.icon,
        status: scenario.status,
        statusBarThickness: NSStatusBar.system.thickness
    )
    return (item, captureButton(button, name: scenario.name))
}

@MainActor
private func captureEnlarged(_ scenario: Scenario,
                             appearance: NSAppearance) -> ButtonCapture {
    let button = NSStatusBarButton(frame: NSRect(x: 0, y: 0, width: 1, height: 26))
    button.appearance = appearance
    MenuBarStatusButtonPresentation.apply(
        to: button,
        icon: scenario.icon,
        status: scenario.status,
        statusBarThickness: 26
    )
    button.setFrameSize(NSSize(width: (button.image?.size.width ?? 0) + 16,
                               height: 26))
    return captureButton(button, name: scenario.name)
}

@MainActor
private func captureButton(_ button: NSButton, name: String) -> ButtonCapture {
    button.needsDisplay = true
    button.displayIfNeeded()

    guard let rep = button.bitmapImageRepForCachingDisplay(in: button.bounds) else {
        fatalError("Unable to allocate button bitmap")
    }
    button.cacheDisplay(in: button.bounds, to: rep)
    let image = NSImage(size: button.bounds.size)
    image.addRepresentation(rep)

    var minX = rep.pixelsWide
    var minY = rep.pixelsHigh
    var maxX = -1
    var maxY = -1
    for y in 0..<rep.pixelsHigh {
        for x in 0..<rep.pixelsWide {
            if (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.05 {
                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
            }
        }
    }
    let scaleX = CGFloat(rep.pixelsWide) / max(button.bounds.width, 1)
    let scaleY = CGFloat(rep.pixelsHigh) / max(button.bounds.height, 1)
    let contentBounds: NSRect
    if maxX >= minX, maxY >= minY {
        contentBounds = NSRect(x: CGFloat(minX) / scaleX,
                               y: CGFloat(minY) / scaleY,
                               width: CGFloat(maxX - minX + 1) / scaleX,
                               height: CGFloat(maxY - minY + 1) / scaleY)
    } else {
        contentBounds = .zero
    }

    return ButtonCapture(name: name,
                         size: button.bounds.size,
                         image: image,
                         contentBounds: contentBounds)
}

private func writeStrip(_ captures: [ButtonCapture],
                        appearanceName: NSAppearance.Name,
                        path: String) throws {
    let gap: CGFloat = 8
    let padding: CGFloat = 8
    let height = (captures.map(\.size.height).max() ?? 22) + padding * 2
    let width = captures.reduce(padding * 2) { $0 + $1.size.width } + gap * CGFloat(max(captures.count - 1, 0))
    let pixelScale: CGFloat = 2
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(ceil(width * pixelScale)),
        pixelsHigh: Int(ceil(height * pixelScale)),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: rep) else {
        fatalError("Unable to allocate output bitmap")
    }
    rep.size = NSSize(width: width, height: height)

    let isDark = appearanceName == .darkAqua
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: pixelScale, y: pixelScale)
    (isDark ? NSColor(srgbRed: 0.10, green: 0.10, blue: 0.11, alpha: 1)
            : NSColor(srgbRed: 0.94, green: 0.94, blue: 0.95, alpha: 1)).setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()
    var x = padding
    for capture in captures {
        capture.image.draw(in: NSRect(x: x,
                                      y: (height - capture.size.height) / 2,
                                      width: capture.size.width,
                                      height: capture.size.height))
        x += capture.size.width + gap
    }
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()

    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("Unable to encode output PNG")
    }
    try data.write(to: URL(fileURLWithPath: path), options: .atomic)
}

@main
struct MenuBarStatusQA {
    @MainActor
    static func main() throws {
        let outputDirectory = CommandLine.arguments.dropFirst().first
            ?? "/private/tmp/openai-dashboard-menubar-qa"
        try FileManager.default.createDirectory(atPath: outputDirectory,
                                                withIntermediateDirectories: true)

        let both = MenuBarStatusText.make(apiRemaining: 100,
                                          weeklyRemainingPercent: 34)!
        let weekly = MenuBarStatusText.make(apiRemaining: nil,
                                            weeklyRemainingPercent: 32)!
        let api = MenuBarStatusText.make(apiRemaining: 34.38,
                                         weeklyRemainingPercent: nil)!
        let scenarios = [
            Scenario(name: "both-normal", icon: MenuBarIcon.dial(), status: both),
            Scenario(name: "weekly-idle", icon: MenuBarIcon.idle(), status: weekly),
            Scenario(name: "api-alert", icon: MenuBarIcon.alert(), status: api),
            Scenario(name: "icon-normal", icon: MenuBarIcon.dial(), status: nil),
            Scenario(name: "icon-idle", icon: MenuBarIcon.idle(), status: nil),
            Scenario(name: "icon-alert", icon: MenuBarIcon.alert(), status: nil)
        ]

        _ = NSApplication.shared
        for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
            guard let appearance = NSAppearance(named: appearanceName) else {
                fatalError("Unable to create appearance \(appearanceName.rawValue)")
            }
            var retainedItems: [NSStatusItem] = []
            var captures: [ButtonCapture] = []
            for scenario in scenarios {
                let result = capture(scenario, appearance: appearance)
                retainedItems.append(result.0)
                captures.append(result.1)
            }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))

            let filename = appearanceName == .darkAqua ? "dark.png" : "light.png"
            try writeStrip(captures,
                           appearanceName: appearanceName,
                           path: "\(outputDirectory)/\(filename)")
            let detailFilename = appearanceName == .darkAqua
                ? "dark-both.png"
                : "light-both.png"
            try writeStrip([captures[0]],
                           appearanceName: appearanceName,
                           path: "\(outputDirectory)/\(detailFilename)")
            let enlarged = captureEnlarged(scenarios[0], appearance: appearance)
            let enlargedFilename = appearanceName == .darkAqua
                ? "dark-26-both.png"
                : "light-26-both.png"
            try writeStrip([enlarged],
                           appearanceName: appearanceName,
                           path: "\(outputDirectory)/\(enlargedFilename)")
            print("\(enlargedFilename) both-normal button=\(enlarged.size) content=\(enlarged.contentBounds)")
            for capture in captures {
                print("\(filename) \(capture.name) button=\(capture.size) content=\(capture.contentBounds)")
            }
            retainedItems.forEach { NSStatusBar.system.removeStatusItem($0) }
        }
    }
}
