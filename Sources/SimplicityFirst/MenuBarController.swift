import AppKit
import SimplicityFirstCore

@MainActor
final class MenuBarController: NSObject {
    private let coordinator: GuardCoordinator
    private let statusItem: NSStatusItem
    private let statusHeaderItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let errorStatusItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let armActionItem = NSMenuItem(title: "Arm", action: nil, keyEquivalent: "")
    private let sirenToggleItem = NSMenuItem(title: "Siren: Off", action: nil, keyEquivalent: "")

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

        armActionItem.action = #selector(toggleArming)
        armActionItem.target = self
        menu.addItem(armActionItem)

        sirenToggleItem.action = #selector(toggleSiren)
        sirenToggleItem.target = self
        menu.addItem(sirenToggleItem)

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

        let symbolName: String
        let buttonTitle: String
        switch coordinator.state {
        case .disarmed:
            symbolName = "shield"
            buttonTitle = ""
            armActionItem.title = "Arm"
            armActionItem.isEnabled = true
        case .arming(let remainingSeconds):
            symbolName = "shield.lefthalf.filled"
            buttonTitle = " \(remainingSeconds)"
            armActionItem.title = "Cancel Arming"
            armActionItem.isEnabled = true
        case .armed:
            symbolName = "shield.fill"
            buttonTitle = ""
            armActionItem.title = "Armed (Unlock macOS to Disarm)"
            armActionItem.isEnabled = false
        case .gracePeriod:
            symbolName = "shield.fill"
            buttonTitle = ""
            armActionItem.title = "Grace Period (Unlock macOS to Disarm)"
            armActionItem.isEnabled = false
        }

        if let button = statusItem.button {
            button.image = NSImage(
                systemSymbolName: symbolName,
                accessibilityDescription: "Simplicity First — \(stateTitle)"
            )
            button.title = buttonTitle
            button.toolTip = "Simplicity First: \(stateTitle)"
        }

        if let error = coordinator.lastAlertError {
            errorStatusItem.title = "Last Alert Error: \(error)"
            errorStatusItem.isHidden = false
        } else {
            errorStatusItem.isHidden = true
        }

        sirenToggleItem.state = coordinator.isSirenEnabled ? .on : .off
        sirenToggleItem.title = coordinator.isSirenEnabled ? "Siren: On" : "Siren: Off"
    }

    @objc private func toggleArming() {
        switch coordinator.state {
        case .disarmed:
            coordinator.arm()
        case .arming:
            coordinator.cancelArming()
        case .armed, .gracePeriod:
            break
        }
    }

    @objc private func toggleSiren() {
        coordinator.toggleSiren()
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
