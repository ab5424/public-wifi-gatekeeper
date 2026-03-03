import SwiftUI
import WebKit

/// Presents a captive portal web page inside a WKWebView.
/// When the user interacts with the page, interactions can be recorded and saved
/// so they can be replayed automatically on future connections.
struct CaptivePortalView: View {

    @EnvironmentObject var profileManager: WiFiProfileManager
    @EnvironmentObject var captivePortalManager: CaptivePortalManager

    let url: URL
    let ssid: String
    let onDismiss: () -> Void

    @State private var isRecording = false
    @State private var recordedActions: [CaptivePortalAction] = []
    @State private var isSaved = false
    @State private var webViewRef: WKWebView?

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                CaptivePortalWebView(
                    url: url,
                    captivePortalManager: captivePortalManager,
                    isRecording: isRecording,
                    onWebViewCreated: { webViewRef = $0 },
                    onActionsUpdated: { recordedActions = $0 }
                )
                .ignoresSafeArea(edges: .bottom)

                recordingBanner
            }
            .navigationTitle("Sign In")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") { onDismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if !recordedActions.isEmpty && !isSaved {
                        Button("Save Steps") { saveActions() }
                            .bold()
                    }
                }
            }
        }
    }

    // MARK: - Recording Banner

    @ViewBuilder
    private var recordingBanner: some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                if isRecording {
                    Circle()
                        .fill(.red)
                        .frame(width: 10, height: 10)
                    Text("Recording… \(recordedActions.count) step\(recordedActions.count == 1 ? "" : "s") captured")
                        .font(.footnote)
                    Spacer()
                    Button("Stop & Save") {
                        stopRecordingAndSave()
                    }
                    .font(.footnote)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                } else if isSaved {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    Text("Auth steps saved for \"\(ssid)\"")
                        .font(.footnote)
                    Spacer()
                } else {
                    Image(systemName: "info.circle")
                        .foregroundColor(.accentColor)
                    Text("Tap the button below to record your login steps.")
                        .font(.footnote)
                    Spacer()
                    Button("Start Recording") {
                        startRecording()
                    }
                    .font(.footnote)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(.regularMaterial)
        }
    }

    // MARK: - Actions

    private func startRecording() {
        guard let webView = webViewRef else { return }
        recordedActions = []
        isSaved = false
        captivePortalManager.startRecording(webView: webView)
        isRecording = true
    }

    private func stopRecordingAndSave() {
        captivePortalManager.stopRecording()
        isRecording = false
        saveActions()
    }

    private func saveActions() {
        profileManager.saveAuthActions(recordedActions, forSSID: ssid)
        isSaved = true
    }
}

// MARK: - WKWebView wrapper

private struct CaptivePortalWebView: UIViewRepresentable {

    let url: URL
    let captivePortalManager: CaptivePortalManager
    let isRecording: Bool
    let onWebViewCreated: (WKWebView) -> Void
    let onActionsUpdated: ([CaptivePortalAction]) -> Void

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(context.coordinator, name: "captivePortalRecorder")

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        onWebViewCreated(webView)

        let request = URLRequest(url: url)
        webView.load(request)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(captivePortalManager: captivePortalManager, onActionsUpdated: onActionsUpdated)
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        private let captivePortalManager: CaptivePortalManager
        private let onActionsUpdated: ([CaptivePortalAction]) -> Void

        init(captivePortalManager: CaptivePortalManager, onActionsUpdated: @escaping ([CaptivePortalAction]) -> Void) {
            self.captivePortalManager = captivePortalManager
            self.onActionsUpdated = onActionsUpdated
        }

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            captivePortalManager.userContentController(userContentController, didReceive: message)
            DispatchQueue.main.async {
                self.onActionsUpdated(self.captivePortalManager.recordedActions)
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if captivePortalManager.isRecording {
                captivePortalManager.startRecording(webView: webView)
            }
        }
    }
}
