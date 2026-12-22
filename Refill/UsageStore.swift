import AppKit
import Foundation
import ServiceManagement
import WebKit

@MainActor
final class UsageStore: ObservableObject {
    @Published private(set) var snapshot: UsageSnapshot?
    @Published private(set) var needsLogin = false
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    private lazy var fetcher = UsageFetcher()
    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?

    /// A panel with numbers already in it, for the README pictures.
    static func sample(_ snapshot: UsageSnapshot?) -> UsageStore {
        let store = UsageStore()
        store.snapshot = snapshot
        store.needsLogin = snapshot == nil
        store.launchAtLogin = true
        return store
    }

    func start() {
        refresh()
        // Every 3 minutes, plus each time the panel opens.
        let timer = Timer.scheduledTimer(withTimeInterval: 180, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        timer.tolerance = 20
        self.timer = timer
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                self?.refresh()
            }
        }
    }

    func refresh() {
        Task { await refreshNow() }
    }

    /// Returns true when usage was loaded successfully.
    @discardableResult
    func refreshNow() async -> Bool {
        if isLoading { return false }
        isLoading = true
        defer { isLoading = false }

        switch await fetcher.fetch() {
        case .success(let snapshot):
            self.snapshot = snapshot
            needsLogin = false
            errorMessage = nil
            return true
        case .needsLogin:
            snapshot = nil
            needsLogin = true
            errorMessage = nil
            return false
        case .failure(let message):
            errorMessage = message
            return false
        }
    }

    func signOut() {
        Task {
            let dataStore = WKWebsiteDataStore.default()
            let types = WKWebsiteDataStore.allWebsiteDataTypes()
            let records = await dataStore.dataRecords(ofTypes: types)
            let claudeRecords = records.filter { $0.displayName.localizedCaseInsensitiveContains("claude") }
            await dataStore.removeData(ofTypes: types, for: claudeRecords)
            fetcher.resetPage()
            snapshot = nil
            needsLogin = true
            errorMessage = nil
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            if SMAppService.mainApp.status == .requiresApproval {
                errorMessage = "Allow Refill in System Settings > General > Login Items."
            }
        } catch {
            errorMessage = "Couldn't change Open at login: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func openUsagePage() {
        if let url = URL(string: "https://claude.ai/settings/usage") {
            NSWorkspace.shared.open(url)
        }
    }
}
