import AppKit
import WebKit

/// The mascot's walk along the top of the screen. The window is only as big as the mascot and its
/// bubble, and moves along, so everything else on screen stays clickable. walk.html does the acting.
/// Like the card, the window only exists while someone's walking.
@MainActor
final class Walker: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    var onAction: ((String) -> Void)?

    private static let size = CGSize(width: 316, height: 150)
    private static let pointsPerSecond: CGFloat = 75
    private static let frame = 1.0 / 30
    private static let sip = 0.42...0.64     // Goccia stands still for this part of the walk, see walk.html

    private let resources: URL
    private var panel: CardPanel?
    private var webView: CardWebView?
    private var mover: Timer?
    private var payload: [String: Any] = [:]
    private var kind = Kind.stretch
    private var seconds = 22.0
    private var elapsed = 0.0
    private var lastFrame = Date()
    private var held = false
    private var generation = 0

    init(resources: URL) {
        self.resources = resources
    }

    var isVisible: Bool { panel != nil }

    /// How far along the path (0 to 1) at this fraction of the walk.
    static func progress(_ t: Double, _ kind: Kind) -> Double {
        guard kind == .water else { return t }
        let pause = sip.upperBound - sip.lowerBound
        if t < sip.lowerBound { return t / (1 - pause) }
        if t < sip.upperBound { return sip.lowerBound / (1 - pause) }
        return (t - pause) / (1 - pause)
    }

    /// Returns how long the walk takes, or nil when there's no screen to walk on.
    func walk(_ kind: Kind, doneToday: Int, snoozeMinutes: Double) -> Double? {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
                ?? NSScreen.main ?? NSScreen.screens.first else { return nil }
        tearDown()
        generation += 1
        self.kind = kind
        let vf = screen.visibleFrame
        seconds = min(40, max(16, Double(vf.width / Self.pointsPerSecond))) / (kind == .water ? 0.78 : 1)
        elapsed = 0
        held = false
        payload = ["kind": kind.rawValue, "seconds": seconds, "doneToday": doneToday, "snoozeMinutes": snoozeMinutes]
        path = (vf.minX - Self.size.width, vf.maxX, vf.maxY - Self.size.height)
        let (p, web) = CardPanel.hosting(self, size: Self.size)
        panel = p
        webView = web
        web.navigationDelegate = self
        p.setFrameOrigin(NSPoint(x: path.from, y: path.y))
        web.loadFileURL(resources.appendingPathComponent("walk.html"), allowingReadAccessTo: resources)
        return seconds
    }

    private var path: (from: CGFloat, to: CGFloat, y: CGFloat) = (0, 0, 0)

    /// Says goodbye for `reason` (done, snoozed, closed) and goes. Already off screen? Just goes.
    func leave(_ reason: String) {
        guard isVisible else { return }
        mover?.invalidate()
        mover = nil
        generation += 1
        let g = generation
        webView?.evaluateJavaScript("window.leave(\(json(reason)))")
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
        let data = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data("{}".utf8)
        webView?.evaluateJavaScript("window.walk(\(String(decoding: data, as: UTF8.self)))")
        lastFrame = Date()
        let t = Timer(timeInterval: Self.frame, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.move() }
        }
        RunLoop.main.add(t, forMode: .common)
        mover = t
    }

    private func move() {
        let now = Date()
        let dt = min(0.1, now.timeIntervalSince(lastFrame))   // a hiccup doesn't make anyone teleport
        lastFrame = now
        guard !held else { return }
        elapsed += dt
        let t = elapsed / seconds
        if t >= 1 {
            tearDown()
            onAction?("walked")
            return
        }
        // Whole points only: same stop-motion feel, and no subpixel redraws.
        let x = path.from + (path.to - path.from) * CGFloat(Self.progress(t, kind))
        if panel?.frame.minX != x.rounded() { panel?.setFrameOrigin(NSPoint(x: x.rounded(), y: path.y)) }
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
