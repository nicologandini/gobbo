import AppKit
import WebKit

/// A mascot's visit to the top of the screen. It peeks out from behind the left edge, steps out, and
/// either walks to the other side (stretch) or stays and has a drink (water). The window is only as big
/// as the mascot, so everything else on screen stays clickable. walk.html does the acting. Like the card,
/// the window only exists during a visit.
@MainActor
final class Walker: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    var onAction: ((String) -> Void)?

    private static let size = CGSize(width: 150, height: 150)
    private static let pointsPerSecond: CGFloat = 75
    private static let enterSeconds = 6.0    // peek and step out, see walk.html
    private static let drinkSeconds = 8.0
    private static let exitSeconds = 1.4

    private let resources: URL
    private var panel: CardPanel?
    private var webView: CardWebView?
    private var mover: Timer?
    private var kind = Kind.stretch
    private var mascot = ""
    private var seconds = 22.0
    private var elapsed = 0.0
    private var lastFrame = Date()
    private var frame = 1.0 / 30
    private var held = false
    private var generation = 0

    init(resources: URL) {
        self.resources = resources
    }

    var isVisible: Bool { panel != nil }

    /// Returns how long the visit takes, or nil when there's no screen for it.
    func walk(_ kind: Kind, _ mascot: String) -> Double? {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
                ?? NSScreen.main ?? NSScreen.screens.first else { return nil }
        tearDown()
        generation += 1
        self.kind = kind
        self.mascot = mascot
        let vf = screen.visibleFrame
        // Never leaves the screen: the page hides the mascot behind the window's own edges.
        path = (vf.minX, vf.maxX - Self.size.width, vf.maxY - Self.size.height)
        seconds = kind == .water ? Self.drinkSeconds : min(40, max(12, Double((path.to - path.from) / Self.pointsPerSecond)))
        elapsed = 0
        held = false
        let (p, web) = CardPanel.hosting(self, size: Self.size)
        panel = p
        webView = web
        web.navigationDelegate = self
        p.setFrameOrigin(NSPoint(x: path.from, y: path.y))
        web.loadFileURL(resources.appendingPathComponent("walk.html"), allowingReadAccessTo: resources)
        return Self.enterSeconds + seconds + Self.exitSeconds
    }

    private var path: (from: CGFloat, to: CGFloat, y: CGFloat) = (0, 0, 0)

    /// Fades out and goes, mid-visit or not.
    func leave() {
        guard isVisible else { return }
        mover?.invalidate()
        mover = nil
        generation += 1
        let g = generation
        webView?.evaluateJavaScript("window.leave()")
        Task { [weak self] in   // in case the page never posts "gone"
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard let self, self.generation == g else { return }
            self.tearDown()
        }
    }

    func tearDown() {
        mover?.invalidate()
        mover = nil
        panel?.dismantle()
        panel = nil
        webView = nil
    }

    private func start() {
        panel?.orderFrontRegardless()
        webView?.evaluateJavaScript("window.walk({ kind: \(json(kind.rawValue)), seconds: \(seconds), who: \(json(mascot)) })")
        lastFrame = Date()
        // Only a walker's window goes anywhere, so a drink just checks for the end now and then.
        frame = kind == .water ? 0.25 : 1.0 / 30
        let t = Timer(timeInterval: frame, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.move() }
        }
        RunLoop.main.add(t, forMode: .common)
        mover = t
    }

    private func move() {
        let now = Date()
        let dt = min(frame * 3, now.timeIntervalSince(lastFrame))   // a hiccup doesn't make anyone teleport
        lastFrame = now
        guard !held else { return }
        elapsed += dt
        if elapsed >= Self.enterSeconds + seconds + Self.exitSeconds {
            tearDown()
            onAction?("walked")
            return
        }
        guard kind == .stretch else { return }
        let t = min(1, max(0, (elapsed - Self.enterSeconds) / seconds))
        // Whole points only: same stop-motion feel, and no subpixel redraws.
        let x = (path.from + (path.to - path.from) * CGFloat(t)).rounded()
        if panel?.frame.minX != x { panel?.setFrameOrigin(NSPoint(x: x, y: path.y)) }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView === self.webView { start() }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        debug("walk page was killed")
        tearDown()
        onAction?("crashed")
    }

    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.webView === webView, let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        switch action {
        case "gone": tearDown()
        case "hover":
            held = body["value"] as? Bool ?? false
            onAction?(held ? "hover:on" : "hover:off")
        default:
            debug("walk message \(action)")
            onAction?(action)
        }
    }
}
