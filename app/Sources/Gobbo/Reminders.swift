import AppKit

/// Decides when cards show and follows each one until it's gone. There is no polling loop: one
/// coalesced timer sleeps until the next moment that matters, and nothing runs while the display sleeps.
@MainActor
final class Reminders {
    static let waitSeconds: Double = 60        // an untouched card bows out after this
    static let readingSeconds: Double = 180    // How to open, or the intro
    static let setGraceSeconds: Double = 20    // a started set finishes itself; this is only a backstop
    static let quietCheckSeconds: Double = 300 // how often to look again while a card is being held
    static let callCheckSeconds: Double = 60

    let store: Store
    let card: CardController
    let walker: Walker
    let calendar = CalendarWatch()
    var onChange: (() -> Void)?

    private struct Showing {
        let kind: Kind
        let seconds: Double     // how long Start runs
        let payload: [String: Any]   // for the card, which a visit turns into when you click the mascot
    }

    private var schedule = Schedule(now: Date())
    private var timer: Timer?
    private var displayAsleepSince: Date?
    private var dismissTask: Task<Void, Never>?
    private var current: Showing?
    private var started = false
    private var welcomeShowing = false
    private var hovering = false
    private var dismissDeadline: Date?
    private var dismissOutcome = "ignored"

    init(store: Store) {
        self.store = store
        card = CardController(resources: store.resources)
        walker = Walker(resources: store.resources)
        let handle: (String) -> Void = { [weak self] action in
            switch action {
            case "open": self?.openCard()
            case "walked": self?.finish("ignored")
            case "start": self?.startSet()
            case "done": self?.finish("done")
            case "snooze": self?.finish("snoozed")
            case "stop": self?.finish("stopped")
            case "howto": self?.extendForReading()
            case "hover:on": self?.hover(true)
            case "hover:off": self?.hover(false)
            case "welcome-close": self?.closeWelcome()
            case "crashed":
                if self?.welcomeShowing == true { self?.closeWelcome() } else { self?.finish("ignored") }
            case let a where a.hasPrefix("focus:"):
                if let self, let f = Focus(rawValue: String(a.dropFirst(6))) {
                    self.store.apply(focus: f)
                    debug("focus \(f.rawValue)")
                }
            case "welcome-try":   // the intro card turns into a stretch in place
                guard let self, self.welcomeShowing else { return }
                self.welcomeShowing = false
                self.dismissTask?.cancel()
                self.dismissDeadline = nil
                self.showNow(.stretch)
                if self.current == nil { self.card.hide(reason: "closed") }   // nothing enabled, just close up
            default: debug("unknown card action \(action)")
            }
        }
        card.onAction = handle
        walker.onAction = handle
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.displaySlept() }
        }
        center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.displayWoke() }
        }
        tick()
    }

    // MARK: Schedule

    func showNow(_ kind: Kind) {
        guard current == nil else { return }
        show(kind)
    }

    /// When the next card of this kind is due (holds aside), or nil when that reminder is off.
    func due(_ kind: Kind) -> Date? { schedule.due(kind, store.config().intervals) }

    /// Re-plans after anything changed: settings, a pause, a card finishing.
    func tick() {
        timer?.invalidate()
        timer = nil
        guard displayAsleepSince == nil, current == nil, !welcomeShowing else { return }   // re-planned on wake / finish
        let now = Date()
        if let p = store.state().pausedUntil, p > now { return wake(in: p.timeIntervalSince(now)) }
        let idle = Self.idleSeconds()
        if idle >= Schedule.breakSeconds { schedule.tookBreak(at: now) }
        switch schedule.step(now: now, idle: idle, store.config().intervals) {
        case .off: break
        case .wait(let seconds): wake(in: seconds)
        case .show(let kind):
            if let reason = blockedReason(at: now) {
                debug("holding \(kind.rawValue): \(reason)")
                return wake(in: reason == "on a call" ? Self.callCheckSeconds : Self.quietCheckSeconds)
            }
            show(kind)
        }
    }

    /// A one-shot timer with generous tolerance, so macOS can batch it with other wakeups.
    private func wake(in seconds: Double) {
        let t = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tick()
                self?.onChange?()
            }
        }
        t.tolerance = min(30, max(1, seconds * 0.1))
        RunLoop.main.add(t, forMode: .common)
        timer = t
        debug("next check in \(Int(seconds))s")
    }

    private func displaySlept() {
        displayAsleepSince = Date()
        if walker.isVisible, current != nil { finish("ignored") }   // nobody walks in the dark
        timer?.invalidate()
        timer = nil
    }

    private func displayWoke() {
        guard let since = displayAsleepSince else { return }
        displayAsleepSince = nil
        let now = Date()
        if now.timeIntervalSince(since) >= Schedule.breakSeconds { schedule.tookBreak(at: now) }
        tick()
        onChange?()
    }

    /// Seconds since the last keyboard, mouse, or trackpad input.
    private static func idleSeconds() -> Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }

    /// Why an automatic card can't show right now, or nil if it can.
    func blockedReason(at now: Date = Date()) -> String? {
        let c = store.config()
        if let p = store.state().pausedUntil, p > now { return "paused" }
        if c.quietHours.contains(now) { return "quiet hours" }
        if c.holdDuringCalls && Calls.inProgress() { return "on a call" }
        if c.holdDuringCalendarEvents && calendar.busyNow(at: now) { return "calendar event" }
        return nil
    }

    // MARK: Card lifecycle

    private func show(_ kind: Kind) {
        welcomeShowing = false
        let c = store.config()
        var payload: [String: Any] = [
            "kind": kind.rawValue, "doneToday": store.doneToday(kind),
            "expand": c.expandSteps, "snoozeMinutes": c.snoozeMinutes, "announce": c.announce,
        ]
        let mascot = c.mascot(kind)   // once, so a random look stays the same from visit to card
        var figure = "drink.svg"
        var seconds: Double = 0
        switch kind {
        case .stretch:
            let list = store.enabledExercises(c)
            guard !list.isEmpty else {
                schedule.shown(kind, at: Date())   // nothing to show, so try again in a full interval
                tick()
                return debug("no exercises enabled")
            }
            var s = store.state()
            let i = s.rotationIndex % list.count
            s.rotationIndex = (i + 1) % list.count
            store.save(s)
            let ex = list[i]
            figure = (ex.figure as NSString).lastPathComponent
            seconds = ex.durationSeconds
            payload.merge([
                "name": ex.name, "instruction": ex.instruction, "spec": ex.spec, "durationSeconds": seconds,
                "index": i + 1, "total": list.count, "steps": ex.steps ?? [], "tip": ex.tip ?? "",
            ]) { $1 }
        case .water:
            payload.merge(["name": "Drink water", "instruction": "Have a glass, or a few good sips.", "spec": "1 glass"]) { $1 }
        }
        schedule.shown(kind, at: Date())
        timer?.invalidate()
        timer = nil
        for (key, pose) in [("figureSVG", figure), ("waveSVG", "wave.svg"), ("peekSVG", "peek.svg")] {
            if let svg = figureSVG(mascot, pose) { payload[key] = svg }
        }
        current = Showing(kind: kind, seconds: seconds, payload: payload)
        started = false
        hovering = false
        // The intro turns into a card in place, and nobody walks with Reduce motion on.
        if c.style == "walk", !card.isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
           let walk = walker.walk(kind, mascot) {
            debug("walk \(kind.rawValue), \(Int(walk))s")
            armDismiss(after: walk + Self.setGraceSeconds)   // a walk ends itself; this is only a backstop
            return
        }
        debug("show \(kind.rawValue) \(figure)")
        openCard()
    }

    private func openCard() {
        guard let current else { return }
        walker.leave()
        hovering = false
        let c = store.config()
        card.show(payload: current.payload, position: c.position, inset: CGFloat(c.inset))
        armDismiss(after: c.expandSteps && current.kind == .stretch ? Self.readingSeconds : Self.waitSeconds)
    }

    private func figureSVG(_ mascot: String, _ pose: String) -> String? {
        try? String(contentsOf: store.resources.appendingPathComponent("figures/\(mascot)/\(pose)"), encoding: .utf8)
    }

    // MARK: Intro

    /// The one-time "hey, I'm ..." card. Shown on first launch and from the menu.
    func showWelcome() {
        guard current == nil else { return }
        var s = store.state()
        s.onboarded = true
        store.save(s)
        let c = store.config()
        var payload: [String: Any] = ["focus": c.focus, "pack": c.pack, "stretchMinutes": c.stretchMinutes, "waterMinutes": c.waterMinutes]
        if let svg = figureSVG(c.mascot(.stretch), "wave.svg") { payload["figureSVG"] = svg }
        debug("show intro")
        welcomeShowing = true
        hovering = false
        timer?.invalidate()
        timer = nil
        card.show(payload: payload, position: c.position, inset: CGFloat(c.inset), function: "showWelcome")
        armDismiss(after: Self.readingSeconds, outcome: "intro")
    }

    private func closeWelcome() {
        guard welcomeShowing else { return }
        welcomeShowing = false
        dismissTask?.cancel()
        dismissTask = nil
        dismissDeadline = nil
        card.hide(reason: "closed")
        tick()
    }

    // MARK: Auto dismiss

    /// Untouched cards bow out on their own. The pointer resting on the card holds them, like a
    /// notification banner, and the clock picks back up (with a few seconds' grace) when it leaves.
    private func armDismiss(after seconds: Double, outcome: String = "ignored") {
        dismissDeadline = Date().addingTimeInterval(seconds)
        dismissOutcome = outcome
        debug("auto dismiss in \(Int(seconds))s")
        scheduleDismiss()
    }

    private func scheduleDismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        guard let deadline = dismissDeadline else { return }
        if hovering && dismissOutcome != "done" { return debug("auto dismiss held, pointer on the card") }
        let seconds = max(0, deadline.timeIntervalSinceNow)
        dismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            debug("auto dismiss fired")
            self.dismissDeadline = nil
            if self.dismissOutcome == "intro" { self.closeWelcome() } else { self.finish(self.dismissOutcome) }
        }
    }

    private func hover(_ on: Bool) {
        guard hovering != on else { return }
        hovering = on
        if !on, let d = dismissDeadline, d.timeIntervalSinceNow < 6 {
            dismissDeadline = Date().addingTimeInterval(6)
        }
        scheduleDismiss()
    }

    /// Start pressed: the page runs the timer and reports done itself. This only catches a page
    /// that never does.
    private func startSet() {
        guard let current, !started else { return }
        started = true
        debug("set started, \(Int(current.seconds))s")
        armDismiss(after: current.seconds + Self.setGraceSeconds, outcome: "done")
    }

    /// Opening "How to" means someone is reading, so give them a fresh window before auto dismiss.
    private func extendForReading() {
        guard current != nil, !started else { return }
        debug("how to opened")
        armDismiss(after: Self.readingSeconds)
    }

    private func finish(_ outcome: String) {
        guard let kind = current?.kind else { return }
        current = nil
        started = false
        hovering = false
        dismissTask?.cancel()
        dismissTask = nil
        dismissDeadline = nil
        debug("\(kind.rawValue) \(outcome)")
        if outcome == "done" { store.countDone(kind) }
        if outcome == "snoozed" {
            schedule.snooze(kind, until: Date().addingTimeInterval(store.config().snoozeMinutes * 60))
        }
        walker.leave()
        card.hide(reason: outcome)
        tick()
        onChange?()
    }

    // MARK: Pause

    func pause(until date: Date?) {
        var s = store.state()
        s.pausedUntil = date
        store.save(s)
        tick()
        onChange?()
    }
}
