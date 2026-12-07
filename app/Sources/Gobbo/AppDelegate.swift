import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var store: Store!
    private var reminders: Reminders!
    private var home: HomeWindow!
    private var statusItem: NSStatusItem!

    func applicationWillFinishLaunching(_ notification: Notification) {
        let env = ProcessInfo.processInfo.environment
        let dir = env["GOBBO_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Gobbo")
        store = Store(dir: dir, resources: Self.resourcesURL())
        reminders = Reminders(store: store)
        reminders.onChange = { [weak self] in self?.refresh() }
        home = HomeWindow(resources: store.resources)
        home.onAction = { [weak self] action in
            guard let self else { return }
            switch action {
            case "stretch": self.reminders.showNow(.stretch)
            case "water": self.reminders.showNow(.water)
            case "intro": self.reminders.showWelcome()
            case "settings": self.settingsMenu().submenu?.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
            default: break
            }
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        refresh()

        // Scripts pass `--show stretch|water|intro|home` (see scripts/dev.sh).
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--show"), i + 1 < args.count {
            if args[i + 1] == "intro" { reminders.showWelcome() }
            if args[i + 1] == "home" { openHome() }
            if let kind = Kind(rawValue: args[i + 1]) { reminders.showNow(kind) }
        } else if store.state().onboarded != true {
            // Always on means it comes back after a restart. Only from an installed copy, and it's a switch in Settings.
            if Bundle.main.bundlePath.contains("/Applications/") { LoginItem.set(true) }
            // No intro card: Gobbo starts quietly in the menu bar ("Say hi" shows it).
            var s = store.state()
            s.onboarded = true
            store.save(s)
        }
    }

    /// Opening Gobbo.app again (Finder, Spotlight) brings up the Gobbo window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openHome()
        return false
    }

    /// Bundle Resources when running as an .app, else app/Resources next to the sources (swift run).
    private static func resourcesURL() -> URL {
        if let r = Bundle.main.resourceURL,
           FileManager.default.fileExists(atPath: r.appendingPathComponent("card.html").path) { return r }
        #if DEBUG
        return URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources")
        #else
        return Bundle.main.bundleURL   // a release build ships no source paths, so it only runs as an .app
        #endif
    }

    // MARK: Menu bar

    private var pausedUntil: Date? {
        store.state().pausedUntil.flatMap { $0 > Date() ? $0 : nil }
    }

    private func refresh() {
        guard let button = statusItem?.button else { return }
        button.image = pausedUntil == nil ? Self.icon
            : NSImage(systemSymbolName: "pause.circle", accessibilityDescription: "Gobbo, paused")
        button.toolTip = "Gobbo"
        if home?.isOpen == true { home.update(homeState()) }
    }

    /// A bent spine, cut out of a solid badge so it stands out among thin menu bar icons.
    private static let icon: NSImage = {
        let image = NSImage(size: NSSize(width: 24, height: 19), flipped: true) { rect in
            let badge = NSBezierPath(roundedRect: rect, xRadius: 5.5, yRadius: 5.5)
            badge.windingRule = .evenOdd
            let bones: [(x: CGFloat, y: CGFloat)] = [(11.6, 2.2), (8.8, 5.2), (7.2, 8.2), (7.6, 11.2), (9.4, 14.2)]
            for b in bones { badge.appendRoundedRect(NSRect(x: b.x, y: b.y, width: 7, height: 2.2), xRadius: 1.1, yRadius: 1.1) }
            NSColor.black.set()
            badge.fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Gobbo"
        return image
    }()

    private static let time: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f
    }()

    /// What Gobbo is up to, one line each, and the kind of dot the window shows next to it.
    private func status() -> (lines: [String], kind: String) {
        let c = store.config()
        if let until = pausedUntil {
            let day = Calendar.current.isDateInToday(until) ? "" : " tomorrow"
            return (["Paused until \(Self.time.string(from: until))\(day)"], "paused")
        }
        if c.quietHours.contains(Date()) { return (["Quiet hours"], "paused") }
        if reminders.blockedReason() != nil {   // paused and quiet hours are handled above, so it's a call
            return (["Holding cards: you're on a call"], "hold")
        }
        let lines = [(Kind.stretch, "stretch"), (.water, "water")].compactMap { kind, name in
            reminders.due(kind).map { "Next \(name) around \(Self.time.string(from: max($0, Date())))" }
        }
        return lines.isEmpty ? (["Reminders are off"], "paused") : (lines, "on")
    }

    private func doneToday() -> String {
        let s = store.doneToday(.stretch), w = store.doneToday(.water)
        return "\(s) \(s == 1 ? "stretch" : "stretches"), \(w) \(w == 1 ? "glass" : "glasses") today"
    }

    // MARK: Gobbo window

    @objc private func openHome() { home.show(homeState()) }

    private func homeState() -> [String: Any] {
        let s = status()
        var c = store.config()
        if c.look == "random" { c.look = "biker" }   // the window shouldn't change clothes on every update
        return [
            "status": s.lines.joined(separator: " · "), "statusKind": s.kind,
            "done": doneToday(),
            "mascots": Kind.allCases.map { c.mascot($0) },
            "names": c.pack == "don" ? ["Don", "Don"] : ["Nonno", "Cactus"],
        ]
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refresh()
        menu.removeAllItems()
        menu.addItem(item("Open Gobbo", #selector(openHome)))
        menu.addItem(.separator())
        status().lines.forEach { menu.addItem(info($0)) }
        menu.addItem(info(doneToday()))
        menu.addItem(.separator())
        if pausedUntil != nil { menu.addItem(item("Resume", #selector(resume))) }
        menu.addItem(item("Pause for 1 hour", #selector(pauseHour)))
        menu.addItem(item("Pause until tomorrow", #selector(pauseTomorrow)))
        menu.addItem(.separator())
        menu.addItem(item("Stretch now", #selector(stretchNow)))
        menu.addItem(item("Drink now", #selector(drinkNow)))
        menu.addItem(item("Say hi to \(store.config().pack == "don" ? "Don" : "Nonno")", #selector(showWelcome)))
        menu.addItem(.separator())
        menu.addItem(settingsMenu())
        menu.addItem(.separator())
        menu.addItem(item("Quit", #selector(quit), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    // MARK: Settings submenu. Every change writes config.json and applies right away.

    private func settingsMenu() -> NSMenuItem {
        let c = store.config()
        var focusItems = Focus.allCases.map { f in
            option(f.title, checked: c.focus == f.rawValue) { self.store.apply(focus: f); self.refresh() }
        }
        if Focus(rawValue: c.focus) == nil { focusItems.append(info("Custom (picked by hand)")); focusItems.last?.state = .on }
        let minutes = { (v: Double) in "\(Int(v)) min" }
        return submenu("Settings", [
            option("Remind me to stretch", checked: c.remindStretch) { self.update { $0.remindStretch.toggle() } },
            submenu("Stretch every", choices([10, 20, 30, 45, 60], current: c.stretchMinutes, label: minutes) { v in
                self.update { $0.stretchMinutes = v }
            }),
            submenu("Focus", focusItems),
            submenu("Exercises", exerciseItems(c)),
            option("Always show steps", checked: c.expandSteps) { self.update { $0.expandSteps.toggle() } },
            .separator(),
            option("Remind me to drink water", checked: c.remindWater) { self.update { $0.remindWater.toggle() } },
            submenu("Drink every", choices([30, 45, 60, 90, 120], current: c.waterMinutes, label: minutes) { v in
                self.update { $0.waterMinutes = v }
            }),
            .separator(),
            submenu("Snooze for", choices([5, 10, 15, 30], current: c.snoozeMinutes, label: minutes) { v in
                self.update { $0.snoozeMinutes = v }
            }),
            submenu("Appearance", [
                option("Nonno and Cactus", checked: c.pack != "don") { self.update { $0.pack = "nonno" } },
                option("Don", checked: c.pack == "don") { self.update { $0.pack = "don" } },
                .separator(),
                info("Don's look"),
            ] + (Config.looks + [("random", "Random each time")]).map { id, title in
                option(title, checked: c.pack == "don" && c.look == id) { self.update { $0.pack = "don"; $0.look = id } }
            }),
            submenu("Style", [("walk", "Walk across the screen"), ("card", "Notification card")].map { id, title in
                option(title, checked: c.style == id) { self.update { $0.style = id } }
            }),
            submenu("Corner", [("top-right", "Top right"), ("top-left", "Top left"),
                               ("bottom-right", "Bottom right"), ("bottom-left", "Bottom left")].map { id, title in
                option(title, checked: c.position == id) { self.update { $0.position = id } }
            }),
            option("Open cards with \"It's time to stretch!\"", checked: c.announce) { self.update { $0.announce.toggle() } },
            .separator(),
            option("Hold during calls (mic or camera on)", checked: c.holdDuringCalls) {
                self.update { $0.holdDuringCalls.toggle() }
            },
            option("Quiet hours, \(c.quietHours.start) to \(c.quietHours.end)", checked: c.quietHours.enabled) {
                self.update { $0.quietHours.enabled.toggle() }
            },
            option("Open at login", checked: LoginItem.isOn) { LoginItem.set(!LoginItem.isOn) },
            .separator(),
            item("Edit config file…", #selector(openConfig)),
            item("Check for updates…", #selector(checkForUpdates)),
        ])
    }

    /// One checkable row per exercise. Keeps exercises.json order and never lets you turn off the last one.
    private func exerciseItems(_ c: Config) -> [NSMenuItem] {
        let all = store.exercises.map(\.id)
        let on = Set(c.enabledExercises ?? all)
        return store.exercises.map { ex in
            let isOn = on.contains(ex.id)
            let i = option(ex.name, checked: isOn) {
                var next = on
                if isOn { next.remove(ex.id) } else { next.insert(ex.id) }
                guard !next.isEmpty else { return }
                self.update { $0.enabledExercises = all.filter(next.contains); $0.focus = "custom" }
            }
            if isOn && on.count == 1 { i.isEnabled = false }
            return i
        }
    }

    /// Preset values plus the current one if it was set by hand in config.json.
    private func choices(_ presets: [Double], current: Double, label: (Double) -> String,
                         set: @escaping (Double) -> Void) -> [NSMenuItem] {
        var values = presets
        if !values.contains(current) { values.append(current); values.sort() }
        return values.map { v in option(label(v), checked: v == current) { set(v) } }
    }

    private func update(_ change: (inout Config) -> Void) {
        var c = store.config()
        change(&c)
        store.save(c)
        reminders.tick()
        refresh()
    }

    private func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let m = NSMenu()
        items.forEach(m.addItem)
        i.submenu = m
        return i
    }

    private func option(_ title: String, checked: Bool, _ run: @escaping () -> Void) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: #selector(runOption(_:)), keyEquivalent: "")
        i.target = self
        i.state = checked ? .on : .off
        i.representedObject = MenuAction(run)
        return i
    }

    @objc private func runOption(_ sender: NSMenuItem) { (sender.representedObject as? MenuAction)?.run() }

    private func info(_ title: String) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.isEnabled = false
        return i
    }

    @objc private func pauseHour() { reminders.pause(until: Date().addingTimeInterval(3600)) }
    @objc private func pauseTomorrow() {
        let cal = Calendar.current
        reminders.pause(until: cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())))
    }
    @objc private func resume() { reminders.pause(until: nil) }
    @objc private func stretchNow() { reminders.showNow(.stretch) }
    @objc private func drinkNow() { reminders.showNow(.water) }
    @objc private func showWelcome() { reminders.showWelcome() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func checkForUpdates() {
        let info = Bundle.main.infoDictionary ?? [:]
        Task {
            let source = info["GobboSource"] as? String   // only copies built from a clone have one
            let result = source != nil ? await Updates.check(commit: info["GobboCommit"] as? String)
                : await Updates.checkRelease(version: info["CFBundleShortVersionString"] as? String ?? "")
            let alert = NSAlert()
            var script: URL?
            switch result {
            case .current:
                alert.messageText = "Gobbo is up to date"
            case .available(let n):
                // The clone this was built from may have been moved or thrown away since.
                script = source.map { URL(fileURLWithPath: $0).appendingPathComponent("scripts/update.sh") }
                    .flatMap { FileManager.default.isExecutableFile(atPath: $0.path) ? $0 : nil }
                alert.messageText = "An update is available"
                alert.informativeText = "\(n) \(n == 1 ? "change" : "changes") since this copy was built. "
                    + (script != nil ? "Terminal will open to download, rebuild and restart Gobbo."
                        : "The folder it was built from is gone, so download it again from GitHub and run scripts/install.sh.")
                alert.addButton(withTitle: script != nil ? "Update" : "Open GitHub")
                alert.addButton(withTitle: "Later")
            case .release(let version, let dmg):
                alert.messageText = "Gobbo \(version) is available"
                alert.informativeText = dmg != nil ? "Gobbo will download it and restart. Your settings stay."
                    : "Download it, quit Gobbo, and drag the new one onto Applications. Your settings stay."
                alert.addButton(withTitle: dmg != nil ? "Update" : "Download")
                alert.addButton(withTitle: "Later")
            case .unknownBuild:
                alert.messageText = "Can't compare this copy"
                alert.informativeText = "It wasn't built from a commit that's on GitHub."
                alert.addButton(withTitle: "Open GitHub")
                alert.addButton(withTitle: "Cancel")
            case .failed:
                alert.messageText = "Couldn't check for updates"
                alert.informativeText = "GitHub didn't answer. Try again in a bit."
            }
            if #available(macOS 14, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
            guard alert.runModal() == .alertFirstButtonReturn, result != .current, result != .failed else { return }
            if let script {
                _ = try? await NSWorkspace.shared.open([script], withApplicationAt: URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"),
                                        configuration: NSWorkspace.OpenConfiguration())
            } else if case .release(let version, let dmg) = result {
                if let dmg { await install(dmg, version: version) } else { NSWorkspace.shared.open(Updates.releasePage) }
            } else {
                NSWorkspace.shared.open(Updates.page)
            }
        }
    }

    /// Downloads the release and restarts into it. If it can't, says why and opens the release page instead.
    private func install(_ dmg: URL, version: String) async {
        let app = Bundle.main.bundleURL
        do {
            let staged = try await Task.detached { try await Updates.stage(dmg: dmg, version: version, next: app) }.value
            try Updates.relaunch(replacing: app, with: staged)
            NSApp.terminate(nil)
        } catch {
            debug("update failed: \(error)")
            let alert = NSAlert()
            alert.messageText = "Couldn't update Gobbo"
            alert.informativeText = "Download it from GitHub, quit Gobbo, and drag the new one onto Applications. Your settings stay."
            alert.addButton(withTitle: "Download")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(Updates.releasePage) }
        }
    }

    @objc private func openConfig() {
        store.ensureConfig()
        if !NSWorkspace.shared.open(store.configURL) {
            NSWorkspace.shared.open([store.configURL],
                                    withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"),
                                    configuration: NSWorkspace.OpenConfiguration())
        }
    }
}

/// Boxes a closure so a menu item can carry it in representedObject.
private final class MenuAction: NSObject {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
}
