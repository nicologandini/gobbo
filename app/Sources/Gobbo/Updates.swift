import Foundation

/// A copy built from a clone compares its commit (stamped by scripts/build-app.sh) with main on GitHub.
/// A downloaded one compares its version with the latest release, and can install it: see stage and relaunch.
/// Only runs when you ask: this is the one thing Gobbo uses the network for.
enum Updates {
    /// `release` carries the new version and its .dmg, if the release has one.
    enum Result: Equatable { case current, available(Int), release(String, URL?), unknownBuild, failed }

    static let page = URL(string: "https://github.com/nicologandini/gobbo")!
    static let releasePage = page.appendingPathComponent("releases/latest")

    static func check(commit: String?) async -> Result {
        guard let commit, !commit.isEmpty else { return .unknownBuild }
        return await get("compare/\(commit)...main") { result(status: $0, $1) }
    }

    static func checkRelease(version: String) async -> Result {
        await get("releases/latest") { release(status: $0, $1, version: version) }
    }

    private static func get(_ path: String, _ read: (Int, Data) -> Result) async -> Result {
        let url = URL(string: "https://api.github.com/repos/nicologandini/gobbo/")!.appendingPathComponent(path)
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            return read((response as? HTTPURLResponse)?.statusCode ?? 0, data)
        } catch {
            debug("update check failed: \(error)")
            return .failed
        }
    }

    static func result(status: Int, _ data: Data) -> Result {
        struct Comparison: Decodable { let ahead_by: Int }   // commits main has and this build doesn't
        if status == 404 { return .unknownBuild }            // built from a commit that was never pushed
        guard status == 200, let c = try? JSONDecoder().decode(Comparison.self, from: data) else { return .failed }
        return c.ahead_by > 0 ? .available(c.ahead_by) : .current
    }

    static func release(status: Int, _ data: Data, version: String) -> Result {
        struct Asset: Decodable { let name: String; let browser_download_url: URL }
        struct Release: Decodable { let tag_name: String; let assets: [Asset]? }
        if status == 404 { return .current }   // nothing released yet
        guard status == 200, let r = try? JSONDecoder().decode(Release.self, from: data) else { return .failed }
        let latest = r.tag_name.hasPrefix("v") ? String(r.tag_name.dropFirst()) : r.tag_name
        let dmg = r.assets?.first { $0.name.hasSuffix(".dmg") }?.browser_download_url
        return latest.compare(version, options: .numeric) == .orderedDescending ? .release(latest, dmg) : .current
    }

    struct InstallError: Error { let reason: String }

    /// Downloads the .dmg and copies its Gobbo.app next to `app`, so the swap in relaunch is a rename on one disk.
    /// Fails without touching `app` if the folder isn't writable (a standard account, or a copy run from the .dmg).
    static func stage(dmg: URL, version: String, next app: URL) async throws -> URL {
        let fm = FileManager.default
        let (download, response) = try await URLSession.shared.download(from: dmg)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw InstallError(reason: "download failed") }
        let work = fm.temporaryDirectory.appendingPathComponent("gobbo-update-\(UUID().uuidString)")
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }
        let image = work.appendingPathComponent("Gobbo.dmg"), mount = work.appendingPathComponent("mount")
        try fm.moveItem(at: download, to: image)
        try run("/usr/bin/hdiutil", "attach", "-nobrowse", "-noautoopen", "-quiet", "-mountpoint", mount.path, image.path)
        defer { try? run("/usr/bin/hdiutil", "detach", "-quiet", "-force", mount.path) }
        let staged = app.deletingLastPathComponent().appendingPathComponent(".Gobbo-update.app")
        try? fm.removeItem(at: staged)
        try run("/usr/bin/ditto", mount.appendingPathComponent("Gobbo.app").path, staged.path)
        guard Bundle(url: staged)?.infoDictionary?["CFBundleShortVersionString"] as? String == version else {
            try? fm.removeItem(at: staged)
            throw InstallError(reason: "the download isn't Gobbo \(version)")
        }
        return staged
    }

    /// Once this process quits, swaps `staged` into `app` and opens it. Puts the old copy back if the swap fails.
    static func relaunch(replacing app: URL, with staged: URL) throws {
        let swap = """
            while kill -0 "$0" 2>/dev/null; do sleep 0.2; done
            rm -rf "$2.old"   # a leftover would swallow the app on the next mv
            if mv "$2" "$2.old"; then
              if mv "$1" "$2"; then rm -rf "$2.old"; else mv "$2.old" "$2"; fi
            fi
            open "$2"
            """
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", swap, String(ProcessInfo.processInfo.processIdentifier), staged.path, app.path]
        try p.run()
    }

    private static func run(_ tool: String, _ args: String...) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        try p.run()
        p.waitUntilExit()
        if p.terminationStatus != 0 { throw InstallError(reason: "\((tool as NSString).lastPathComponent) failed") }
    }
}
