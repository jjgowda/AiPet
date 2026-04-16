import AppKit

class AppSearcher {

    // MARK: - Find applications

    /// Searches for installed applications matching a query.
    static func searchApps(query: String) -> [(name: String, path: String)] {
        let searchDirs = [
            "/Applications",
            "/System/Applications",
            "/System/Applications/Utilities",
            NSHomeDirectory() + "/Applications",
        ]

        var results: [(name: String, path: String)] = []
        let lowered = query.lowercased()
        let fm = FileManager.default

        for dir in searchDirs {
            guard let contents = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in contents where item.hasSuffix(".app") {
                let appName = item.replacingOccurrences(of: ".app", with: "")
                if appName.lowercased().contains(lowered) {
                    results.append((name: appName, path: "\(dir)/\(item)"))
                }
            }
        }

        // Sort: exact prefix match first, then alphabetical
        results.sort { a, b in
            let aPrefix = a.name.lowercased().hasPrefix(lowered)
            let bPrefix = b.name.lowercased().hasPrefix(lowered)
            if aPrefix && !bPrefix { return true }
            if !aPrefix && bPrefix { return false }
            return a.name < b.name
        }

        return results
    }

    /// Launches an app by name (best match).
    static func launchApp(named query: String) -> String {
        let matches = searchApps(query: query)

        if let best = matches.first {
            let url = URL(fileURLWithPath: best.path)
            let config = NSWorkspace.OpenConfiguration()
            NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
                if let error = error {
                    print("Failed to launch \(best.name): \(error)")
                }
            }
            return "Opening \(best.name)! 🚀"
        } else {
            return "Couldn't find an app matching \"\(query)\" 😿"
        }
    }

    /// Lists all running applications.
    static func listRunningApps() -> String {
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { $0.localizedName }
            .sorted()

        if apps.isEmpty {
            return "No apps seem to be running right now."
        }
        return "Running apps:\n" + apps.map { "• \($0)" }.joined(separator: "\n")
    }

    /// Switches to (activates) a running app.
    static func switchToApp(named query: String) -> String {
        let lowered = query.lowercased()
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }

        if let match = apps.first(where: { ($0.localizedName ?? "").lowercased().contains(lowered) }) {
            match.activate()
            return "Switched to \(match.localizedName ?? query)! ✨"
        } else {
            // Try launching it instead
            return launchApp(named: query)
        }
    }
}
