import AppKit
import WebKit

/// The Gobbo window: both mascots on a little stage, ready to walk when you click them. Opens from the menu bar, or when Gobbo is opened again. Only exists while it's open.
/// See home.html.
@MainActor
final class HomeWindow: NSObject, WKScriptMessageHandler, WKNavigationDelegate, NSWindowDelegate {
    /// "stretch", "water", "intro", or "settings".
    var onAction: ((String) -> Void)?

    private let resources: URL
    private var window: NSWindow?
    private var webView: WKWebView?
    private var ready = false
    private var queued: [String] = []

    init(resources: URL) {
        self.resources = resources
    }

    var isOpen: Bool { window?.isVisible ?? false }

    func show(_ state: [String: Any]) {
        let w = window ?? make()
        let reopening = !w.isVisible
        push(state, animate: reopening)
        if reopening { w.center() }
        if #available(macOS 14, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
        w.makeKeyAndOrderFront(nil)
    }

    /// Keeps an open window current (a new pick from the menu, a stretch done) without replaying the welcome.
    func update(_ state: [String: Any]) {
        if isOpen { push(state, animate: false) }
    }

    private func push(_ state: [String: Any], animate: Bool) {
        let data = (try? JSONSerialization.data(withJSONObject: state)) ?? Data("{}".utf8)
        let js = "window.home(\(String(decoding: data, as: UTF8.self)), \(animate))"
        run(js)
    }

    private func run(_ js: String) {
        if ready { webView?.evaluateJavaScript(js) } else { queued.append(js) }
    }

    private func make() -> NSWindow {
        let size = NSRect(x: 0, y: 0, width: 680, height: 470)
        let cfg = WKWebViewConfiguration()
        let web = WKWebView(frame: size, configuration: cfg)
        web.setValue(false, forKey: "drawsBackground")
        web.navigationDelegate = self
        cfg.userContentController.add(self, name: "home")
        let w = NSWindow(contentRect: size, styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.title = "Gobbo"
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.backgroundColor = NSColor(name: nil) { appearance in   // matches home.html, so opening never flashes white
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 0x1D / 255, green: 0x19 / 255, blue: 0x17 / 255, alpha: 1)
                : NSColor(srgbRed: 0xFF / 255, green: 0xFC / 255, blue: 0xF9 / 255, alpha: 1)
        }
        w.contentView = web
        w.delegate = self
        web.loadFileURL(resources.appendingPathComponent("home.html"), allowingReadAccessTo: resources)
        window = w
        webView = web
        return w
    }

    // Let go of the page (and WebKit's helper processes) as it closes.
    func windowWillClose(_ notification: Notification) {
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "home")
        webView?.navigationDelegate = nil
        window?.delegate = nil
        window = nil
        webView = nil
        ready = false
        queued = []
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        ready = true
        queued.forEach { webView.evaluateJavaScript($0) }
        queued = []
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        window?.close()
    }

    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        if action == "close" { return window?.performClose(nil) ?? () }
        onAction?(action)
    }
}
