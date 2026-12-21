import ArgumentParser
import BadgebarKit
import Foundation

struct Start: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Start Badgebar in the background.")

    func run() throws {
        if let state = AgentState.current() {
            print("Badgebar is already running (pid \(state.pid)).")
            return
        }
        let firstStart = !Service.isInstalled
        try Service.start()
        print("Badgebar started.")
        if firstStart {
            print("It will also start at login. Turn that off with `badgebar autostart off`.")
        }

        if try Config.load().apps.isEmpty {
            print("Next, add an app: `badgebar add slack`, or `badgebar add` to pick from your Dock.")
        }
    }
}

struct Stop: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Stop Badgebar.",
        aliases: ["exit", "quit"]
    )

    func run() {
        guard Service.stop() else {
            print("Badgebar isn't running.")
            return
        }
        print("Badgebar stopped.")
        if Service.startsAtLogin {
            print("It will start again at login. Turn that off with `badgebar autostart off`.")
        }
    }
}

struct Restart: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Restart Badgebar, e.g. after an upgrade.")

    func run() throws {
        Service.stop()
        try Service.start()
        print("Badgebar restarted.")
    }
}

struct Status: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show whether Badgebar is running and set up.")

    func run() throws {
        let state = AgentState.current()
        let config = try Config.load()

        print("Badgebar \(badgebarVersion)")
        print("Running:          " + (state.map { "yes (pid \($0.pid))" } ?? "no — start it with `badgebar start`"))
        print("Starts at login:  " + (Service.startsAtLogin ? "yes" : "no"))
        print("Apps:             \(config.apps.count)")
        print("Settings:         \(Paths.display(Paths.configFile))")
        print("Log:              \(Paths.display(Paths.logFile))")
    }
}

struct Autostart: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Turn starting at login on or off.")

    enum Setting: String, ExpressibleByArgument, CaseIterable {
        case on, off
    }

    @Argument(help: "on or off. Leave it out to see the current setting.")
    var setting: Setting?

    func run() throws {
        guard let setting else {
            print("Starts at login: " + (Service.startsAtLogin ? "on" : "off"))
            return
        }
        try Service.install(startAtLogin: setting == .on)
        print(setting == .on ? "Badgebar will start at login." : "Badgebar won't start at login.")
        if setting == .on, AgentState.current() == nil {
            print("It isn't running now. Start it with `badgebar start`.")
        }
    }
}

struct Uninstall: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Stop Badgebar and delete its background service and files."
    )

    @Flag(help: "Keep the list of added apps.")
    var keepSettings = false

    func run() throws {
        try Service.uninstall()
        let fm = FileManager.default
        var removed = [Paths.launchAgentFile, Paths.cacheDirectory, Paths.logFile]
        if !keepSettings { removed.append(Paths.configDirectory) }
        for url in removed where fm.fileExists(atPath: url.path) {
            try? fm.removeItem(at: url)
        }
        // Remembered menu bar positions.
        UserDefaults.standard.removePersistentDomain(forName: "badgebar")

        print("Badgebar's background service and files are removed.")
        print("To finish, delete the badgebar command: rm \(Service.executablePath())")
    }
}

struct AgentCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "agent",
        abstract: "Run the menu bar process in the foreground (the background service runs this).",
        shouldDisplay: false
    )

    func run() throws {
        try MainActor.assumeIsolated {
            try Agent().run()
        }
    }
}
