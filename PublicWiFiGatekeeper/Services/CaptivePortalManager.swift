import Foundation
import WebKit
import Combine

// MARK: - Captive Portal Detection

/// Checks whether the current network has a captive portal by probing Apple's
/// connectivity URL and inspecting the HTTP response code.
final class CaptivePortalDetector {

    private static let probeURL = URL(string: "http://captive.apple.com/hotspot-detect.html")!
    private static let expectedContent = "<HTML><HEAD><TITLE>Success</TITLE></HEAD><BODY>Success</BODY></HTML>"

    /// Asynchronously checks for a captive portal on the current network.
    /// - Parameter completion: Called with `true` if a captive portal was detected, `false` otherwise.
    func detect(completion: @escaping (Bool) -> Void) {
        var request = URLRequest(url: Self.probeURL, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData)
        request.timeoutInterval = 5

        let task = URLSession.shared.dataTask(with: request) { data, response, _ in
            DispatchQueue.main.async {
                guard
                    let httpResponse = response as? HTTPURLResponse,
                    let data,
                    let html = String(data: data, encoding: .utf8)
                else {
                    completion(false)
                    return
                }

                // A 200 response with the expected success body means no captive portal.
                // Any redirect (3xx) or non-matching body indicates a captive portal.
                let hasCaptivePortal = httpResponse.statusCode != 200 ||
                    !html.contains(Self.expectedContent)
                completion(hasCaptivePortal)
            }
        }
        task.resume()
    }

    /// Returns the URL of the captive portal login page by following redirects from the probe URL.
    func resolvePortalURL(completion: @escaping (URL?) -> Void) {
        var request = URLRequest(url: Self.probeURL, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData)
        request.timeoutInterval = 5

        // Use a session that does NOT follow redirects, so we can capture the redirect URL.
        let config = URLSessionConfiguration.ephemeral
        let session = URLSession(configuration: config, delegate: RedirectCapturingDelegate { url in
            completion(url)
        }, delegateQueue: .main)

        let task = session.dataTask(with: request) { _, response, _ in
            if let httpResponse = response as? HTTPURLResponse,
               let location = httpResponse.value(forHTTPHeaderField: "Location"),
               let url = URL(string: location) {
                completion(url)
            } else {
                // Fallback: return nil and let the caller handle it.
                completion(nil)
            }
        }
        task.resume()
    }
}

// MARK: - Redirect Capturing Delegate

private final class RedirectCapturingDelegate: NSObject, URLSessionTaskDelegate {
    private let handler: (URL?) -> Void
    private var called = false

    init(handler: @escaping (URL?) -> Void) {
        self.handler = handler
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        if !called {
            called = true
            handler(request.url)
        }
        // Stop following redirects.
        completionHandler(nil)
    }
}

// MARK: - CaptivePortalManager

/// Manages recording and replaying captive portal authentication flows.
final class CaptivePortalManager: NSObject, ObservableObject {

    // MARK: - Published state

    @Published var isShowingPortal: Bool = false
    @Published var portalURL: URL?
    @Published var isRecording: Bool = false
    @Published var recordedActions: [CaptivePortalAction] = []
    @Published var isReplaying: Bool = false
    @Published var replayProgress: Double = 0

    /// Minimum delay (seconds) inserted between replayed actions to allow the
    /// page to respond to each interaction before the next one fires.
    private static let minActionDelay: TimeInterval = 0.3

    /// Maximum delay (seconds) to wait between captured actions during replay,
    /// capping unusually long pauses the user may have taken while recording.
    private static let maxActionDelay: TimeInterval = 5.0

    // MARK: - Private

    private var webView: WKWebView?
    private var lastActionTime: Date = Date()

    // MARK: - Detection

    func checkForCaptivePortal(completion: @escaping (Bool, URL?) -> Void) {
        detector.detect { [weak self] hasCaptivePortal in
            guard let self else { return }
            if hasCaptivePortal {
                self.detector.resolvePortalURL { url in
                    self.portalURL = url
                    completion(true, url)
                }
            } else {
                completion(false, nil)
            }
        }
    }

    // MARK: - Recording

    func startRecording(webView: WKWebView) {
        self.webView = webView
        recordedActions = []
        isRecording = true
        lastActionTime = Date()
        injectRecordingScript(into: webView)
    }

    func stopRecording() {
        isRecording = false
        removeRecordingScript()
    }

    /// Appends a new action captured from JavaScript.
    func appendAction(_ action: CaptivePortalAction) {
        recordedActions.append(action)
    }

    // MARK: - Replay

    /// Replays the recorded actions in the given web view.
    func replayActions(_ actions: [CaptivePortalAction], in webView: WKWebView, completion: @escaping (Bool) -> Void) {
        guard !actions.isEmpty else {
            completion(true)
            return
        }

        isReplaying = true
        replayProgress = 0
        self.webView = webView

        replay(actions: actions, index: 0, webView: webView) { [weak self] success in
            self?.isReplaying = false
            self?.replayProgress = 1
            completion(success)
        }
    }

    private func replay(
        actions: [CaptivePortalAction],
        index: Int,
        webView: WKWebView,
        completion: @escaping (Bool) -> Void
    ) {
        guard index < actions.count else {
            completion(true)
            return
        }

        let action = actions[index]
        let delay = max(action.delay, Self.minActionDelay)

        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }

            let js = self.javaScript(for: action)
            webView.evaluateJavaScript(js) { _, error in
                if error != nil {
                    // Non-fatal: log and continue.
                }

                let progress = Double(index + 1) / Double(actions.count)
                self.replayProgress = progress
                self.replay(actions: actions, index: index + 1, webView: webView, completion: completion)
            }
        }
    }

    // MARK: - JavaScript generation

    private func javaScript(for action: CaptivePortalAction) -> String {
        let escapedSelector = action.selector
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")

        switch action.type {
        case .tap, .submit:
            return """
            (function() {
                var el = document.querySelector('\(escapedSelector)');
                if (el) { el.click(); return true; }
                return false;
            })();
            """

        case .fill:
            let escapedValue = (action.value ?? "")
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "'", with: "\\'")
            return """
            (function() {
                var el = document.querySelector('\(escapedSelector)');
                if (el) {
                    var nativeInputValueSetter = Object.getOwnPropertyDescriptor(
                        window.HTMLInputElement.prototype, 'value').set;
                    nativeInputValueSetter.call(el, '\(escapedValue)');
                    el.dispatchEvent(new Event('input', { bubbles: true }));
                    return true;
                }
                return false;
            })();
            """

        case .scroll:
            return "window.scrollTo(0, document.body.scrollHeight);"

        case .wait:
            return "(function() { return true; })();"
        }
    }

    // MARK: - Recording script injection

    private func injectRecordingScript(into webView: WKWebView) {
        let script = """
        (function() {
            if (window.__wifiGKRecording) return;
            window.__wifiGKRecording = true;

            function cssSelector(el) {
                if (!el || el.nodeType !== 1) return '';
                if (el.id) return '#' + el.id;
                var path = el.tagName.toLowerCase();
                if (el.className) {
                    path += '.' + Array.from(el.classList).join('.');
                }
                return path;
            }

            document.addEventListener('click', function(e) {
                var sel = cssSelector(e.target);
                window.webkit.messageHandlers.captivePortalRecorder.postMessage({
                    type: 'tap',
                    selector: sel,
                    value: null,
                    pageURL: window.location.href
                });
            }, true);

            document.addEventListener('change', function(e) {
                var el = e.target;
                if (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA' || el.tagName === 'SELECT') {
                    var sel = cssSelector(el);
                    window.webkit.messageHandlers.captivePortalRecorder.postMessage({
                        type: 'fill',
                        selector: sel,
                        value: el.value,
                        pageURL: window.location.href
                    });
                }
            }, true);
        })();
        """
        webView.evaluateJavaScript(script, completionHandler: nil)
    }

    private func removeRecordingScript() {
        webView?.evaluateJavaScript("window.__wifiGKRecording = false;", completionHandler: nil)
    }
}

// MARK: - WKScriptMessageHandler

extension CaptivePortalManager: WKScriptMessageHandler {
    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard
            isRecording,
            let body = message.body as? [String: Any],
            let typeString = body["type"] as? String,
            let type = CaptivePortalAction.ActionType(rawValue: typeString),
            let selector = body["selector"] as? String
        else { return }

        let value = body["value"] as? String
        let pageURL = body["pageURL"] as? String
        let delay = Date().timeIntervalSince(lastActionTime)
        lastActionTime = Date()

        let action = CaptivePortalAction(
            type: type,
            selector: selector,
            value: value,
            delay: min(max(delay, Self.minActionDelay), Self.maxActionDelay),
            pageURL: pageURL
        )
        DispatchQueue.main.async {
            self.appendAction(action)
        }
    }
}
