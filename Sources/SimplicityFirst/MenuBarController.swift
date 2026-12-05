import AppKit
import SimplicityFirstCore

@MainActor
final class MenuBarController: NSObject {
    private let coordinator: GuardCoordinator
    private let statusItem: NSStatusItem
    private let statusHeaderItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let errorStatusItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")

    init(coordinator: GuardCoordinator) {
        self.coordinator = coordinator
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        configureMenu()
        coordinator.onChange = { [weak self] in
            self?.refresh()
        }
        refresh()
    }

    private func configureMenu() {
        let menu = NSMenu()

        statusHeaderItem.isEnabled = false
        menu.addItem(statusHeaderItem)

        errorStatusItem.isEnabled = false
        errorStatusItem.isHidden = true
        menu.addItem(errorStatusItem)

        menu.addItem(.separator())

        let copyItem = NSMenuItem(title: "Copy Topic", action: #selector(copyTopic), keyEquivalent: "")
        copyItem.target = self
        menu.addItem(copyItem)

        let testAlertItem = NSMenuItem(title: "Send Test Alert", action: #selector(sendTestAlert), keyEquivalent: "")
        testAlertItem.target = self
        menu.addItem(testAlertItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func refresh() {
        let stateTitle = coordinator.state.displayTitle
        statusHeaderItem.title = "Status: \(stateTitle)"

        if let button = statusItem.button {
            button.image = NSImage(
                systemSymbolName: "shield",
                accessibilityDescription: "Simplicity First — \(stateTitle)"
            )
            button.toolTip = "Simplicity First: \(stateTitle)"
        }

        if let error = coordinator.lastAlertError {
            errorStatusItem.title = "Last Alert Error: \(error)"
            errorStatusItem.isHidden = false
        } else {
            errorStatusItem.isHidden = true
        }
    }

    @objc private func copyTopic() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(coordinator.topic, forType: .string)
    }

    @objc private func sendTestAlert() {
        coordinator.sendTestAlert()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
