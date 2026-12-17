import AppKit
import ApplicationServices
import ServiceManagement
import Carbon
import ColorSync

private let bundleID = "dev.koji.DockStaySelect"
private let appName = "DockStay Select"
private let installedPath = "/Applications/DockStay Select.app"
private let originalBundleID = "dev.koji.DockStay"
private let service = SMAppService.mainApp

private func axAttribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
}

private func dockRect() -> CGRect? {
    guard let process = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return nil }
    let app = AXUIElementCreateApplication(process.processIdentifier)
    AXUIElementSetMessagingTimeout(app, 0.2)
    guard let children = axAttribute(app, kAXChildrenAttribute) as? [AXUIElement] else { return nil }
    let lists = children.filter { axAttribute($0, kAXRoleAttribute) as? String == kAXListRole }
    guard lists.count == 1,
          let rawPoint = axAttribute(lists[0], kAXPositionAttribute),
          let rawSize = axAttribute(lists[0], kAXSizeAttribute),
          CFGetTypeID(rawPoint) == AXValueGetTypeID(), CFGetTypeID(rawSize) == AXValueGetTypeID() else { return nil }
    var point = CGPoint.zero
    var size = CGSize.zero
    guard AXValueGetValue(rawPoint as! AXValue, .cgPoint, &point),
          AXValueGetValue(rawSize as! AXValue, .cgSize, &size),
          size.width > 0, size.height > 0 else { return nil }
    return CGRect(origin: point, size: size)
}

final class DockStaySelect: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var layout = DisplayLayout(displays: [], targetID: nil)
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var protecting = false
    private var recovery = RecoveryState()
    private var wasAtTargetBottom = false
    private var refreshWork: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []
    private var settings: SettingsWindow?
    private var statusItem: NSStatusItem?
    private let menuStatus = NSMenuItem(title: "確認中", action: nil, keyEquivalent: "")
    private let preferences = UserDefaults.standard
    private var message = "確認中"
    private var lockFD: Int32 = -1
    private var choices: [DisplayChoice] = []
    private var selectedKey: String { preferences.string(forKey: "targetDisplay") ?? DisplaySelection.builtinKey }
    private var targetName: String { layout.target?.name ?? preferences.string(forKey: "targetName") ?? "Macの内蔵画面" }
    private var tapGeneration = 0
    private var validatedDisplayRevision: Int?
    private let displayChanges = DisplayChangeState()
    private var observingDisplays = false
    private let targetMenu = NSMenu()

    private static let displayCallback: CGDisplayReconfigurationCallBack = { _, flags, context in
        guard let context else { return }
        let app = Unmanaged<DockStaySelect>.fromOpaque(context).takeUnretainedValue()
        // Invalidate cached geometry immediately, even before the main queue runs.
        let revision = app.displayChanges.recordChange(begin: flags.contains(.beginConfigurationFlag))
        DispatchQueue.main.async { [weak app] in
            guard let app, app.displayChanges.isLatest(revision) else { return }
            app.stopTap()
            app.recovery.invalidateRefresh()
            if app.displayChanges.isCurrent(revision) { app.scheduleRefresh() }
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        preferences.register(defaults: ["showInDock": false, "showInMenuBar": true])
        // flock also covers simultaneous Finder and launchd starts. Keep the FD open.
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("DockStaySelect", isDirectory: true)
        do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        catch { showFatal("起動用フォルダを作れません: \(error.localizedDescription)"); return }
        lockFD = open(folder.appendingPathComponent("instance.lock").path, O_CREAT | O_RDWR | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        guard lockFD >= 0, flock(lockFD, LOCK_EX | LOCK_NB) == 0 else {
            if !launchedInBackground {
                DistributedNotificationCenter.default().postNotificationName(Notification.Name(bundleID + ".show"), object: nil, deliverImmediately: true)
            }
            NSApp.terminate(nil)
            return
        }
        configureApplicationMenu()
        applyDisplayPreferences()
        observingDisplays = CGDisplayRegisterReconfigurationCallback(Self.displayCallback, Unmanaged.passUnretained(self).toOpaque()) == .success
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.recovery.resume()
                self?.scheduleRefresh()
            })
        }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.recovery.suspend()
                self?.stopTap()
                self?.setStatus("休止中：画面・セッションの復帰を待っています。", .paused)
            })
        }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let identifier = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
                guard identifier == "com.apple.dock" || identifier == originalBundleID else { return }
                self?.stopTap()
                self?.scheduleRefresh()
            })
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.stopTap()
            self?.scheduleRefresh()
        })
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(showWindow), name: Notification.Name(bundleID + ".show"), object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(stopFromCLI), name: Notification.Name(bundleID + ".stop"), object: nil)
        scheduleRefresh(delay: 0)
        if !launchedInBackground { showWindow() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        scheduleRefresh(delay: 0)
        return true
    }

    private enum Indicator { case normal, waiting, paused, error }
    private var indicator = Indicator.paused
    private lazy var baseIcon = Bundle.main.url(forResource: "MenuIcon", withExtension: "png")
        .flatMap { NSImage(contentsOf: $0) }

    private func renderIndicator() {
        guard let button = statusItem?.button else { return }
        guard let icon = baseIcon else { button.title = "DS"; return }
        let state = indicator
        button.image = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { rect in
            icon.draw(in: rect, from: .zero, operation: .sourceOver,
                      fraction: state == .paused ? 0.45 : 1)
            if state == .waiting || state == .error {
                NSColor.white.setFill()
                NSBezierPath(ovalIn: NSRect(x: 11, y: 0, width: 9, height: 9)).fill()
                (state == .error ? NSColor.systemRed : NSColor.systemOrange).setFill()
                NSBezierPath(ovalIn: NSRect(x: 12, y: 1, width: 7, height: 7)).fill()
            }
            return true
        }
    }

    private func setStatus(_ text: String, _ state: Indicator = .error) {
        if state != indicator {
            indicator = state
            renderIndicator()
        }
        if text != message {
            message = text
            menuStatus.title = text
            let label = "\(appName) — \(text)"
            statusItem?.button?.setAccessibilityLabel(label)
            statusItem?.button?.toolTip = label
        }
        updateSettings()
    }

    private func updateSettings() {
        guard let settings else { return }
        let startup = service.status
        settings.update(message: message, choices: choices, selectedKey: selectedKey,
                        showInMenuBar: preferences.bool(forKey: "showInMenuBar"),
                        showInDock: preferences.bool(forKey: "showInDock"),
                        startup: startup, startupDescription: serviceDescription(for: startup),
                        trusted: AXIsProcessTrusted())
    }

    private func configureApplicationMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        let settingsItem = NSMenuItem(title: "設定…", action: #selector(showWindow), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "DockStay Selectを終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        menu.addItem(appItem)
        NSApp.mainMenu = menu
    }

    private func applyDisplayPreferences() {
        NSApp.setActivationPolicy(preferences.bool(forKey: "showInDock") ? .regular : .accessory)
        guard preferences.bool(forKey: "showInMenuBar") else {
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            return
        }
        if statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.autosaveName = "DockStaySelectStatus"
            item.behavior = []
            statusItem = item
            renderIndicator()
            item.button?.setAccessibilityLabel("\(appName) — \(message)")
            item.button?.toolTip = "\(appName) — \(message)"
            let menu = NSMenu()
            menu.delegate = self
            menu.addItem(menuStatus)
            menu.addItem(.separator())
            let displays = NSMenuItem(title: "固定先の画面", action: nil, keyEquivalent: "")
            displays.submenu = targetMenu
            menu.addItem(displays)
            for (title, action) in [("状態を再確認", #selector(recheck)), ("設定…", #selector(showWindow)), ("DockStay Selectを終了", #selector(quit))] {
                let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
                entry.target = self
                menu.addItem(entry)
            }
            item.menu = menu
        }
        statusItem?.isVisible = true
    }

    private func setMenuBarPreference(_ enabled: Bool) {
        preferences.set(enabled, forKey: "showInMenuBar")
        applyDisplayPreferences()
        updateSettings()
    }

    private func setDockPreference(_ enabled: Bool) {
        preferences.set(enabled, forKey: "showInDock")
        applyDisplayPreferences()
        updateSettings()
        settings?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func changeTarget(_ key: String) {
        guard choices.contains(where: { $0.key == key && $0.enabled }) else { return }
        stopTap()
        preferences.set(key, forKey: "targetDisplay")
        let selected = DisplaySelection(key: key).resolve(in: layout.displays)
        preferences.set(selected?.name ?? "Macの内蔵画面", forKey: "targetName")
        scheduleRefresh(delay: 0)
    }

    @objc private func selectFromMenu(_ sender: NSMenuItem) {
        if let key = sender.representedObject as? String { changeTarget(key) }
    }

    private var trackingMenu = false
    private var menuChoices = [DisplayChoice]()
    private var menuSelection: String?

    func menuWillOpen(_ menu: NSMenu) {
        trackingMenu = true
        scheduleRefresh(delay: 0)
    }

    func menuDidClose(_ menu: NSMenu) {
        trackingMenu = false
        syncTargetMenu()
    }

    private func updateDisplayChoices(_ displays: [DisplayArea]) {
        choices = [DisplayChoice(key: DisplaySelection.builtinKey, title: "Macの内蔵画面", enabled: true)]
        for (index, display) in displays.enumerated() where !display.builtin {
            guard let key = display.stableID else { continue }
            let unique = displays.filter { $0.stableID == key }.count == 1
            let title = "\(display.name) · \(Int(display.bounds.width))×\(Int(display.bounds.height)) [\(index + 1)]"
            choices.append(DisplayChoice(key: key, title: title + (unique ? "" : "（識別できません）"), enabled: unique))
        }
        if !choices.contains(where: { $0.key == selectedKey }) {
            choices.append(DisplayChoice(key: selectedKey, title: "\(targetName)（未接続）", enabled: false))
        }
        syncTargetMenu()
    }

    private func syncTargetMenu() {
        guard !trackingMenu, menuChoices != choices || menuSelection != selectedKey else { return }
        menuChoices = choices
        menuSelection = selectedKey
        targetMenu.removeAllItems()
        targetMenu.autoenablesItems = false
        for choice in choices {
            let entry = NSMenuItem(title: choice.title, action: #selector(selectFromMenu(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = choice.key
            entry.isEnabled = choice.enabled
            entry.state = choice.key == selectedKey ? .on : .off
            targetMenu.addItem(entry)
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard settings != nil else { return }
        updateSettings()
        scheduleRefresh(delay: 0)
    }

    private var launchedInBackground: Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        return CommandLine.arguments.contains("--background")
            || event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    private func serviceDescription(for status: SMAppService.Status) -> String {
        switch status {
        case .enabled: return "有効"
        case .requiresApproval: return "システム設定でバックグラウンド実行の許可が必要"
        case .notRegistered: return "未登録"
        case .notFound: return "サービスが見つかりません"
        @unknown default: return "不明"
        }
    }

    private func scheduleRefresh(delay: TimeInterval = 0.4) {
        let token = recovery.invalidateRefresh()
        refreshWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refresh(attempt: 0, token: token) }
        refreshWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func refresh(attempt: Int, token: Int) {
        guard recovery.canRefresh(token: token) else { return }
        if protecting { wasAtTargetBottom = false }
        protecting = false
        guard let revision = displayChanges.snapshot() else {
            stopTap(); setStatus("画面構成の変更が終わるまで待機しています。", .paused); return
        }
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else {
            stopTap(); setStatus("画面構成を取得できません。"); return
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else {
            stopTap(); setStatus("画面構成を取得できません。"); return
        }
        ids = Array(ids.prefix(Int(count)))
        let screens = NSScreen.screens
        let displays = ids.map { id -> DisplayArea in
            let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue()
            let key = uuid.map { CFUUIDCreateString(nil, $0)! as String }
            let name = screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id }?.localizedName
                ?? (CGDisplayIsBuiltin(id) != 0 ? "Macの内蔵画面" : "外部ディスプレイ")
            return DisplayArea(id: id, bounds: CGDisplayBounds(id), builtin: CGDisplayIsBuiltin(id) != 0, stableID: key, name: name)
        }.sorted { ($0.bounds.minX, $0.bounds.minY, $0.id) < ($1.bounds.minX, $1.bounds.minY, $1.id) }
        let selected = DisplaySelection(key: selectedKey).resolve(in: displays)
        layout = DisplayLayout(displays: displays, targetID: selected?.id)
        updateDisplayChoices(displays)
        recovery.setConflicted(!NSRunningApplication.runningApplications(withBundleIdentifier: originalBundleID).isEmpty)
        if !recovery.canRefresh(token: token) { scheduleRefresh(delay: 0); return }
        if recovery.conflicted {
            stopTap(); setStatus("旧版DockStayが動作中です。試すときは旧版を終了してください。Selectの固定は休止しています。", .paused); return
        }
        guard observingDisplays else {
            stopTap(); setStatus("画面変更の監視を開始できません。アプリを開き直してください。"); return
        }
        guard AXIsProcessTrusted() else {
            stopTap(); setStatus("アクセシビリティでDockStay Selectを許可し、「状態を再確認」を押してください。", .waiting); return
        }
        guard let selected else {
            stopTap(); setStatus("選択した画面（\(targetName)）を利用できません。選択を保持して再接続を待っています。", .paused); return
        }
        guard !ids.contains(where: { CGDisplayIsInMirrorSet($0) != 0 }) else {
            stopTap(); setStatus("ミラーリング中は休止します。", .paused); return
        }
        guard layout.hasExposedTargetBottom else {
            stopTap(); setStatus("\(selected.name)の下端が別の画面につながっているため、この配置では固定できません。"); return
        }
        let orientation = UserDefaults(suiteName: "com.apple.dock")?.string(forKey: "orientation") ?? "bottom"
        guard orientation == "bottom" else {
            stopTap(); setStatus("標準Dockが下配置の場合に利用できます。現在は休止中です。", .paused); return
        }
        guard !recovery.failedTap else {
            stopTap(); setStatus("入力監視が停止しました。「状態を再確認」で再試行できます。"); return
        }
        guard displayChanges.isCurrent(revision), recovery.canRefresh(token: token) else { return }
        validatedDisplayRevision = revision
        if layout.needsProtection && !startTap() {
            setStatus("入力監視を開始できません。権限を確認して「状態を再確認」を押してください。"); return
        }
        if !layout.needsProtection { stopTap() }
        guard let rect = dockRect(),
              let owner = layout.displays.first(where: { $0.bounds.contains(CGPoint(x: rect.midX, y: rect.midY)) }) else {
            setStatus("Dockの位置を確認できません。\(selected.name)の露出した下端へマウスを動かしてください。", .waiting);
            retry(attempt: attempt, token: token); return
        }
        guard displayChanges.isCurrent(revision), recovery.canRefresh(token: token), recovery.canObserveInput else { return }
        if owner.id == selected.id {
            protecting = layout.needsProtection && tap.map { CGEvent.tapIsEnabled(tap: $0) } == true
            if layout.needsProtection && !protecting {
                setStatus("入力監視が停止しました。「状態を再確認」で再試行できます。")
            } else {
                setStatus(protecting ? "固定中：\(selected.name)" : "\(selected.name)のみ接続中：Dockは選択画面にあります。", .normal)
            }
        } else {
            setStatus("移動待ち：\(selected.name)の露出した下端へマウスを動かしてください。Dockの移動確認後に固定します。", .waiting)
            retry(attempt: attempt, token: token)
        }
    }

    private func retry(attempt: Int, token: Int) {
        guard let delay = recovery.retryDelay(after: attempt) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.refresh(attempt: attempt + 1, token: token)
        }
    }

    private var inputAllowed: Bool {
        recovery.canObserveInput && validatedDisplayRevision.map { displayChanges.isCurrent($0) } == true
    }

    private func startTap() -> Bool {
        guard inputAllowed else { return false }
        if let tap { return CGEvent.tapIsEnabled(tap: tap) }
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        guard let created = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(1 << CGEventType.mouseMoved.rawValue), callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                return Unmanaged<DockStaySelect>.fromOpaque(context).takeUnretainedValue().handle(type, event)
            }, userInfo: pointer) else { return false }
        tap = created
        tapSource = CFMachPortCreateRunLoopSource(nil, created, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), tapSource, .commonModes)
        return true
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let generation = tapGeneration
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            protecting = false
            DispatchQueue.main.async { [weak self] in
                guard let self, self.tapGeneration == generation, self.inputAllowed else { return }
                self.recoverTap(type)
            }
            return Unmanaged.passUnretained(event)
        }
        guard type == .mouseMoved else { return Unmanaged.passUnretained(event) }
        let point = event.location
        if protecting {
            // Passing through needs no lock. Check the live revision immediately before suppression.
            return layout.isNonTargetTrigger(point) && inputAllowed ? nil : Unmanaged.passUnretained(event)
        }
        guard inputAllowed else { return Unmanaged.passUnretained(event) }
        let atBottom = layout.isTargetBottom(point)
        if atBottom && !wasAtTargetBottom {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.tapGeneration == generation, self.inputAllowed else { return }
                self.scheduleRefresh(delay: 0.8)
            }
        }
        wasAtTargetBottom = atBottom
        return Unmanaged.passUnretained(event)
    }

    private func recoverTap(_ type: CGEventType) {
        guard inputAllowed else { return }
        switch recovery.tapDisabled(byUserInput: type == .tapDisabledByUserInput, now: ProcessInfo.processInfo.systemUptime) {
        case .ignore: return
        case .stop: stopTap()
        case .reenable:
            if inputAllowed, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        }
        scheduleRefresh(delay: 0)
    }

    private func stopTap() {
        tapGeneration += 1
        validatedDisplayRevision = nil
        protecting = false
        wasAtTargetBottom = false
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        tapSource = nil
        tap = nil
    }

    @objc private func recheck() {
        recovery.recheck()
        stopTap()
        scheduleRefresh(delay: 0)
    }

    @objc private func openAccessibility() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc private func toggleStartup() {
        do {
            switch service.status {
            case .enabled, .requiresApproval:
                try service.unregister()
            case .notRegistered, .notFound:
                guard Bundle.main.bundleURL.standardizedFileURL.path == installedPath else {
                    setStatus("先に /Applications/DockStay Select.app へ導入してください。")
                    updateSettings()
                    return
                }
                try service.register()
            @unknown default:
                setStatus("自動起動の状態を取得できません。システム設定を確認してください。")
            }
        } catch {
            setStatus("自動起動を変更できません: \(error.localizedDescription)")
        }
        updateSettings()
    }

    @objc private func openLoginSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func stopFromCLI() { quit() }

    @objc func showWindow() {
        if settings == nil {
            settings = SettingsWindow(
                changeTarget: { [weak self] in self?.changeTarget($0) },
                changeMenuBar: { [weak self] in self?.setMenuBarPreference($0) },
                changeDock: { [weak self] in self?.setDockPreference($0) },
                toggleStartup: { [weak self] in self?.toggleStartup() },
                recheck: { [weak self] in self?.recheck() },
                accessibility: { [weak self] in self?.openAccessibility() },
                loginSettings: { [weak self] in self?.openLoginSettings() },
                quit: { [weak self] in self?.quit() },
                close: { [weak self] in self?.settings = nil })
        }
        updateSettings()
        settings?.showWindow(nil)
        settings?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func showFatal(_ text: String) {
        setStatus(text)
        showWindow()
    }

    func applicationWillTerminate(_ notification: Notification) {
        recovery.terminate()
        if observingDisplays {
            CGDisplayRemoveReconfigurationCallback(Self.displayCallback, Unmanaged.passUnretained(self).toOpaque())
        }
        recovery.invalidateRefresh()
        refreshWork?.cancel()
        stopTap()
        if lockFD >= 0 { close(lockFD) }
    }
}

@main enum Main {
    private static func unregisterForUpdate() throws {
        guard service.status != .notRegistered && service.status != .notFound else { return }
        // SMAppService.h guarantees safe re-registration after this completion.
        let completion = DispatchSemaphore(value: 0)
        var failure: Error?
        service.unregister { error in
            failure = error
            completion.signal()
        }
        guard completion.wait(timeout: .now() + 15) == .success else {
            throw NSError(domain: "DockStaySelect", code: 1, userInfo: [NSLocalizedDescriptionKey:
                "Service unregistration timed out; do not replace or re-register the app yet."])
        }
        if let failure { throw failure }
    }

    static func main() {
        let args = CommandLine.arguments
        let options = Array(args.dropFirst())
        let supported = ["--background", "--service-status", "--register", "--unregister", "--quit"]
        guard options.isEmpty || (options.count == 1 && supported.contains(options[0])) else {
            fputs("usage: DockStaySelect [--background | --service-status | --register | --unregister | --quit]\n", stderr)
            exit(64)
        }
        if args.contains("--quit") {
            DistributedNotificationCenter.default().postNotificationName(Notification.Name(bundleID + ".stop"), object: nil, deliverImmediately: true)
            return
        }
        if args.contains("--service-status") {
            switch service.status {
            case .enabled: print("enabled")
            case .notRegistered, .notFound: print("disabled")
            case .requiresApproval: print("requiresApproval")
            @unknown default: print("unknown"); exit(1)
            }
            return
        }
        if args.contains("--register") || args.contains("--unregister") {
            do {
                if args.contains("--unregister") {
                    try unregisterForUpdate()
                    print("自動起動を解除しました。")
                } else {
                    let installed = installedPath
                    guard Bundle.main.bundleURL.path == installed else { fputs("先にscripts/install.shで導入してください。\n", stderr); exit(1) }
                    if service.status == .enabled { print("自動起動はすでに有効です。"); return }
                    if service.status == .notRegistered || service.status == .notFound { try service.register() }
                    print("service status=\(service.status.rawValue)")
                    if service.status != .enabled { exit(2) }
                }
            } catch { fputs("\(error.localizedDescription)\n", stderr); exit(1) }
            return
        }
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        let delegate = DockStaySelect()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}
