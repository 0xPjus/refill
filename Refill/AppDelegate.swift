import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private let store = UsageStore()
    private var cancellables = Set<AnyCancellable>()
    private var loginController: LoginWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard InstallCheck.passes() else {
            NSApp.terminate(nil)
            return
        }
        NSApp.setActivationPolicy(.accessory)
        MainMenu.ensureEditMenu()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover(_:))

        let content = UsagePopover(
            store: store,
            onSignIn: { [weak self] in self?.showLogin() },
            onAbout: { [weak self] in self?.showAbout() },
            onQuit: { NSApp.terminate(nil) }
        )
        let hosting = NSHostingController(rootView: content)
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting
        popover.behavior = .transient

        Publishers.CombineLatest3(store.$snapshot, store.$needsLogin, store.$isLoading)
            .receive(on: RunLoop.main)
            .sink { [weak self] snapshot, needsLogin, isLoading in
                self?.updateStatusTitle(snapshot: snapshot, needsLogin: needsLogin, isLoading: isLoading)
            }
            .store(in: &cancellables)

        store.start()
        openOnFirstLaunch()
    }

    /// Refill has no window and no Dock icon, so the first launch opens its panel to show
    /// where it went.
    private func openOnFirstLaunch() {
        let key = "didWelcome"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self, !self.popover.isShown else { return }
            self.togglePopover(nil)
        }
    }

    private func showAbout() {
        popover.performClose(nil)
        let font = NSFont.systemFont(ofSize: 11)
        let credits = NSMutableAttributedString(
            string: "Shows how much Claude usage you have left.\nVibecoded with Claude. Not made by or affiliated with Anthropic.\n",
            attributes: [.font: font, .foregroundColor: NSColor.labelColor]
        )
        credits.append(NSAttributedString(
            string: "github.com/0xPjus/refill",
            attributes: [.font: font, .link: URL(string: "https://github.com/0xPjus/refill")!]
        ))
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        credits.addAttribute(.paragraphStyle, value: centered, range: NSRange(location: 0, length: credits.length))
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    private func updateStatusTitle(snapshot: UsageSnapshot?, needsLogin: Bool, isLoading: Bool) {
        guard let button = statusItem?.button else { return }
        button.image = nil
        button.imagePosition = .noImage
        let shown = needsLogin ? [] : [snapshot?.fiveHour, snapshot?.weekly].compactMap { $0 }
        button.attributedTitle = Self.statusTitle(shown: shown, needsLogin: needsLogin, isLoading: isLoading)

        let summary: String
        if let fiveHour = shown.first(where: { $0.id == "five_hour" }), let weekly = shown.first(where: { $0.id == "seven_day" }) {
            summary = "5-hour \(UsageFormat.percent(fiveHour.percent)) · Weekly \(UsageFormat.percent(weekly.percent))"
        } else {
            summary = needsLogin ? "Refill: sign in to Claude" : "Refill"
        }
        button.toolTip = summary
        button.setAccessibilityLabel(summary)
    }

    /// Menu bar text: "5h 30%  W 48%" with dim labels and bold numbers. Numbers turn
    /// orange from 70% and red from 90%. No background, so it blends into the menu bar.
    static func statusTitle(shown: [UsageLimit], needsLogin: Bool, isLoading: Bool, size: CGFloat = NSFont.systemFontSize) -> NSAttributedString {
        let labelFont = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)
        let numberFont = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
        let dim: [NSAttributedString.Key: Any] = [.font: labelFont, .foregroundColor: NSColor.secondaryLabelColor]
        let title = NSMutableAttributedString()

        if !shown.isEmpty {
            for (index, limit) in shown.enumerated() {
                if index > 0 { title.append(NSAttributedString(string: "  ", attributes: dim)) }
                title.append(NSAttributedString(string: limit.shortTitle + " ", attributes: dim))
                title.append(NSAttributedString(
                    string: UsageFormat.percent(limit.percent),
                    attributes: [.font: numberFont, .foregroundColor: UsageLevel(percent: limit.percent).statusColor]
                ))
            }
        } else if needsLogin {
            title.append(NSAttributedString(string: "Refill · sign in", attributes: dim))
        } else {
            title.append(NSAttributedString(string: isLoading ? "Refill …" : "Refill", attributes: dim))
        }
        return title
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            store.refresh()
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func showLogin() {
        popover.performClose(nil)
        if loginController == nil {
            loginController = LoginWindowController(store: store) { [weak self] in
                self?.loginController = nil
            }
        }
        loginController?.present()
    }
}

/// Menu-bar-only apps have no visible menus, so Cmd+C / Cmd+V would not work in the
/// sign-in window without this hidden Edit menu.
enum MainMenu {
    static func ensureEditMenu() {
        let main = NSApp.mainMenu ?? NSMenu()
        let hasPaste = main.items.contains { item in
            item.submenu?.items.contains { $0.action == #selector(NSText.paste(_:)) } == true
        }
        if hasPaste {
            NSApp.mainMenu = main
            return
        }
        if main.items.isEmpty {
            let appItem = NSMenuItem()
            appItem.submenu = NSMenu()
            main.addItem(appItem)
        }
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let editItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }
}
