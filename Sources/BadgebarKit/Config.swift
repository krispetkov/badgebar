import Foundation

/// An app whose Dock badge is shown in the menu bar.
public struct MonitoredApp: Codable, Equatable, Sendable {
    public var bundleID: String
    public var name: String
    /// Keep the icon in the menu bar even when the app has no badge.
    public var alwaysShow: Bool

    public init(bundleID: String, name: String, alwaysShow: Bool = false) {
        self.bundleID = bundleID
        self.name = name
        self.alwaysShow = alwaysShow
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        bundleID = try container.decode(String.self, forKey: .bundleID)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? bundleID
        alwaysShow = try container.decodeIfPresent(Bool.self, forKey: .alwaysShow) ?? false
    }
}

/// The settings file, `~/.config/badgebar/config.json`. The CLI writes it and the
/// background process reloads it whenever it changes.
public struct Config: Codable, Equatable, Sendable {
    public var apps: [MonitoredApp]

    public init(apps: [MonitoredApp] = []) {
        self.apps = apps
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        apps = try container.decodeIfPresent([MonitoredApp].self, forKey: .apps) ?? []
    }

    /// Loads the config. A missing file is an empty config.
    public static func load(from url: URL = Paths.configFile) throws -> Config {
        guard FileManager.default.fileExists(atPath: url.path) else { return Config() }
        let data = try Data(contentsOf: url)
        do {
            return try JSONDecoder().decode(Config.self, from: data)
        } catch {
            throw BadgebarError("Couldn't read \(Paths.display(url)): \(error.localizedDescription)")
        }
    }

    public func save(to url: URL = Paths.configFile) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(self).write(to: url, options: .atomic)
    }

    /// Finds a monitored app by bundle ID or name (case-insensitive), falling back
    /// to a unique name prefix, so `remove slack` works.
    public func index(matching query: String) -> Int? {
        let needle = AppResolver.normalize(query)
        if let exact = apps.firstIndex(where: {
            $0.bundleID.lowercased() == needle || AppResolver.normalize($0.name) == needle
        }) {
            return exact
        }
        let prefixed = apps.indices.filter { AppResolver.normalize(apps[$0].name).hasPrefix(needle) }
        return prefixed.count == 1 ? prefixed[0] : nil
    }
}

/// An error whose message is shown to the user as is.
public struct BadgebarError: Error, CustomStringConvertible {
    public let description: String

    public init(_ description: String) {
        self.description = description
    }
}
