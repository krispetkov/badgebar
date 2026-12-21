import Foundation

/// What the background process currently sees. It writes this file whenever something
/// changes, so `badgebar list` and `status` can show it.
public struct AgentState: Codable, Equatable, Sendable {
    public var pid: Int32
    public var version: String
    /// Badge text by bundle ID, for monitored apps that have a badge.
    public var badges: [String: String]

    public init(pid: Int32, version: String, badges: [String: String]) {
        self.pid = pid
        self.version = version
        self.badges = badges
    }

    /// The state of the running background process, or nil if it isn't running.
    public static func current() -> AgentState? {
        guard let data = try? Data(contentsOf: Paths.stateFile),
              let state = try? JSONDecoder().decode(AgentState.self, from: data),
              kill(state.pid, 0) == 0 else {
            return nil
        }
        return state
    }

    func save() throws {
        try FileManager.default.createDirectory(at: Paths.cacheDirectory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: Paths.stateFile, options: .atomic)
    }
}
