import AppKit
import ServiceManagement

struct DisplayChoice: Equatable {
    let key: String
    let title: String
    let enabled: Bool
}

/// Created only while settings are open; the app retains no controls after close.
final class SettingsWindow: NSWindowController, NSWindowDelegate {
    private static let contentWidth: CGFloat = 380
    private static let indentWidth: CGFloat = 20
    private static let horizontalInset: CGFloat = 20
    private static let verticalInset: CGFloat = 16

    private let status = NSTextField(wrappingLabelWithString: "")
    private let accessibilityButton = NSButton(title: "アクセシビリティ設定を開く…", target: nil, action: nil)
    private let targetDisplay = NSPopUpButton(frame: .zero, pullsDown: false)
    private var displayedChoices: [DisplayChoice] = []
    private var displayedSelection: String?
    private let startup = NSButton(checkboxWithTitle: "ログイン時に起動", target: nil, action: nil)
    private let startupNote = NSTextField(wrappingLabelWithString: "")
    private let loginButton = NSButton(title: "システム設定で許可…", target: nil, action: nil)
    private let startupDetail = NSStackView()
    private let menuBar = NSButton(checkboxWithTitle: "メニューバーにアイコンを表示", target: nil, action: nil)
    private let dock = NSButton(checkboxWithTitle: "Dockに自身のアイコンを表示", target: nil, action: nil)
    private let hiddenIconsContainer = NSStackView()
    private let changeTarget: (String) -> Void
    private let changeMenuBar: (Bool) -> Void
    private let changeDock: (Bool) -> Void
    private let toggleStartup: () -> Void
    private let recheck: () -> Void
    private let accessibility: () -> Void
    private let loginSettings: () -> Void
    private let quit: () -> Void
    private let close: () -> Void

    init(changeTarget: @escaping (String) -> Void, changeMenuBar: @escaping (Bool) -> Void,
         changeDock: @escaping (Bool) -> Void,
         toggleStartup: @escaping () -> Void, recheck: @escaping () -> Void,
         accessibility: @escaping () -> Void, loginSettings: @escaping () -> Void,
         quit: @escaping () -> Void, close: @escaping () -> Void) {
        self.changeTarget = changeTarget
        self.changeMenuBar = changeMenuBar
        self.changeDock = changeDock
        self.toggleStartup = toggleStartup
        self.recheck = recheck
        self.accessibility = accessibility
        self.loginSettings = loginSettings
        self.quit = quit
        self.close = close

        let initialWidth = Self.contentWidth + Self.horizontalInset * 2
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: initialWidth, height: 200),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "DockStay Select 設定"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self

        func configureVerticalFit(_ view: NSView) {
            view.setContentHuggingPriority(.defaultHigh, for: .vertical)
            view.setContentCompressionResistancePriority(.required, for: .vertical)
        }
        func configureButton(_ button: NSButton, _ action: Selector) {
            button.target = self
            button.action = action
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
            configureVerticalFit(button)
        }
        func configureWrapping(_ field: NSTextField, width: CGFloat, secondary: Bool = false) {
            if secondary {
                field.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
                field.textColor = .secondaryLabelColor
            }
            field.preferredMaxLayoutWidth = width
            field.translatesAutoresizingMaskIntoConstraints = false
            field.widthAnchor.constraint(equalToConstant: width).isActive = true
            configureVerticalFit(field)
        }
        func configureVerticalStack(_ stack: NSStackView, views: [NSView], spacing: CGFloat, indent: CGFloat = 0) {
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = spacing
            stack.detachesHiddenViews = true
            stack.translatesAutoresizingMaskIntoConstraints = false
            if indent > 0 {
                stack.edgeInsets = NSEdgeInsets(top: 0, left: indent, bottom: 0, right: 0)
            }
            stack.setHuggingPriority(.defaultHigh, for: .vertical)
            stack.setClippingResistancePriority(.required, for: .vertical)
            for view in views { stack.addArrangedSubview(view) }
        }
        func separator() -> NSBox {
            let box = NSBox(frame: NSRect(x: 0, y: 0, width: Self.contentWidth, height: 1))
            box.boxType = .separator
            box.translatesAutoresizingMaskIntoConstraints = false
            box.widthAnchor.constraint(equalToConstant: Self.contentWidth).isActive = true
            box.heightAnchor.constraint(equalToConstant: 1).isActive = true
            return box
        }

        let statusCaption = NSTextField(labelWithString: "状態")
        statusCaption.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
        statusCaption.textColor = .secondaryLabelColor
        statusCaption.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        statusCaption.setContentCompressionResistancePriority(.required, for: .horizontal)
        configureVerticalFit(statusCaption)

        configureWrapping(status, width: Self.contentWidth)
        configureButton(accessibilityButton, #selector(openAccessibility))
        accessibilityButton.isHidden = true

        let statusGroup = NSStackView()
        configureVerticalStack(statusGroup, views: [statusCaption, status, accessibilityButton], spacing: 3)
        statusGroup.setCustomSpacing(8, after: status)

        let targetLabel = NSTextField(labelWithString: "固定先モニター")
        targetLabel.setContentHuggingPriority(.required, for: .horizontal)
        targetLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        configureVerticalFit(targetLabel)

        targetDisplay.target = self
        targetDisplay.action = #selector(targetChanged)
        targetDisplay.menu?.autoenablesItems = false
        targetDisplay.setContentHuggingPriority(.defaultLow, for: .horizontal)
        targetDisplay.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        configureVerticalFit(targetDisplay)

        let targetRow = NSStackView(views: [targetLabel, targetDisplay])
        targetRow.orientation = .horizontal
        targetRow.alignment = .firstBaseline
        targetRow.distribution = .fill
        targetRow.spacing = 10
        targetRow.translatesAutoresizingMaskIntoConstraints = false
        targetRow.widthAnchor.constraint(equalToConstant: Self.contentWidth).isActive = true
        targetRow.setHuggingPriority(.defaultHigh, for: .vertical)
        targetRow.setClippingResistancePriority(.required, for: .vertical)

        configureButton(startup, #selector(startupChanged))
        startup.allowsMixedState = true
        configureWrapping(startupNote, width: Self.contentWidth - Self.indentWidth, secondary: true)
        startupNote.isHidden = true
        configureButton(loginButton, #selector(openLoginSettings))
        loginButton.isHidden = true
        configureVerticalStack(startupDetail, views: [startupNote, loginButton], spacing: 6, indent: Self.indentWidth)
        startupDetail.isHidden = true

        let startupGroup = NSStackView()
        configureVerticalStack(startupGroup, views: [startup, startupDetail], spacing: 4)

        configureButton(menuBar, #selector(menuBarChanged))
        configureButton(dock, #selector(dockChanged))
        let hiddenIconsNote = NSTextField(wrappingLabelWithString: "両方OFFでも動作を続けます。Finderからアプリを開くと設定を表示できます。")
        configureWrapping(hiddenIconsNote, width: Self.contentWidth - Self.indentWidth, secondary: true)
        configureVerticalStack(hiddenIconsContainer, views: [hiddenIconsNote], spacing: 0, indent: Self.indentWidth)
        hiddenIconsContainer.isHidden = true

        let visibilityGroup = NSStackView()
        configureVerticalStack(visibilityGroup, views: [menuBar, dock, hiddenIconsContainer], spacing: 6)
        visibilityGroup.setCustomSpacing(4, after: dock)

        let recheckButton = NSButton(title: "状態を再確認", target: nil, action: nil)
        configureButton(recheckButton, #selector(recheckClicked))
        let quitButton = NSButton(title: "DockStay Selectを終了", target: nil, action: nil)
        configureButton(quitButton, #selector(quitClicked))

        let actions = NSStackView()
        actions.orientation = .horizontal
        actions.alignment = .centerY
        actions.spacing = 12
        actions.translatesAutoresizingMaskIntoConstraints = false
        actions.addView(recheckButton, in: .leading)
        actions.addView(quitButton, in: .trailing)
        actions.widthAnchor.constraint(equalToConstant: Self.contentWidth).isActive = true
        actions.setHuggingPriority(.defaultLow, for: .horizontal)
        actions.setHuggingPriority(.defaultHigh, for: .vertical)
        actions.setClippingResistancePriority(.required, for: .vertical)

        let content = NSStackView()
        configureVerticalStack(content, views: [
            statusGroup,
            separator(),
            targetRow,
            startupGroup,
            visibilityGroup,
            separator(),
            actions
        ], spacing: 12)

        let root = window.contentView!
        root.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: Self.horizontalInset),
            content.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -Self.horizontalInset),
            content.topAnchor.constraint(equalTo: root.topAnchor, constant: Self.verticalInset),
            content.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -Self.verticalInset),
            content.widthAnchor.constraint(equalToConstant: Self.contentWidth)
        ])
        fitWindow()
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(message: String, choices: [DisplayChoice], selectedKey: String,
                showInMenuBar: Bool, showInDock: Bool, startup serviceStatus: SMAppService.Status,
                startupDescription: String, trusted: Bool) {
        if status.stringValue != message { status.stringValue = message }
        accessibilityButton.isHidden = trusted
        if displayedChoices != choices || displayedSelection != selectedKey {
            targetDisplay.removeAllItems()
            for choice in choices {
                let item = NSMenuItem(title: choice.title, action: nil, keyEquivalent: "")
                item.representedObject = choice.key
                item.isEnabled = choice.enabled
                targetDisplay.menu?.addItem(item)
            }
            if let selected = targetDisplay.itemArray.first(where: {
                ($0.representedObject as? String) == selectedKey
            }) {
                targetDisplay.select(selected)
            } else {
                let unavailable = NSMenuItem(title: "選択した画面（未接続）", action: nil, keyEquivalent: "")
                unavailable.representedObject = selectedKey
                unavailable.isEnabled = false
                targetDisplay.menu?.addItem(unavailable)
                targetDisplay.select(unavailable)
            }
            displayedChoices = choices
            displayedSelection = selectedKey
        }
        menuBar.state = showInMenuBar ? .on : .off
        dock.state = showInDock ? .on : .off
        hiddenIconsContainer.isHidden = showInMenuBar || showInDock

        let showStartupNote: Bool
        switch serviceStatus {
        case .enabled:
            startup.state = .on
            showStartupNote = false
        case .requiresApproval:
            startup.state = .mixed
            showStartupNote = true
        case .notRegistered:
            startup.state = .off
            showStartupNote = false
        case .notFound:
            startup.state = .off
            showStartupNote = true
        @unknown default:
            startup.state = .off
            showStartupNote = true
        }
        let startupText = startupDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let shouldShowNote = showStartupNote && !startupText.isEmpty
        if startupNote.stringValue != (shouldShowNote ? startupText : "") {
            startupNote.stringValue = shouldShowNote ? startupText : ""
        }
        startupNote.isHidden = !shouldShowNote
        loginButton.isHidden = serviceStatus != .requiresApproval
        startupDetail.isHidden = startupNote.isHidden && loginButton.isHidden

        fitWindow()
        if let window, !window.isVisible {
            window.center()
        }
    }

    private func fitWindow() {
        guard let window, let root = window.contentView else { return }
        window.layoutIfNeeded()
        let target = root.fittingSize
        guard target.width > 0, target.height > 0 else { return }
        if abs(root.frame.width - target.width) >= 0.5 || abs(root.frame.height - target.height) >= 0.5 {
            let frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: target))
            let origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
            window.setFrame(NSRect(origin: origin, size: frame.size), display: window.isVisible)
            window.layoutIfNeeded()
        }
    }

    func windowWillClose(_ notification: Notification) { close() }
    @objc private func targetChanged() {
        guard let item = targetDisplay.selectedItem, item.isEnabled,
              let key = item.representedObject as? String else { return }
        changeTarget(key)
    }
    @objc private func menuBarChanged() { changeMenuBar(menuBar.state == .on) }
    @objc private func dockChanged() { changeDock(dock.state == .on) }
    @objc private func startupChanged() { toggleStartup() }
    @objc private func recheckClicked() { recheck() }
    @objc private func openAccessibility() { accessibility() }
    @objc private func openLoginSettings() { loginSettings() }
    @objc private func quitClicked() { quit() }
}
