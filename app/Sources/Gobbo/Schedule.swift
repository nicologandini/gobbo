import Foundation

enum Kind: String, CaseIterable {
    case stretch, water

    /// Who does the reminding, and their folder under figures/.
    var mascot: String { self == .stretch ? "gobbo" : "goccia" }
}

/// When the next card is due. Pure logic with no timers, so tests/main.swift can run it.
/// The app sleeps for exactly as long as `step` says instead of polling.
struct Schedule {
    static let breakSeconds: Double = 300     // this long away from the keyboard counts as a break
    static let idleSkipSeconds: Double = 90   // a due card waits while you're not at the keyboard
    static let gapSeconds: Double = 300       // breathing room between any two automatic cards
    static let awayCheckSeconds: Double = 60

    enum Step: Equatable { case show(Kind), wait(Double), off }

    private(set) var since: [Kind: Date]
    private(set) var snoozed: [Kind: Date] = [:]
    private(set) var lastShown: Date?

    init(now: Date) {
        since = Dictionary(uniqueKeysWithValues: Kind.allCases.map { ($0, now) })
    }

    mutating func shown(_ kind: Kind, at now: Date) {
        since[kind] = now
        snoozed[kind] = nil
        lastShown = now
    }

    mutating func snooze(_ kind: Kind, until date: Date) { snoozed[kind] = date }

    /// Time away is a stretch, but it isn't a glass of water: only the stretch clock starts over.
    mutating func tookBreak(at now: Date) {
        since[.stretch] = now
        snoozed[.stretch] = nil
    }

    /// `intervals` holds seconds between cards for each reminder that's switched on.
    func due(_ kind: Kind, _ intervals: [Kind: Double]) -> Date? {
        guard let every = intervals[kind], let start = since[kind] else { return nil }
        let own = snoozed[kind] ?? start.addingTimeInterval(every)
        return lastShown.map { max(own, $0.addingTimeInterval(Self.gapSeconds)) } ?? own
    }

    /// Show a card, or how long to sleep before asking again. Never sleeps past the moment `idle`
    /// could first reach a break, which is what lets one long timer replace frequent polling.
    func step(now: Date, idle: Double, _ intervals: [Kind: Double]) -> Step {
        // Longest overdue first, by each reminder's own clock, so neither can starve the other.
        let own = Kind.allCases.compactMap { k in
            intervals[k].flatMap { every in since[k].map { (k, snoozed[k] ?? $0.addingTimeInterval(every)) } }
        }
        guard let next = own.min(by: { $0.1 < $1.1 })?.0, let due = due(next, intervals) else { return .off }
        if idle >= Self.breakSeconds { return .wait(Self.awayCheckSeconds) }
        if due > now { return .wait(max(1, min(due.timeIntervalSince(now), max(15, Self.breakSeconds - idle)))) }
        if idle >= Self.idleSkipSeconds { return .wait(Self.awayCheckSeconds / 2) }
        return .show(next)
    }
}
