import SwiftUI
import WebKit

@main
struct WholesaleSearchApp: App {
    var body: some Scene {
        WindowGroup {
            WebView()
                .ignoresSafeArea()
        }
    }
}

/// Shows the bundled Web/index.html. Store links open in Safari, so the
/// user's Parfetts / Booker / Bestway logins (kept by Safari) still apply.
struct WebView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        // The page's barcode button calls window.webkit.messageHandlers.scan.postMessage(null)
        config.userContentController.add(context.coordinator, name: "scan")
        config.websiteDataStore = .default()   // keeps "recent searches" between launches
        let webView = WKWebView(frame: .zero, configuration: config)
        context.coordinator.webView = webView
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .systemGroupedBackground
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.allowsBackForwardNavigationGestures = false

        if let dir = Bundle.main.url(forResource: "Web", withExtension: nil) {
            let index = dir.appendingPathComponent("index.html")
            webView.loadFileURL(index, allowingReadAccessTo: dir)
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        weak var webView: WKWebView?

        // Open the live camera scanner and send the number back to the page.
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "scan", let webView,
                  let top = webView.window?.rootViewController?.topMost else { return }
            let scanner = BarcodeScannerViewController()
            scanner.modalPresentationStyle = .fullScreen
            scanner.onResult = { [weak webView] code in
                guard let code, let data = try? JSONSerialization.data(withJSONObject: [code]),
                      let json = String(data: data, encoding: .utf8) else { return }
                webView?.evaluateJavaScript("window.scanned(\(json)[0])")
            }
            top.present(scanner, animated: true)
        }

        private func openExternally(_ url: URL) {
            UIApplication.shared.open(url)
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else { return decisionHandler(.cancel) }
            if url.isFileURL || url.scheme == "about" || url.scheme == "blob" || url.scheme == "data" {
                decisionHandler(.allow)
            } else {
                openExternally(url)
                decisionHandler(.cancel)
            }
        }

        // target="_blank" links
        func webView(_ webView: WKWebView,
                     createWebViewWith configuration: WKWebViewConfiguration,
                     for action: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = action.request.url { openExternally(url) }
            return nil
        }
    }
}

private extension UIViewController {
    var topMost: UIViewController { presentedViewController?.topMost ?? self }
}
