import AppKit
import ServiceManagement

@main
private enum SettingsTests {
    static func main() throws {
        _ = NSApplication.shared
        var runner = TestRunner()
        let settings = SettingsWindow(changeTarget: { _ in }, changeMenuBar: { _ in },
            changeDock: { _ in }, toggleStartup: {}, recheck: {}, accessibility: {},
            loginSettings: {}, quit: {}, close: {})
        let root = settings.window!.contentView!
        func visibleButtons(_ view: NSView) -> [String] {
            guard !view.isHidden else { return [] }
            if let button = view as? NSButton { return [button.title] }
            return view.subviews.flatMap(visibleButtons)
        }
        func showsFinderHint(_ view: NSView) -> Bool {
            guard !view.isHidden else { return false }
            if let field = view as? NSTextField { return field.stringValue.contains("Finder") }
            return view.subviews.contains(where: showsFinderHint)
        }
        func update(_ trusted: Bool, _ startup: SMAppService.Status, menu: Bool = true, dock: Bool = false) -> [String] {
            settings.update(message: "固定中：内蔵画面",
                choices: [DisplayChoice(key: "builtin", title: "内蔵画面", enabled: true)],
                selectedKey: "builtin", showInMenuBar: menu, showInDock: dock,
                startup: startup, startupDescription: "承認待ち", trusted: trusted)
            root.layoutSubtreeIfNeeded()
            return visibleButtons(root)
        }
        let normal = update(true, .enabled)
        let height = root.frame.height
        try runner.expect(normal.contains(where: { $0.contains("終了") }), "quit remains available")
        try runner.expect(normal.contains(where: { $0.contains("再確認") }), "manual recovery remains available")
        try runner.expect(!normal.contains(where: { $0.contains("許可") || $0.contains("アクセシビリティ") }), "no permission buttons when healthy")
        try runner.expect(!showsFinderHint(root), "menu icon provides a settings entry point")
        _ = update(true, .enabled, menu: false)
        try runner.expect(showsFinderHint(root), "explain Finder reopening when both icons are hidden")
        _ = update(true, .enabled, menu: false, dock: true)
        try runner.expect(!showsFinderHint(root), "Dock icon provides a settings entry point")
        let blocked = update(false, .requiresApproval, menu: false)
        try runner.expect(blocked.contains(where: { $0.contains("アクセシビリティ") }), "permission recovery available")
        try runner.expect(blocked.contains(where: { $0.contains("許可") }), "login approval available")
        try runner.expect(root.frame.height > height, "expand for guidance")
        try runner.expect(update(true, .notRegistered) == normal, "clear guidance after recovery")
        try runner.expect(abs(root.frame.height - height) < 1, "shrink after recovery")
        print("SettingsTests: \(runner.count) assertions passed")
    }
}
