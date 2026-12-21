import AppKit
import UniformTypeIdentifiers

/// The background process: one menu bar icon per monitored app, updated every second.
@MainActor
public final class Agent: NSObject {
    private var config = Config()
    private var configModified: Date?
    private var items: [String: AppStatusItem] = [:]
    private var badges: [String: String] = [:]
    private var readError: String?
    private var lastState: AgentState?
    private var timer: Timer?

    public override init() {}

    public func run() throws -> Never {
        try Self.lockSingleInstance()

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        log("Badgebar \(badgebarVersion) started (pid \(getpid())).")

        tick()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        app.run()
        exit(0)
    }

    private func tick() {
        reloadConfigIfChanged()

        do {
            badges = try BadgeReader.badges(for: config.apps.map(\.bundleID))
            if readError != nil {
                log("Reading badges works again.")
                readError = nil
            }
        } catch {
            // Keep the last badges, and log each new problem once, not every second.
            if error.description != readError {
                log(error.description)
                readError = error.description
            }
        }

        for app in config.apps {
            items[app.bundleID]?.update(app: app, badge: badges[app.bundleID])
        }
        saveStateIfChanged()
    }

    // MARK: Config

    private func reloadConfigIfChanged() {
        let url = Paths.configFile
        let modified = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        guard modified != configModified || lastState == nil else { return }
        configModified = modified

        do {
            config = try Config.load(from: url)
        } catch {
            log("\(error) Keeping the previous settings.")
            return
        }

        let wanted = Set(config.apps.map(\.bundleID))
        for (bundleID, item) in items where !wanted.contains(bundleID) {
            item.remove()
            items[bundleID] = nil
        }
        // New icons appear to the left of existing ones, so add the first app last.
        for app in config.apps.reversed() where items[app.bundleID] == nil {
            items[app.bundleID] = AppStatusItem(app: app)
        }
        log("Monitoring \(config.apps.count) app(s): \(config.apps.map(\.name).joined(separator: ", ")).")
    }

    // MARK: State

    private func saveStateIfChanged() {
        let monitored = Set(config.apps.map(\.bundleID))
        let state = AgentState(
            pid: getpid(),
            version: badgebarVersion,
            badges: badges.filter { monitored.contains($0.key) })
        guard state != lastState else { return }
        lastState = state
        do {
            try state.save()
        } catch {
            log("Couldn't save state: \(error.localizedDescription)")
        }
    }

    /// Exits if another Badgebar background process is already running.
    private static func lockSingleInstance() throws {
        try FileManager.default.createDirectory(at: Paths.cacheDirectory, withIntermediateDirectories: true)
        let fd = open(Paths.lockFile.path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0, flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            throw BadgebarError("Badgebar is already running.")
        }
        // The descriptor stays open, and the lock held, until the process exits.
    }
}

/// The menu bar icon of one monitored app.
@MainActor
private final class AppStatusItem: NSObject {
    private var app: MonitoredApp
    private var badge: String?
    private let statusItem: NSStatusItem

    init(app: MonitoredApp) {
        self.app = app
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        // Lets macOS remember where the icon sits in the menu bar, also while it's hidden.
        statusItem.autosaveName = "badgebar.\(app.bundleID)"
        super.init()

        if let button = statusItem.button {
            button.image = Self.icon(for: app.bundleID)
            button.target = self
            button.action = #selector(openApp)
        }
        render()
    }

    func update(app: MonitoredApp, badge: String?) {
        guard app != self.app || badge != self.badge else { return }
        self.app = app
        self.badge = badge
        render()
    }

    func remove() {
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    private func render() {
        // Hide rather than remove, so the icon comes back in the same place.
        statusItem.isVisible = app.alwaysShow || badge != nil
        guard let button = statusItem.button else { return }
        // Variable length: the icon grows with the badge, so "12" is never cut off.
        button.title = badge ?? ""
        button.imagePosition = badge == nil ? .imageOnly : .imageLeading
        button.toolTip = badge.map { "\(app.name): \($0)" } ?? app.name
    }

    @objc private func openApp() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) else {
            log("Can't open \(app.name): it's not installed.")
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    private static func icon(for bundleID: String) -> NSImage {
        let image: NSImage
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            image = NSWorkspace.shared.icon(forFile: url.path)
        } else {
            image = NSWorkspace.shared.icon(for: .applicationBundle)
        }
        image.size = NSSize(width: 18, height: 18)
        return image
    }
}

/// Writes a line to standard error, which the background service sends to the log file.
func log(_ message: String) {
    let timestamp = Date.now.formatted(.iso8601)
    FileHandle.standardError.write(Data("\(timestamp) \(message)\n".utf8))
}
