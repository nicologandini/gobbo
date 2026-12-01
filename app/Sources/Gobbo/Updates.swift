import Foundation

/// Compares the commit this copy was built from (stamped by scripts/build-app.sh) with main on GitHub.
/// Only runs when you ask: this is the one thing Gobbo uses the network for.
enum Updates {
    enum Result: Equatable { case current, available(Int), unknownBuild, failed }

    static let page = URL(string: "https://github.com/nicologandini/gobbo")!

    static func check(commit: String?) async -> Result {
        guard let commit, !commit.isEmpty else { return .unknownBuild }
        let url = URL(string: "https://api.github.com/repos/nicologandini/gobbo/compare/")!.appendingPathComponent("\(commit)...main")
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            return result(status: (response as? HTTPURLResponse)?.statusCode ?? 0, data)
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
}
