import AppKit
import ApplicationServices

// Read-only feasibility probe. Never posts, drops, or modifies input events.
func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    let error = AXUIElementCopyAttributeValue(element, name as CFString, &value)
    if error != .success {
        print("AX \(name): error \(error.rawValue)")
        return nil
    }
    return value
}
func printActions(_ element: AXUIElement, _ label: String) {
    var names: CFArray?
    let error = AXUIElementCopyActionNames(element, &names)
    print("\(label) actions=\(names as? [String] ?? []) queryError=\(error.rawValue)")
}

print("accessibilityTrusted=\(AXIsProcessTrusted())")
print("listenAccess=\(CGPreflightListenEventAccess()) postAccess=\(CGPreflightPostEventAccess())")
var count: UInt32 = 0
let countError = CGGetActiveDisplayList(0, nil, &count)
guard countError == .success, count > 0 else {
    print("active displays unavailable: \(countError.rawValue)")
    exit(1)
}
var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
let listError = CGGetActiveDisplayList(count, &displays, &count)
guard listError == .success else { exit(1) }
for display in displays.prefix(Int(count)) {
    let bounds = CGDisplayBounds(display)
    let mode = CGDisplayCopyDisplayMode(display)
    print("display=\(display) builtin=\(CGDisplayIsBuiltin(display)) main=\(CGDisplayIsMain(display)) bounds=\(bounds) pixels=\(mode?.pixelWidth ?? 0)x\(mode?.pixelHeight ?? 0) refresh=\(mode?.refreshRate ?? 0)")
}
let docks = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
guard let dock = docks.first else { print("Dock not running"); exit(1) }
print("dockPID=\(dock.processIdentifier)")
let app = AXUIElementCreateApplication(dock.processIdentifier)
AXUIElementSetMessagingTimeout(app, 1)
printActions(app, "Dock")
if let children = attribute(app, kAXChildrenAttribute) as? [AXUIElement] {
    for child in children.prefix(32) {
        let role = attribute(child, kAXRoleAttribute) as? String ?? "unknown"
        printActions(child, role)
        let subrole = attribute(child, kAXSubroleAttribute) as? String ?? "unknown"
        var positionSettable = DarwinBoolean(false)
        let settableError = AXUIElementIsAttributeSettable(child, kAXPositionAttribute as CFString, &positionSettable)
        print("positionSettable=\(positionSettable.boolValue) queryError=\(settableError.rawValue)")
        var point = CGPoint.zero
        var size = CGSize.zero
        var positionKnown = false
        var sizeKnown = false
        if let raw = attribute(child, kAXPositionAttribute), CFGetTypeID(raw) == AXValueGetTypeID() {
            positionKnown = AXValueGetValue(raw as! AXValue, .cgPoint, &point)
        }
        if let raw = attribute(child, kAXSizeAttribute), CFGetTypeID(raw) == AXValueGetTypeID() {
            sizeKnown = AXValueGetValue(raw as! AXValue, .cgSize, &size)
        }
        print("dockChild role=\(role) subrole=\(subrole) position=\(positionKnown ? String(describing: point) : "unknown") size=\(sizeKnown ? String(describing: size) : "unknown")")
    }
}
if let windows = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
    for window in windows where (window[kCGWindowOwnerPID as String] as? Int32) == dock.processIdentifier {
        print("dockWindow bounds=\(window[kCGWindowBounds as String] ?? "unknown") layer=\(window[kCGWindowLayer as String] ?? "unknown") onscreen=\(window[kCGWindowIsOnscreen as String] ?? "unknown")")
    }
}
