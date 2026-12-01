import Foundation

/// A copy built from a clone compares its commit (stamped by scripts/build-app.sh) with main on GitHub.
/// A downloaded one compares its version with the latest release.
/// Only runs when you ask: this is the one thing Gobbo uses the network for.
enum Updates {
    enum Result: Equatable { case current, available(Int), release(String), unknownBuild, failed }

    static let page = URL(string: "https://github.com/nicologandini/gobbo")!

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
        struct Release: Decodable { let tag_name: String }
        if status == 404 { return .current }   // nothing released yet
        guard status == 200, let r = try? JSONDecoder().decode(Release.self, from: data) else { return .failed }
        let latest = r.tag_name.hasPrefix("v") ? String(r.tag_name.dropFirst()) : r.tag_name
        return latest.compare(version, options: .numeric) == .orderedDescending ? .release(latest) : .current
    }
}
