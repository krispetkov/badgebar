import Foundation

/// The background service: a per-user LaunchAgent that runs `badgebar agent`.
public enum Service {
    private static var domain: String { "gui/\(getuid())" }
    private static var target: String { "\(domain)/\(Paths.serviceLabel)" }

    public static var isInstalled: Bool {
        FileManager.default.fileExists(atPath: Paths.launchAgentFile.path)
    }

    /// Whether the service starts at login. Off when it isn't installed.
    public static var startsAtLogin: Bool {
        guard let plist = NSDictionary(contentsOf: Paths.launchAgentFile) else { return false }
        return plist["RunAtLoad"] as? Bool ?? false
    }

    /// The pid of the running service, if it is running.
    public static func runningPID() -> Int32? {
        let result = launchctl(["print", target])
        guard result.status == 0 else { return nil }
        for line in result.output.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, parts[0] == "pid", let pid = Int32(parts[1]) {
                return pid
            }
        }
        return nil
    }

    /// The LaunchAgent definition.
    public static func definition(executable: String, startAtLogin: Bool) -> [String: Any] {
        [
            "Label": Paths.serviceLabel,
            "ProgramArguments": [executable, "agent"],
            "RunAtLoad": startAtLogin,
            // Restart after a crash, but not after `badgebar stop`.
            "KeepAlive": ["Crashed": true],
            // Same scheduling as a regular app.
            "ProcessType": "Interactive",
            "StandardOutPath": Paths.logFile.path,
            "StandardErrorPath": Paths.logFile.path,
        ]
    }

    /// Writes the LaunchAgent file, pointing at the badgebar binary that's running now.
    public static func install(startAtLogin: Bool) throws {
        let url = Paths.launchAgentFile
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(
            fromPropertyList: definition(executable: executablePath(), startAtLogin: startAtLogin),
            format: .xml, options: 0)
        try data.write(to: url, options: .atomic)
    }

    public static func start() throws {
        // Reload the definition, in case the binary moved (e.g. after an upgrade).
        _ = launchctl(["bootout", target])
        try install(startAtLogin: isInstalled ? startsAtLogin : true)

        // bootout can take a moment to finish, so retry bootstrap briefly.
        var result = (status: Int32(0), output: "")
        for attempt in 1...5 {
            result = launchctl(["bootstrap", domain, Paths.launchAgentFile.path])
            if result.status == 0 { break }
            if attempt < 5 { Thread.sleep(forTimeInterval: 0.5) }
        }
        guard result.status == 0 else {
            throw BadgebarError("""
                Couldn't start the background service: \(result.output.trimmingCharacters(in: .whitespacesAndNewlines))
                If Badgebar is turned off in System Settings → General → Login Items & Extensions, turn it on and try again.
                """)
        }
        let kick = launchctl(["kickstart", target])
        guard kick.status == 0 else {
            throw BadgebarError("Couldn't start the background service: \(kick.output)")
        }
    }

    /// Stops the service. Returns false if it wasn't running.
    @discardableResult
    public static func stop() -> Bool {
        let wasRunning = runningPID() != nil
        _ = launchctl(["bootout", target])
        return wasRunning
    }

    /// Stops the service and deletes the LaunchAgent file.
    public static func uninstall() throws {
        stop()
        if isInstalled {
            try FileManager.default.removeItem(at: Paths.launchAgentFile)
        }
    }

    /// The path this binary was started from, without resolving symlinks,
    /// so the service keeps working when that path is a link to a file that moves.
    public static func executablePath() -> String {
        let arg0 = CommandLine.arguments[0]
        if arg0.contains("/") {
            return URL(fileURLWithPath: arg0).standardizedFileURL.path
        }
        let searchPath = ProcessInfo.processInfo.environment["PATH"] ?? ""
        for directory in searchPath.split(separator: ":") {
            let candidate = "\(directory)/\(arg0)"
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return Bundle.main.executablePath ?? arg0
    }

    private static func launchctl(_ arguments: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return (-1, error.localizedDescription)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
