import SwiftUI
import WebKit
import UIKit

@main
struct PerfumeStoreApp: App {
    var body: some Scene {
        WindowGroup { StoreScreen() }
    }
}

final class StoreState: ObservableObject {
    @Published var loading = true
    @Published var failed = false
    weak var webView: WKWebView?
    #if MININA_STORE
    static let storePath = "/Perfume-by-Minina/"
    #else
    static let storePath = "/perfume-app/"
    #endif
    static let storeURL = URL(string: "https://vadimskobenko-collab.github.io" + storePath)!
    func reload() {
        failed = false
        loading = true
        webView?.load(URLRequest(url: Self.storeURL))
    }
}

struct StoreScreen: View {
    @StateObject private var state = StoreState()
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            StoreWebView(state: state)
            if state.loading && !state.failed {
                ProgressView().tint(.white).allowsHitTesting(false)
            }
            if state.failed {
                VStack(spacing: 16) {
                    Image(systemName: "wifi.exclamationmark").font(.largeTitle)
                    Text("Не удалось загрузить магазин").font(.headline)
                    Text("Проверьте интернет-соединение.")
                        .font(.subheadline)
                    Button("Повторить") { state.reload() }
                        .buttonStyle(.borderedProminent)
                        .tint(.white)
                        .foregroundStyle(.black)
                }
                .foregroundStyle(.white)
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct StoreWebView: UIViewRepresentable {
    @ObservedObject var state: StoreState

    func makeCoordinator() -> Coordinator { Coordinator(state: state) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = .black
        view.scrollView.backgroundColor = .black
        view.allowsBackForwardNavigationGestures = true
        state.webView = view
        view.load(URLRequest(url: StoreState.storeURL))
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let state: StoreState
        init(state: StoreState) { self.state = state }

        private func isStore(_ url: URL) -> Bool {
            url.scheme == "https" &&
            url.host == "vadimskobenko-collab.github.io" &&
            (url.path == String(StoreState.storePath.dropLast()) || url.path.hasPrefix(StoreState.storePath))
        }
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else {
                decisionHandler(.cancel); return
            }
            if action.targetFrame?.isMainFrame == false {
                decisionHandler(.allow); return
            }
            if isStore(url) {
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
                if action.navigationType == .linkActivated || action.targetFrame == nil || url.host == "t.me",
                   ["https", "http", "mailto", "tel", "tg"].contains(url.scheme ?? "") {
                    UIApplication.shared.open(url)
                }
            }
        }
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url {
                if isStore(url) { webView.load(navigationAction.request) }
                else if ["https", "http", "mailto", "tel", "tg"].contains(url.scheme ?? "") {
                    UIApplication.shared.open(url)
                }
            }
            return nil
        }
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            state.loading = true; state.failed = false
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            state.loading = false; state.failed = false
        }
        private func fail(_ error: Error) {
            if (error as NSError).code == NSURLErrorCancelled { return }
            state.loading = false; state.failed = true
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            fail(error)
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            fail(error)
        }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            state.loading = false; state.failed = true
        }
    }
}
