import AppKit
import Darwin

final class InputCheckView: NSView {
    private(set) var clicks = 0
    private(set) var drags = 0
    private(set) var hovers = 0
    private var draggedSinceMouseDown = false
    private var trackingAreaReference: NSTrackingArea?

    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("DockStay bottom-edge input check target")
        setAccessibilityHelp("Click the circles and drag across the marked strip. Counts update in the window and standard output.")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateTrackingAreas() {
        if let trackingAreaReference {
            removeTrackingArea(trackingAreaReference)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .inVisibleRect, .mouseMoved, .enabledDuringMouseDrag],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaReference = area
        super.updateTrackingAreas()
    }

    override func mouseDown(with event: NSEvent) {
        draggedSinceMouseDown = false
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        if !draggedSinceMouseDown {
            draggedSinceMouseDown = true
            drags += 1
            report("drag")
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if !draggedSinceMouseDown {
            clicks += 1
            report("click")
        }
        draggedSinceMouseDown = false
        needsDisplay = true
    }

    override func mouseMoved(with event: NSEvent) {
        hovers += 1
        if hovers == 1 || hovers % 20 == 0 {
            report("hover")
        } else {
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(calibratedRed: 0.05, green: 0.07, blue: 0.12, alpha: 1).setFill()
        bounds.fill()

        let edge = NSRect(x: 0, y: 0, width: bounds.width, height: 18)
        NSColor.systemYellow.setFill()
        edge.fill()

        let leftMarker = NSRect(x: 28, y: 27, width: 54, height: 54)
        let rightMarker = NSRect(x: bounds.width - 82, y: 27, width: 54, height: 54)
        NSColor.systemPink.setFill()
        NSBezierPath(ovalIn: leftMarker).fill()
        NSColor.systemTeal.setFill()
        NSBezierPath(ovalIn: rightMarker).fill()

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.boldSystemFont(ofSize: 17),
            .foregroundColor: NSColor.white,
            .paragraphStyle: paragraph,
        ]
        let countAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 14, weight: .medium),
            .foregroundColor: NSColor.white,
            .paragraphStyle: paragraph,
        ]
        NSString(string: "CLICK A CIRCLE • DRAG BETWEEN CIRCLES").draw(
            in: NSRect(x: 80, y: 62, width: bounds.width - 160, height: 24),
            withAttributes: titleAttributes
        )
        NSString(string: "clicks \(clicks)    drags \(drags)    hover \(hovers)").draw(
            in: NSRect(x: 80, y: 35, width: bounds.width - 160, height: 22),
            withAttributes: countAttributes
        )
        NSString(string: "YELLOW = EXTERNAL DISPLAY BOTTOM EDGE").draw(
            in: NSRect(x: 0, y: 1, width: bounds.width, height: 16),
            withAttributes: [
                .font: NSFont.boldSystemFont(ofSize: 11),
                .foregroundColor: NSColor.black,
                .paragraphStyle: paragraph,
            ]
        )
    }

    private func report(_ event: String) {
        print("input-check event=\(event) clicks=\(clicks) drags=\(drags) hover=\(hovers)")
        fflush(stdout)
        setAccessibilityValue("clicks \(clicks), drags \(drags), hover \(hovers)")
        needsDisplay = true
    }
}

@main
final class InputCheckApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = InputCheckApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    private var window: NSWindow?
    private var exitTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let screen = NSScreen.screens.first(where: { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return false
            }
            return CGDisplayIsBuiltin(CGDirectDisplayID(number.uint32Value)) == 0
        }) else {
            print("input-check error=no external display")
            NSApp.terminate(nil)
            return
        }

        let size = NSSize(width: min(400, screen.visibleFrame.width), height: 110)
        let preferredX: CGFloat = 600
        let maximumX = screen.frame.maxX - size.width
        let originX = max(screen.frame.minX, min(preferredX, maximumX))
        let frame = NSRect(x: originX, y: screen.frame.minY + 1, width: size.width, height: size.height)
        let window = NSWindow(
            contentRect: frame,
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        window.title = "DockStay Input Check — closes in 60 seconds"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.level = .floating
        window.acceptsMouseMovedEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.contentView = InputCheckView(frame: NSRect(origin: .zero, size: size))
        window.setAccessibilityLabel("DockStay temporary bottom-edge input check window")
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window

        print("input-check started screen=\(screen.localizedName) frame=\(NSStringFromRect(frame)) duration=60s")
        fflush(stdout)
        exitTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: false) { _ in
            print("input-check timeout")
            fflush(stdout)
            NSApp.terminate(nil)
        }
    }

    func windowWillClose(_ notification: Notification) {
        print("input-check window closed")
        fflush(stdout)
        NSApp.terminate(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        exitTimer?.invalidate()
    }
}
