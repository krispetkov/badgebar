import ArgumentParser
import BadgebarKit
import AppKit

@main
struct Badgebar: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "badgebar",
        abstract: "Shows unread badges from your Dock apps in the macOS menu bar.",
        discussion: """
            Quick start:
              badgebar start        start the background service
              badgebar add slack    show Slack's badge in the menu bar
            """,
        version: badgebarVersion,
        subcommands: [
            Add.self, Remove.self, Edit.self, List.self,
            Start.self, Stop.self, Restart.self, Status.self, Autostart.self,
            Uninstall.self, AgentCommand.self,
        ]
    )
}

// MARK: - Apps

struct Add: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Show an app's badge in the menu bar.",
        discussion: """
            APP can be a name (slack), a path (/Applications/Slack.app, or drag the app \
            from Finder into the terminal) or a bundle ID (com.tinyspeck.slackmacgap).
            Without APP, pick from the apps in your Dock.
            """
    )

    @Argument(help: "The app to add.")
    var app: String?

    @Flag(help: "Keep the icon in the menu bar even when there's no badge.")
    var alwaysShow = false

    func run() throws {
        var config = try Config.load()
        let info = try app.map(resolve) ?? pickFromDock(config: config)

        if let existing = config.apps.first(where: { $0.bundleID == info.bundleID }) {
            throw BadgebarError("\(existing.name) is already added. Change it with `badgebar edit`.")
        }
        config.apps.append(MonitoredApp(bundleID: info.bundleID, name: info.name, alwaysShow: alwaysShow))
        try config.save()

        print("Added \(info.name) (\(info.bundleID)).")
        if NSRunningApplication.runningApplications(withBundleIdentifier: info.bundleID).isEmpty {
            print("\(info.name) isn't running now. Its badge shows while it's running.")
        }
        printHintIfNotRunning()
    }

    private func resolve(_ query: String) throws -> AppInfo {
        switch AppResolver.resolve(query) {
        case .found(let info):
            return info
        case .ambiguous(let matches):
            let list = matches.prefix(10).map { "  \($0.name) (\($0.bundleID))" }.joined(separator: "\n")
            throw BadgebarError("""
                "\(query)" matches several apps:
                \(list)
                Use the full name or the bundle ID.
                """)
        case .notFound:
            throw BadgebarError("Couldn't find an app called \"\(query)\". Try its path, e.g. /Applications/Slack.app.")
        }
    }

    private func pickFromDock(config: Config) throws -> AppInfo {
        guard isatty(STDIN_FILENO) == 1 else {
            throw BadgebarError("Name the app to add, e.g. `badgebar add slack`.")
        }
        let added = Set(config.apps.map(\.bundleID))
        let apps = AppResolver.dockApps().filter { !added.contains($0.bundleID) }
        guard !apps.isEmpty else {
            throw BadgebarError("Every app in your Dock is already added. Name another one, e.g. `badgebar add slack`.")
        }

        print("Apps in your Dock:")
        for (number, app) in apps.enumerated() {
            print(String(format: "%3d  ", number + 1) + app.name)
        }
        print("Number to add (Enter to cancel): ", terminator: "")
        guard let line = readLine()?.trimmingCharacters(in: .whitespaces), !line.isEmpty else {
            throw ExitCode.success
        }
        guard let number = Int(line), apps.indices.contains(number - 1) else {
            throw BadgebarError("\"\(line)\" isn't a number from the list.")
        }
        return apps[number - 1]
    }
}

struct Remove: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Stop showing an app's badge.",
        aliases: ["rm"]
    )

    @Argument(help: "The app's name or bundle ID, as `badgebar list` shows it.")
    var app: String

    func run() throws {
        var config = try Config.load()
        let index = try findApp(app, in: config)
        let removed = config.apps.remove(at: index)
        try config.save()
        print("Removed \(removed.name).")
    }
}

struct Edit: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Change the settings of an added app.")

    @Argument(help: "The app's name or bundle ID, as `badgebar list` shows it.")
    var app: String

    @Flag(inversion: .prefixedNo, help: "Keep the icon in the menu bar even when there's no badge.")
    var alwaysShow: Bool?

    func run() throws {
        guard let alwaysShow else {
            throw BadgebarError("Nothing to change. Use --always-show or --no-always-show.")
        }
        var config = try Config.load()
        let index = try findApp(app, in: config)
        config.apps[index].alwaysShow = alwaysShow
        try config.save()

        let app = config.apps[index]
        print(alwaysShow
            ? "\(app.name)'s icon now stays in the menu bar."
            : "\(app.name)'s icon now shows only when there's a badge.")
    }
}

struct List: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "List the added apps and their current badges.",
        aliases: ["ls"]
    )

    @Flag(help: "Print JSON, for scripts and status bars.")
    var json = false

    func run() throws {
        let config = try Config.load()
        let state = AgentState.current()

        if json {
            try printJSON(config: config, state: state)
            return
        }
        guard !config.apps.isEmpty else {
            print("No apps added yet. Add one with `badgebar add`.")
            return
        }

        let rows = [["APP", "BADGE", "ALWAYS SHOWN", "BUNDLE ID"]] + config.apps.map { app in
            [app.name, state.map { $0.badges[app.bundleID] ?? "–" } ?? "?", app.alwaysShow ? "yes" : "no", app.bundleID]
        }
        let widths = (0..<4).map { column in rows.map { $0[column].count }.max() ?? 0 }
        for row in rows {
            print(row.enumerated().map { $1.padding(toLength: widths[$0], withPad: " ", startingAt: 0) }
                .joined(separator: "  ").trimmingCharacters(in: .whitespaces))
        }
        if state == nil {
            print("\nBadgebar isn't running, so badges are unknown. Start it with `badgebar start`.")
        }
    }

    private func printJSON(config: Config, state: AgentState?) throws {
        struct Output: Encodable {
            struct App: Encodable {
                let name: String
                let bundleID: String
                let alwaysShow: Bool
                let badge: String?

                // Write "badge": null rather than leaving it out, so scripts always find the key.
                func encode(to encoder: any Encoder) throws {
                    var container = encoder.container(keyedBy: CodingKeys.self)
                    try container.encode(name, forKey: .name)
                    try container.encode(bundleID, forKey: .bundleID)
                    try container.encode(alwaysShow, forKey: .alwaysShow)
                    try container.encode(badge, forKey: .badge)
                }

                private enum CodingKeys: String, CodingKey {
                    case name, bundleID, alwaysShow, badge
                }
            }
            let running: Bool
            let apps: [App]
        }
        let output = Output(running: state != nil, apps: config.apps.map {
            .init(name: $0.name, bundleID: $0.bundleID, alwaysShow: $0.alwaysShow, badge: state?.badges[$0.bundleID])
        })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try encoder.encode(output), as: UTF8.self))
    }
}

// MARK: - Helpers

/// Finds an added app by name, bundle ID or a unique name prefix.
func findApp(_ query: String, in config: Config) throws -> Int {
    if let index = config.index(matching: query) { return index }
    throw BadgebarError("\"\(query)\" isn't added. See the added apps with `badgebar list`.")
}

func printHintIfNotRunning() {
    if AgentState.current() == nil {
        print("Badgebar isn't running yet. Start it with `badgebar start`.")
    }
}
