import SwiftUI
import WebKit

/// Local Living-Orb canvas. Only the color tier and motion preference enter the page.
struct LivingOrbView {
    let level: Int
    let playing: Bool
    /// True once the orb is on screen, false when WebKit drops the page and it has to load again.
    var onReady: (Bool) -> Void = { _ in }

    private static let template: String = {
        guard let url = Bundle.main.url(forResource: "LivingOrb", withExtension: "html"),
              let html = try? String(contentsOf: url, encoding: .utf8) else {
            assertionFailure("Missing LivingOrb.html")
            return ""
        }
        return html
    }()

    final class Coordinator: NSObject, WKNavigationDelegate {
        var level: Int?
        var playing = false
        var onReady: (Bool) -> Void = { _ in }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            syncMotion(webView)
            onReady(true)
        }

        func syncMotion(_ view: WKWebView) {
            view.evaluateJavaScript("window.livingOrb?.setPlaying(\(playing))")
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            onReady(false)
            webView.reload()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func makeCanvas(_ context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.underPageBackgroundColor = .clear
        #if os(macOS)
        // WebKit otherwise paints a page backing even with transparent CSS.
        view.setValue(false, forKey: "drawsBackground")
        #else
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        #endif
        return view
    }

    private func update(_ view: WKWebView, _ context: Context) {
        let state = context.coordinator
        let changed = playing != state.playing
        state.playing = playing
        state.onReady = onReady
        if state.level != level {
            state.level = level
            let html = Self.template.replacingOccurrences(of: "__LEVEL__", with: String(level))
                .replacingOccurrences(of: "__PLAYING__", with: String(playing))
            view.loadHTMLString(html, baseURL: nil)
        } else if changed && !view.isLoading {
            state.syncMotion(view)
        }
    }
}

#if os(macOS)
extension LivingOrbView: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView { makeCanvas(context) }
    func updateNSView(_ view: WKWebView, context: Context) { update(view, context) }
}
#else
extension LivingOrbView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView {
        let view = makeCanvas(context)
        view.scrollView.isScrollEnabled = false
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) { update(view, context) }
}
#endif
