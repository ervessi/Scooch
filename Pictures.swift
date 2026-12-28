import AppKit

/// A tall window beside two stacked ones, matching the app icon.
func menuBarImage() -> NSImage {
    let image = NSImage(size: NSSize(width: 20, height: 16), flipped: false) { _ in
        NSColor.black.setFill()
        for r in [NSRect(x: 1, y: 1, width: 10, height: 14), NSRect(x: 12.5, y: 8.75, width: 6.5, height: 6.25),
                  NSRect(x: 12.5, y: 1, width: 6.5, height: 6.25)] {
            NSBezierPath(roundedRect: r, xRadius: 2, yRadius: 2).fill()
        }
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "WindowKeys"
    return image
}

/// A little screen with the shape filled in.
func picture(for action: Action) -> NSImage {
    if action == .restore {
        let i = NSImage(systemSymbolName: "arrow.uturn.backward", accessibilityDescription: nil) ?? NSImage()
        let canvas = NSImage(size: NSSize(width: 34, height: 18), flipped: false) { r in
            i.draw(in: NSRect(x: r.midX - i.size.width / 2, y: r.midY - i.size.height / 2, width: i.size.width, height: i.size.height))
            return true
        }
        canvas.isTemplate = true
        return canvas
    }
    let image = NSImage(size: NSSize(width: 34, height: 18), flipped: true) { r in
        let screen = r.insetBy(dx: 1, dy: 1.5)
        NSColor.black.withAlphaComponent(0.45).setStroke()
        let outline = NSBezierPath(roundedRect: screen, xRadius: 3, yRadius: 3)
        outline.lineWidth = 1
        outline.stroke()
        let inner = screen.insetBy(dx: 2, dy: 2)
        var f = NSRect(x: inner.midX - 6, y: inner.midY - 3, width: 12, height: 6)
        if case let .place(x, y, w, h) = action {
            f = NSRect(x: inner.minX + inner.width * x, y: inner.minY + inner.height * y, width: inner.width * w, height: inner.height * h)
        }
        NSColor.black.setFill()
        NSBezierPath(roundedRect: f, xRadius: 1.5, yRadius: 1.5).fill()
        return true
    }
    image.isTemplate = true
    return image
}
