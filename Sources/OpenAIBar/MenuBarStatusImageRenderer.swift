import AppKit

struct MenuBarStatusImageLayout: Equatable {
    let size: NSSize
    let iconRect: NSRect
    let weeklyRect: NSRect?
    let apiRect: NSRect?
    let scale: CGFloat
}

enum MenuBarStatusImageRenderer {
    static let baseStatusBarThickness: CGFloat = 22
    static let baseContentHeight: CGFloat = 20
    static let baseGap: CGFloat = 3
    static let doubleLineFontSize: CGFloat = 8.45
    static let singleLineFontSize: CGFloat = 9

    static func layout(iconSize: NSSize,
                       status: MenuBarStatusText?,
                       statusBarThickness: CGFloat) -> MenuBarStatusImageLayout {
        let scale = max(statusBarThickness, 1) / baseStatusBarThickness
        let contentHeight = baseContentHeight * scale
        let iconScale = contentHeight / max(iconSize.height, 1)
        let iconRect = NSRect(x: 0,
                              y: 0,
                              width: iconSize.width * iconScale,
                              height: contentHeight)

        guard let status else {
            return MenuBarStatusImageLayout(size: iconRect.size,
                                            iconRect: iconRect,
                                            weeklyRect: nil,
                                            apiRect: nil,
                                            scale: scale)
        }

        let lineCount = (status.weeklyRemainingPercent == nil ? 0 : 1)
            + (status.apiRemaining == nil ? 0 : 1)
        let font = statusFont(size: (lineCount > 1 ? doubleLineFontSize : singleLineFontSize) * scale)
        let lineHeight = font.ascender - font.descender + font.leading
        let textX = iconRect.maxX + baseGap * scale
        let totalTextHeight = lineHeight * CGFloat(lineCount)
        var nextY = (contentHeight - totalTextHeight) / 2

        var apiRect: NSRect?
        if let apiRemaining = status.apiRemaining {
            apiRect = NSRect(x: textX,
                             y: nextY,
                             width: textWidth(apiRemaining, font: font),
                             height: lineHeight)
            nextY += lineHeight
        }

        var weeklyRect: NSRect?
        if let weeklyRemainingPercent = status.weeklyRemainingPercent {
            let text = "W \(weeklyRemainingPercent)"
            weeklyRect = NSRect(x: textX,
                                y: nextY,
                                width: textWidth(text, font: font),
                                height: lineHeight)
        }

        let textMaxX = max(weeklyRect?.maxX ?? iconRect.maxX,
                           apiRect?.maxX ?? iconRect.maxX)
        return MenuBarStatusImageLayout(size: NSSize(width: textMaxX,
                                                     height: contentHeight),
                                        iconRect: iconRect,
                                        weeklyRect: weeklyRect,
                                        apiRect: apiRect,
                                        scale: scale)
    }

    static func render(icon: NSImage,
                       status: MenuBarStatusText?,
                       statusBarThickness: CGFloat) -> NSImage {
        let layout = layout(iconSize: icon.size,
                            status: status,
                            statusBarThickness: statusBarThickness)
        let lineCount = (status?.weeklyRemainingPercent == nil ? 0 : 1)
            + (status?.apiRemaining == nil ? 0 : 1)
        let font = statusFont(size: (lineCount > 1 ? doubleLineFontSize : singleLineFontSize)
                              * layout.scale)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.black
        ]

        let image = NSImage(size: layout.size, flipped: false) { _ in
            icon.draw(in: layout.iconRect,
                      from: NSRect(origin: .zero, size: icon.size),
                      operation: .sourceOver,
                      fraction: 1)

            if let status,
               let weeklyRect = layout.weeklyRect,
               let weeklyRemainingPercent = status.weeklyRemainingPercent {
                NSAttributedString(string: "W \(weeklyRemainingPercent)",
                                   attributes: attributes).draw(in: weeklyRect)
            }
            if let status,
               let apiRect = layout.apiRect,
               let apiRemaining = status.apiRemaining {
                NSAttributedString(string: apiRemaining,
                                   attributes: attributes).draw(in: apiRect)
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func statusFont(size: CGFloat) -> NSFont {
        let digitFont = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium)
        guard let descriptor = digitFont.fontDescriptor.withDesign(.rounded),
              let roundedFont = NSFont(descriptor: descriptor, size: size) else {
            return digitFont
        }
        return roundedFont
    }

    private static func textWidth(_ text: String, font: NSFont) -> CGFloat {
        NSAttributedString(string: text, attributes: [.font: font]).size().width
    }
}

enum MenuBarStatusButtonPresentation {
    static func apply(to button: NSButton,
                      icon: NSImage,
                      status: MenuBarStatusText?,
                      statusBarThickness: CGFloat) {
        button.title = ""
        button.attributedTitle = NSAttributedString(string: "")
        button.image = MenuBarStatusImageRenderer.render(
            icon: icon,
            status: status,
            statusBarThickness: statusBarThickness
        )
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleNone
    }
}
