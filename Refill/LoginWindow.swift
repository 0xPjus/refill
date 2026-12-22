import AppKit
import WebKit

/// A small browser window for signing in to claude.ai. The login is stored by WebKit
/// for this app only; the app never sees the password.
@MainActor
final class LoginWindowController: NSWindowController, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate {
    private let webView: WKWebView
    private let store: UsageStore
    private let onClose: () -> Void
    private let statusLabel = NSTextField(labelWithString: "Loading claude.ai…")
    private let linkField = NSTextField()
    private var urlObservation: NSKeyValueObservation?
    private var checkTask: Task<Void, Never>?
    private var didFinishSignIn = false

    private static let loginURL = URL(string: "https://claude.ai/login")!

    init(store: UsageStore, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 480, height: 600), configuration: WebKitSetup.configuration())

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 720),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Sign in to Claude"
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 420, height: 560)
        super.init(window: window)

        window.delegate = self
        webView.navigationDelegate = self
        webView.uiDelegate = self
        buildLayout(in: window)
        window.center()

        urlObservation = webView.observe(\.url, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.urlChanged() }
        }
        webView.load(URLRequest(url: Self.loginURL))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Layout (plain AppKit so the web view always gets the full space)

    private func buildLayout(in window: NSWindow) {
        let content = NSView()
        window.contentView = content

        let bottom = NSView()
        let tip = NSTextField(wrappingLabelWithString: "Tip: use “Continue with email”. If Claude emails you a sign-in link, right-click it, choose Copy Link, and paste it here.")
        tip.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        tip.textColor = .secondaryLabelColor

        linkField.placeholderString = "Paste sign-in link"
        linkField.target = self
        linkField.action = #selector(openPastedLink)

        let openButton = NSButton(title: "Open", target: self, action: #selector(openPastedLink))
        let reloadButton = NSButton(title: "Reload", target: self, action: #selector(reloadLogin))

        statusLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        statusLabel.textColor = .tertiaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingMiddle

        for view in [webView, bottom] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        for view in [tip, linkField, openButton, reloadButton, statusLabel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            bottom.addSubview(view)
        }

        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: content.topAnchor),
            webView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: bottom.topAnchor),

            bottom.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            bottom.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            bottom.bottomAnchor.constraint(equalTo: content.bottomAnchor),

            tip.topAnchor.constraint(equalTo: bottom.topAnchor, constant: 8),
            tip.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 10),
            tip.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -10),

            linkField.topAnchor.constraint(equalTo: tip.bottomAnchor, constant: 6),
            linkField.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 10),
            openButton.leadingAnchor.constraint(equalTo: linkField.trailingAnchor, constant: 6),
            openButton.centerYAnchor.constraint(equalTo: linkField.centerYAnchor),
            reloadButton.leadingAnchor.constraint(equalTo: openButton.trailingAnchor, constant: 4),
            reloadButton.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -10),
            reloadButton.centerYAnchor.constraint(equalTo: linkField.centerYAnchor),

            statusLabel.topAnchor.constraint(equalTo: linkField.bottomAnchor, constant: 6),
            statusLabel.leadingAnchor.constraint(equalTo: bottom.leadingAnchor, constant: 10),
            statusLabel.trailingAnchor.constraint(equalTo: bottom.trailingAnchor, constant: -10),
            statusLabel.bottomAnchor.constraint(equalTo: bottom.bottomAnchor, constant: -8),
        ])
        // Long text gets cut off instead of making the window wider.
        for label in [tip, statusLabel] {
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        openButton.setContentHuggingPriority(.required, for: .horizontal)
        reloadButton.setContentHuggingPriority(.required, for: .horizontal)
    }

    func present() {
        MainMenu.ensureEditMenu()
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    // MARK: Actions

    @objc private func openPastedLink() {
        let trimmed = linkField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let host = url.host,
              host == "claude.ai" || host.hasSuffix(".claude.ai") else {
            NSSound.beep()
            statusLabel.stringValue = "That doesn't look like a claude.ai link."
            return
        }
        webView.load(URLRequest(url: url))
    }

    @objc private func reloadLogin() {
        webView.load(URLRequest(url: Self.loginURL))
    }

    // MARK: Sign-in detection

    private func urlChanged() {
        showAddress()
        scheduleSignInCheck()
    }

    /// The site and page, without the long codes a sign-in link carries.
    private func showAddress() {
        guard let url = webView.url else { return }
        statusLabel.stringValue = (url.host ?? "") + url.path
    }

    /// Once the page leaves the login screens, check whether usage can be read.
    private func scheduleSignInCheck() {
        guard !didFinishSignIn, let url = webView.url, url.host == "claude.ai" else { return }
        let authPaths = ["/login", "/magic-link", "/verify", "/onboarding", "/logout", "/sso"]
        if authPaths.contains(where: { url.path.hasPrefix($0) }) { return }

        checkTask?.cancel()
        checkTask = Task { @MainActor [weak self] in
            for attempt in 0..<4 {
                try? await Task.sleep(nanoseconds: UInt64(1_500_000_000 + attempt * 2_000_000_000))
                guard let self, !Task.isCancelled else { return }
                if await self.store.refreshNow() {
                    self.didFinishSignIn = true
                    self.close()
                    return
                }
            }
        }
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        statusLabel.stringValue = "Loading \(webView.url?.host ?? "claude.ai")…"
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        showAddress()
        scheduleSignInCheck()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        showError(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        showError(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        statusLabel.stringValue = "The page crashed. Reloading…"
        webView.reload()
    }

    private func showError(_ error: Error) {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        statusLabel.stringValue = "Error: \(nsError.localizedDescription) (\(nsError.code))"
    }

    // MARK: WKUIDelegate

    // Sign-in buttons that open a popup load in this same window instead.
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
        }
        return nil
    }

    // MARK: NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        checkTask?.cancel()
        urlObservation = nil
        store.refresh()
        onClose()
    }
}

/// Shared web view setup: one persistent login store, and a Safari-style user agent
/// so claude.ai treats the app like the Safari browser it is built on.
enum WebKitSetup {
    static func configuration() -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.applicationNameForUserAgent = "Version/18.0 Safari/605.1.15"
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        return configuration
    }
}
