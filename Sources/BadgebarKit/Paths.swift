import Foundation

/// Where Badgebar keeps its files.
///
/// Set `BADGEBAR_HOME` to keep everything in one folder instead (handy for testing).
/// The background service doesn't see your shell's environment, so only use it
/// with `badgebar agent` run by hand.
public enum Paths {
    /// launchd label of the background service.
    public static let serviceLabel = "io.github.badgebar"

    private static var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    private static var override: URL? {
        guard let value = ProcessInfo.processInfo.environment["BADGEBAR_HOME"], !value.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: (value as NSString).expandingTildeInPath, isDirectory: true)
    }

    public static var configDirectory: URL {
        override ?? home.appending(path: ".config/badgebar", directoryHint: .isDirectory)
    }

    public static var configFile: URL { configDirectory.appending(path: "config.json") }

    public static var cacheDirectory: URL {
        override ?? home.appending(path: "Library/Caches/badgebar", directoryHint: .isDirectory)
    }

    /// What the background process currently sees, read by `badgebar list` and `status`.
    public static var stateFile: URL { cacheDirectory.appending(path: "state.json") }

    /// Makes sure only one background process runs at a time.
    public static var lockFile: URL { cacheDirectory.appending(path: "agent.lock") }

    public static var logFile: URL {
        override?.appending(path: "badgebar.log") ?? home.appending(path: "Library/Logs/badgebar.log")
    }

    public static var launchAgentFile: URL {
        home.appending(path: "Library/LaunchAgents/\(serviceLabel).plist")
    }

    /// Shortens a path under the home folder to `~/…` for display.
    public static func display(_ url: URL) -> String {
        let path = url.path
        let homePath = home.path
        return path.hasPrefix(homePath + "/") ? "~" + path.dropFirst(homePath.count) : path
    }
}
