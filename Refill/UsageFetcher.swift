import Foundation
import WebKit

enum FetchResult {
    case success(UsageSnapshot)
    case needsLogin
    case failure(String)
}

/// Reads usage from claude.ai's own internal endpoints (the ones the Settings > Usage
/// page uses). It runs the requests inside a hidden web view that shares the login
/// from the sign-in window, so no password or cookie ever passes through this code.
@MainActor
final class UsageFetcher: NSObject, WKNavigationDelegate {
    private let webView: WKWebView
    private var isPageLoaded = false
    private var isPageLoading = false
    private var loadWaiters: [CheckedContinuation<Bool, Never>] = []
    private var loadGeneration = 0

    private static let pageURL = URL(string: "https://claude.ai/api/organizations")!
    private static let blockedMarker = "__blocked__"

    override init() {
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), configuration: WebKitSetup.configuration())
        super.init()
        webView.navigationDelegate = self
    }

    func resetPage() {
        isPageLoaded = false
    }

    func fetch() async -> FetchResult {
        let first = await runOnce()
        if case .failure(let message) = first, message == Self.blockedMarker {
            // A stale page or a Cloudflare check: reload once and try again.
            isPageLoaded = false
            let second = await runOnce()
            if case .failure(let retryMessage) = second, retryMessage == Self.blockedMarker {
                return .failure("claude.ai didn't answer properly. Refill tries again in a few minutes.")
            }
            return second
        }
        return first
    }

    private func runOnce() async -> FetchResult {
        guard await ensurePageLoaded() else {
            return .failure("Couldn't reach claude.ai. Check your internet connection.")
        }
        do {
            let raw = try await webView.callAsyncJavaScript(Self.script, arguments: [:], in: nil, contentWorld: .page)
            guard let text = raw as? String,
                  let data = text.data(using: .utf8),
                  let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return .failure("Unexpected response from claude.ai.")
            }
            if let error = object["error"] as? String {
                switch error {
                case "auth":
                    return .needsLogin
                case "blocked":
                    return .failure(Self.blockedMarker)
                default:
                    let status = (object["status"] as? NSNumber)?.intValue ?? 0
                    return .failure("claude.ai returned an error (\(status)).")
                }
            }
            guard let usage = object["usage"] as? [String: Any] else {
                return .failure("Usage data wasn't in the expected format.")
            }
            let snapshot = UsageParser.parse(usage)
            if snapshot.limits.isEmpty {
                return .failure("No usage limits found for this account.")
            }
            return .success(snapshot)
        } catch {
            isPageLoaded = false
            return .failure(Self.blockedMarker)
        }
    }

    private func ensurePageLoaded() async -> Bool {
        if isPageLoaded { return true }
        return await withCheckedContinuation { continuation in
            loadWaiters.append(continuation)
            guard !isPageLoading else { return }
            isPageLoading = true
            loadGeneration += 1
            let generation = loadGeneration
            webView.load(URLRequest(url: Self.pageURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 25_000_000_000)
                guard let self, self.isPageLoading, self.loadGeneration == generation else { return }
                self.webView.stopLoading()
                self.finishLoading(success: false)
            }
        }
    }

    private func finishLoading(success: Bool) {
        isPageLoading = false
        isPageLoaded = success
        let waiters = loadWaiters
        loadWaiters.removeAll()
        waiters.forEach { $0.resume(returning: success) }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        finishLoading(success: true)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finishLoading(success: false)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finishLoading(success: false)
    }

    private static let script = """
    const get = async (path) => {
      const res = await fetch(path, { credentials: 'include', headers: { 'Accept': 'application/json' } });
      const type = res.headers.get('content-type') || '';
      const isJSON = type.includes('application/json');
      let body = null;
      if (isJSON) { try { body = await res.json(); } catch (e) { body = null; } }
      return { status: res.status, ok: res.ok, isJSON: isJSON, body: body };
    };
    const isAuthError = (r) => r.status === 401 || (r.status === 403 && r.isJSON);

    const orgs = await get('/api/organizations');
    if (isAuthError(orgs)) return JSON.stringify({ error: 'auth', status: orgs.status });
    if (!orgs.isJSON) return JSON.stringify({ error: 'blocked', status: orgs.status });
    if (!orgs.ok) return JSON.stringify({ error: 'http', status: orgs.status });

    const list = Array.isArray(orgs.body) ? orgs.body : [];
    if (list.length === 0) return JSON.stringify({ error: 'auth', status: 0 });
    const org = list.find(o => Array.isArray(o.capabilities) && o.capabilities.includes('chat')) || list[0];

    const usage = await get('/api/organizations/' + encodeURIComponent(org.uuid) + '/usage');
    if (isAuthError(usage)) return JSON.stringify({ error: 'auth', status: usage.status });
    if (!usage.isJSON) return JSON.stringify({ error: 'blocked', status: usage.status });
    if (!usage.ok) return JSON.stringify({ error: 'http', status: usage.status });
    return JSON.stringify({ usage: usage.body });
    """
}
